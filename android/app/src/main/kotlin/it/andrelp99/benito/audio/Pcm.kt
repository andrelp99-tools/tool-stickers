package it.andrelp99.benito.audio

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/** BenitoSticker: calcoli sull'audio mono (valori -1..1), senza dipendenze da Android. */
object Pcm {
    private const val TAPS = 16

    fun resample(input: FloatArray, from: Int, to: Int): FloatArray {
        if (from == to || input.isEmpty()) return input
        val ratio = from.toDouble() / to
        val cutoff = min(1.0, to.toDouble() / from)
        val half = ceil(TAPS / cutoff).toInt()
        return FloatArray((input.size.toLong() * to / from).toInt()) { i ->
            val center = i * ratio
            val first = floor(center).toInt() - half + 1
            var sum = 0.0
            var weight = 0.0
            for (k in max(0, first)..min(input.size - 1, first + 2 * half - 1)) {
                val x = center - k
                if (abs(x) >= half) continue
                val y = x * cutoff
                val sinc = if (abs(y) < 1e-9) 1.0 else sin(PI * y) / (PI * y)
                val w = sinc * (0.5 + 0.5 * cos(PI * x / half))
                sum += input[k] * w
                weight += w
            }
            if (weight == 0.0) 0f else (sum / weight).toFloat()
        }
    }

    /**
     * Porta il volume verso -18 dB (media delle parti non silenziose), senza mai superare
     * il massimo: così gli sticker suonano tutti più o meno uguali.
     */
    fun normalize(s: FloatArray, rate: Int): FloatArray {
        val block = max(1, rate / 10)
        var energy = 0.0
        var count = 0
        var peak = 0f
        for (start in s.indices step block) {
            val end = min(s.size, start + block)
            var e = 0.0
            for (i in start until end) {
                e += s[i] * s[i]
                peak = max(peak, abs(s[i]))
            }
            e /= end - start
            if (e > 1e-5) { // sopra -50 dB
                energy += e
                count++
            }
        }
        if (count == 0) return s
        val wanted = 10.0.pow(-18.0 / 20) / sqrt(energy / count)
        val gain = min(min(wanted, 8.0), 0.89 / peak).toFloat()
        return FloatArray(s.size) { s[it] * gain }
    }

    /** Sfuma 5 ms all'inizio e alla fine: niente "clic" sui tagli. */
    fun fade(s: FloatArray, rate: Int): FloatArray {
        val n = min(rate / 200, s.size / 2)
        for (i in 0 until n) {
            val g = i.toFloat() / n
            s[i] *= g
            s[s.size - 1 - i] *= g
        }
        return s
    }
}
