package it.andrelp99.benito.audio

import java.io.ByteArrayOutputStream

/**
 * BenitoSticker: scrive pacchetti Opus in un file .opus (RFC 3533 e RFC 7845).
 *
 * Lo facciamo a mano perché WhatsApp misura la durata sulla "granule position" dell'ultima
 * pagina e non accetta buchi: qui i valori sono esatti, senza dipendere dal telefono.
 */
object OggOpus {
    const val RATE = 48000
    private const val PACKETS_PER_PAGE = 50
    private const val SERIAL = 0x42454E49

    private val crcTable = IntArray(256) { i ->
        var r = i shl 24
        repeat(8) { r = if (r < 0) (r shl 1) xor 0x04c11db7 else r shl 1 }
        r
    }

    private fun crc(data: ByteArray): Int {
        var c = 0
        for (b in data) c = (c shl 8) xor crcTable[((c ushr 24) xor b.toInt()) and 0xFF]
        return c
    }

    /** Campioni a 48 kHz contenuti in un pacchetto (dal primo byte, RFC 6716 §3.1). */
    fun packetSamples(p: ByteArray): Int {
        if (p.isEmpty()) return 0
        val toc = p[0].toInt() and 0xFF
        val config = toc shr 3
        val frame = when {
            config < 12 -> intArrayOf(480, 960, 1920, 2880)[config and 3]
            config < 16 -> if (config and 1 == 0) 480 else 960
            else -> 120 shl (config and 3)
        }
        val count = when (toc and 3) {
            0 -> 1
            1, 2 -> 2
            else -> if (p.size > 1) p[1].toInt() and 0x3F else 0
        }
        return frame * count
    }

    /** Pre-skip dichiarato dal codificatore, se nei suoi dati c'è un "OpusHead". */
    fun preSkipFrom(csd: ByteArray): Int? {
        val magic = "OpusHead".toByteArray(Charsets.US_ASCII)
        for (i in 0..csd.size - 12) {
            if (magic.indices.all { csd[i + it] == magic[it] }) {
                return (csd[i + 10].toInt() and 0xFF) or ((csd[i + 11].toInt() and 0xFF) shl 8)
            }
        }
        return null
    }

    /** [samples]: durata utile a 48 kHz, senza pre-skip. Audio mono. */
    fun write(packets: List<ByteArray>, preSkip: Int, samples: Long): ByteArray {
        require(packets.isNotEmpty()) { "nessun pacchetto audio" }
        val out = ByteArrayOutputStream()
        val head = ByteArrayOutputStream().apply {
            write("OpusHead".toByteArray(Charsets.US_ASCII))
            write(1) // versione
            write(1) // canali
            le(preSkip.toLong(), 2)
            le(RATE.toLong(), 4)
            le(0, 2) // guadagno
            write(0) // mappatura
        }.toByteArray()
        val vendor = "BenitoSticker".toByteArray(Charsets.US_ASCII)
        val tags = ByteArrayOutputStream().apply {
            write("OpusTags".toByteArray(Charsets.US_ASCII))
            le(vendor.size.toLong(), 4)
            write(vendor)
            le(0, 4)
        }.toByteArray()
        var seq = 0
        out.write(page(listOf(head), 0, seq++, 2))
        out.write(page(listOf(tags), 0, seq++, 0))

        val end = preSkip + samples
        // Pacchetti oltre la fine dell'audio: inutili (l'ultima pagina taglia il resto)
        var used = 0
        var total = 0L
        while (used < packets.size && total < end) total += packetSamples(packets[used++])
        val pages = packets.subList(0, used).chunked(PACKETS_PER_PAGE)
        var granule = 0L
        pages.forEachIndexed { i, chunk ->
            granule += chunk.sumOf { packetSamples(it) }
            val last = i == pages.lastIndex
            out.write(page(chunk, if (last) minOf(granule, end) else granule, seq++, if (last) 4 else 0))
        }
        return out.toByteArray()
    }

    private fun page(packets: List<ByteArray>, granule: Long, seq: Int, flags: Int): ByteArray {
        val lacing = ByteArrayOutputStream()
        for (p in packets) {
            repeat(p.size / 255) { lacing.write(255) }
            lacing.write(p.size % 255)
        }
        check(lacing.size() <= 255) { "pagina Ogg troppo grande" }
        val bytes = ByteArrayOutputStream().apply {
            write("OggS".toByteArray(Charsets.US_ASCII))
            write(0)
            write(flags)
            le(granule, 8)
            le(SERIAL.toLong(), 4)
            le(seq.toLong(), 4)
            le(0, 4) // crc, calcolato sotto
            write(lacing.size())
            write(lacing.toByteArray())
            packets.forEach { write(it) }
        }.toByteArray()
        val c = crc(bytes)
        for (i in 0..3) bytes[22 + i] = (c ushr (8 * i)).toByte()
        return bytes
    }

    private fun ByteArrayOutputStream.le(v: Long, n: Int) {
        for (i in 0 until n) write(((v ushr (8 * i)) and 0xFF).toInt())
    }
}
