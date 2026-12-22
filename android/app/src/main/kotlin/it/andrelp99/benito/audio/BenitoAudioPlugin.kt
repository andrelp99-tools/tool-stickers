package it.andrelp99.benito.audio

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import it.andrelp99.benito.whatsapp.BenitoWhatsApp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

/** BenitoSticker: canale Flutter <-> Android per gli sticker con audio. */
class BenitoAudioPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler,
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        const val CHANNEL = "it.andrelp99.benito/audio"
        private const val REQ_MIC = 47111
        private const val YTDLNIS = "com.deniscerri.ytdl"
    }

    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var activity: ActivityPluginBinding? = null
    private var player: MediaPlayer? = null
    private var recorder: MediaRecorder? = null
    private var pendingMic: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        stopPlayer()
        stopRecorder()
        scope.cancel()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activity?.removeRequestPermissionsResultListener(this)
        activity = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "supported" -> result.success(SoundTool.supported())
            "duration" -> background(result) { SoundTool.durationMs(call.argument<String>("path")!!) }
            "peaks" -> background(result) {
                SoundTool.peaks(call.argument<String>("path")!!, call.argument<Int>("count")!!)
            }
            "convert" -> background(result) {
                SoundTool.convert(
                    call.argument<String>("input")!!,
                    File(call.argument<String>("output")!!),
                    call.argument<Number>("startMs")!!.toLong(),
                    call.argument<Number>("endMs")!!.toLong(),
                )
            }
            "play" -> play(call.argument<String>("path")!!, result)
            "stopPlay" -> {
                stopPlayer()
                result.success(null)
            }
            "micPermission" -> micPermission(result)
            "startRecord" -> startRecord(call.argument<String>("path")!!, result)
            "stopRecord" -> result.success(stopRecorder())
            "waVersion" -> result.success(waVersion())
            "openDownloader" -> result.success(openDownloader(call.argument<String>("link")))
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, block: () -> Any) {
        scope.launch {
            try {
                result.success(withContext(Dispatchers.Default) { block() })
            } catch (e: SoundTool.NoAudio) {
                result.error("NO_AUDIO", null, null)
            } catch (e: Exception) {
                result.error("AUDIO_ERROR", e.message ?: e.toString(), null)
            }
        }
    }

    private fun play(path: String, result: MethodChannel.Result) {
        stopPlayer()
        try {
            player = MediaPlayer().apply {
                setOnCompletionListener {
                    stopPlayer()
                    channel.invokeMethod("playEnded", null)
                }
                setDataSource(path)
                prepare()
                start()
            }
            result.success(null)
        } catch (e: Exception) {
            stopPlayer()
            result.error("AUDIO_ERROR", e.message ?: e.toString(), null)
        }
    }

    private fun stopPlayer() {
        player?.release()
        player = null
    }

    private fun micPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO)
            == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        val act = activity?.activity
        if (act == null) {
            result.success(false)
            return
        }
        pendingMic?.success(false)
        pendingMic = result
        ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray): Boolean {
        if (code != REQ_MIC) return false
        pendingMic?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        pendingMic = null
        return true
    }

    private fun startRecord(path: String, result: MethodChannel.Result) {
        stopPlayer()
        stopRecorder()
        File(path).parentFile?.mkdirs()
        @Suppress("DEPRECATION")
        val r = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(context) else MediaRecorder()
        try {
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioSamplingRate(48000)
            r.setAudioEncodingBitRate(128_000)
            r.setOutputFile(path)
            r.prepare()
            r.start()
            recorder = r
            result.success(null)
        } catch (e: Exception) {
            r.release()
            result.error("AUDIO_ERROR", e.message ?: e.toString(), null)
        }
    }

    /** false se non c'è niente di registrato (es. fermato subito). */
    private fun stopRecorder(): Boolean {
        val r = recorder ?: return false
        recorder = null
        return try {
            r.stop()
            true
        } catch (_: RuntimeException) {
            false
        } finally {
            r.release()
        }
    }

    private fun waVersion(): String? = try {
        context.packageManager.getPackageInfo(BenitoWhatsApp.CONSUMER, 0).versionName
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    /** Apre YTDLnis (con il link, se c'è). false se non è installata. */
    private fun openDownloader(link: String?): Boolean {
        val intent = if (link != null) {
            Intent(Intent.ACTION_SEND).setType("text/plain").setPackage(YTDLNIS).putExtra(Intent.EXTRA_TEXT, link)
        } else {
            context.packageManager.getLaunchIntentForPackage(YTDLNIS) ?: return false
        }
        return try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: Exception) {
            false
        }
    }
}
