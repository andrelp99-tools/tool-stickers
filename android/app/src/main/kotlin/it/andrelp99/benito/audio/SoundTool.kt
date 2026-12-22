package it.andrelp99.benito.audio

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.os.Build
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.max

/**
 * BenitoSticker: legge l'audio di un file (musica, vocale o video) e ne crea un pezzo
 * .opus come lo vuole WhatsApp: mono, massimo 10 secondi e 256 kB.
 * Usa solo i codec di Android (codifica Opus da Android 10).
 */
object SoundTool {
    /** Un filo sotto i 10 s di WhatsApp: se un audio sfora, rifiuta tutto il pacchetto. */
    const val MAX_MS = 9_900L
    const val MAX_BYTES = 256 * 1024
    private const val BIT_RATE = 64_000
    private const val FRAME = 960 // 20 ms a 48 kHz
    private const val TIMEOUT_US = 10_000L

    /** I decodificatori mp3 e AAC restituiscono i campioni in ritardo: si legge un po' oltre il taglio. */
    private const val MARGIN_US = 200_000L

    /** Oltre questa durata niente forma d'onda: leggere tutto il file sarebbe lento. */
    private const val MAX_PEAKS_MS = 10 * 60 * 1000L

    class NoAudio : Exception("NO_AUDIO")

    fun supported() = Build.VERSION.SDK_INT >= 29

    fun durationMs(path: String): Long {
        withAudio(path) { _, format ->
            if (format.containsKey(MediaFormat.KEY_DURATION)) {
                val d = format.getLong(MediaFormat.KEY_DURATION) / 1000
                if (d > 0) return d
            }
        }
        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(path)
            return r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0
        } finally {
            r.release()
        }
    }

    /** [count] picchi (0..1) per disegnare la forma d'onda; vuoto se il file è troppo lungo. */
    fun peaks(path: String, count: Int): DoubleArray {
        val total = durationMs(path) * 1000
        if (total <= 0 || total > MAX_PEAKS_MS * 1000) return DoubleArray(0)
        val out = DoubleArray(count)
        decode(path, 0, Long.MAX_VALUE) { s, rate, pts ->
            for (i in s.indices) {
                val at = ((pts + i * 1_000_000L / rate) * count / total).toInt()
                if (at in 0 until count) out[at] = max(out[at], abs(s[i]).toDouble())
            }
        }
        val top = out.maxOrNull() ?: 0.0
        return if (top > 0) DoubleArray(count) { out[it] / top } else out
    }

    /** Converte il pezzo [startMs, endMs) in [output]. Restituisce la durata in ms. */
    fun convert(input: String, output: File, startMs: Long, endMs: Long): Long {
        if (!supported()) throw IllegalStateException("OLD_ANDROID")
        val start = max(0, startMs)
        val end = minOf(endMs, start + MAX_MS)
        require(end > start) { "EMPTY" }
        val chunks = mutableListOf<FloatArray>()
        var rate = 0
        decode(input, start * 1000, end * 1000) { s, r, _ ->
            rate = r
            chunks.add(s)
        }
        val size = chunks.sumOf { it.size }
        if (size == 0) throw NoAudio()
        val pcm = FloatArray(size)
        var at = 0
        for (c in chunks) {
            c.copyInto(pcm, at)
            at += c.size
        }
        var mono = Pcm.resample(pcm, rate, OggOpus.RATE)
        val max = ((end - start) * OggOpus.RATE / 1000).toInt()
        if (mono.size > max) mono = mono.copyOf(max)
        mono = Pcm.fade(Pcm.normalize(mono, OggOpus.RATE), OggOpus.RATE)
        val bytes = encode(mono)
        check(bytes.size <= MAX_BYTES) { "audio troppo grande" }
        output.parentFile?.mkdirs()
        output.writeBytes(bytes)
        return mono.size * 1000L / OggOpus.RATE
    }

    private inline fun <T> withAudio(path: String, block: (MediaExtractor, MediaFormat) -> T): T {
        val ex = MediaExtractor()
        try {
            ex.setDataSource(path)
            for (i in 0 until ex.trackCount) {
                val f = ex.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    ex.selectTrack(i)
                    return block(ex, f)
                }
            }
            throw NoAudio()
        } finally {
            ex.release()
        }
    }

    /** Decodifica in mono e passa a [sink] solo i campioni dentro [startUs, endUs). */
    private fun decode(path: String, startUs: Long, endUs: Long, sink: (FloatArray, Int, Long) -> Unit) =
        withAudio(path) { ex, format ->
            ex.seekTo(max(0, startUs - MARGIN_US), MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                var outFormat = codec.outputFormat
                val info = MediaCodec.BufferInfo()
                var inputDone = false
                while (true) {
                    if (!inputDone) {
                        val i = codec.dequeueInputBuffer(TIMEOUT_US)
                        if (i >= 0) {
                            val n = ex.readSampleData(codec.getInputBuffer(i)!!, 0)
                            if (n < 0 || (endUs != Long.MAX_VALUE && ex.sampleTime >= endUs + MARGIN_US)) {
                                codec.queueInputBuffer(i, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                codec.queueInputBuffer(i, 0, n, ex.sampleTime, 0)
                                ex.advance()
                            }
                        }
                    }
                    val o = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outFormat = codec.outputFormat
                    } else if (o >= 0) {
                        if (info.size > 0) {
                            val rate = outFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            val mono = toMono(codec.getOutputBuffer(o)!!, info, outFormat)
                            val pts = info.presentationTimeUs
                            val from = ((startUs - pts) * rate / 1_000_000).coerceIn(0, mono.size.toLong()).toInt()
                            val to = if (endUs == Long.MAX_VALUE) mono.size
                            else ((endUs - pts) * rate / 1_000_000).coerceIn(0, mono.size.toLong()).toInt()
                            if (to > from) {
                                sink(mono.copyOfRange(from, to), rate, pts + from * 1_000_000L / rate)
                            }
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
                codec.stop()
            } finally {
                codec.release()
            }
        }

    private fun toMono(buf: ByteBuffer, info: MediaCodec.BufferInfo, format: MediaFormat): FloatArray {
        buf.position(info.offset)
        buf.limit(info.offset + info.size)
        val data = buf.slice().order(ByteOrder.nativeOrder())
        val ch = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val isFloat = format.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                format.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
        if (isFloat) {
            val f = data.asFloatBuffer().let { b -> FloatArray(b.remaining()).also { b.get(it) } }
            return FloatArray(f.size / ch) { i ->
                var sum = 0f
                for (c in 0 until ch) sum += f[i * ch + c]
                sum / ch
            }
        }
        val s = data.asShortBuffer().let { b -> ShortArray(b.remaining()).also { b.get(it) } }
        return FloatArray(s.size / ch) { i ->
            var sum = 0f
            for (c in 0 until ch) sum += s[i * ch + c] / 32768f
            sum / ch
        }
    }

    private fun encode(mono: FloatArray): ByteArray {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_OPUS, OggOpus.RATE, 1).apply {
            setInteger(MediaFormat.KEY_BIT_RATE, BIT_RATE)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, FRAME * 2)
        }
        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_OPUS)
        val packets = mutableListOf<ByteArray>()
        var preSkip = 312 // valore tipico di libopus, se il codificatore non lo dice
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            // In coda un po' di silenzio, per far uscire anche la fine dell'audio
            val frames = (mono.size + FRAME - 1) / FRAME + 2
            var next = 0
            var inputDone = false
            val info = MediaCodec.BufferInfo()
            while (true) {
                if (!inputDone) {
                    val i = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (i >= 0) {
                        val pts = next * FRAME * 1_000_000L / OggOpus.RATE
                        if (next == frames) {
                            codec.queueInputBuffer(i, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            val b = codec.getInputBuffer(i)!!
                            b.clear()
                            val sb = b.order(ByteOrder.nativeOrder()).asShortBuffer()
                            for (k in 0 until FRAME) {
                                val v = mono.getOrElse(next * FRAME + k) { 0f }
                                sb.put((v.coerceIn(-1f, 1f) * 32767).toInt().toShort())
                            }
                            codec.queueInputBuffer(i, 0, FRAME * 2, pts, 0)
                            next++
                        }
                    }
                }
                val o = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    codec.outputFormat.getByteBuffer("csd-0")?.let { csd ->
                        val d = csd.duplicate().apply { rewind() }
                        OggOpus.preSkipFrom(ByteArray(d.remaining()).also { d.get(it) })?.let { preSkip = it }
                    }
                } else if (o >= 0) {
                    val b = codec.getOutputBuffer(o)!!
                    b.position(info.offset)
                    b.limit(info.offset + info.size)
                    val bytes = ByteArray(info.size).also { b.get(it) }
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) {
                        OggOpus.preSkipFrom(bytes)?.let { preSkip = it }
                    } else if (bytes.isNotEmpty()) {
                        packets.add(bytes)
                    }
                    codec.releaseOutputBuffer(o, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
            codec.stop()
        } finally {
            codec.release()
        }
        return OggOpus.write(packets, preSkip, mono.size.toLong())
    }
}
