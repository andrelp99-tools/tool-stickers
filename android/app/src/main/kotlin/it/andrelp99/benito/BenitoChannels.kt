package it.andrelp99.benito

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.util.Base64
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import it.andrelp99.benito.whatsapp.BenitoWhatsApp
import java.io.File
import java.security.DigestOutputStream
import java.security.MessageDigest

/**
 * BenitoSticker: canali Flutter <-> Android per le funzioni aggiunte nel fork.
 * Registrato con una sola riga in MainActivity.configureFlutterEngine.
 */
object BenitoChannels {
    fun register(activity: Activity, engine: FlutterEngine) {
        engine.plugins.add(BenitoPlugin())
        engine.plugins.add(it.andrelp99.benito.audio.BenitoAudioPlugin())
    }
}

class BenitoPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener {

    companion object {
        const val CHANNEL = "it.andrelp99.benito/main"
        private const val REQ_WA_TREE = 47101
        private const val REQ_WA_ADD = 47102
        private const val PREFS = "benito"
        private const val KEY_WA_TREE = "wa_stickers_tree"
        private const val WA_STICKERS_DOC =
            "primary:Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Stickers"
        private const val KEY_WA_SAVED_TREE = "wa_saved_tree"
        private const val WA_SAVED_DOC =
            "primary:Android/media/com.whatsapp/WhatsApp/Backups/Stickers"
    }

    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var channel: MethodChannel? = null
    private var context: Context? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var pendingTreeResult: MethodChannel.Result? = null
    private var pendingTreeSaved = false
    private var pendingAddResult: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "encodeStatic" -> background(result) {
                BenitoWebP.nativeEncodeStatic(
                    call.argument<ByteArray>("rgba")!!,
                    call.argument<Int>("width")!!,
                    call.argument<Int>("height")!!,
                    (call.argument<Double>("quality") ?: 75.0).toFloat(),
                    call.argument<Boolean>("lossless") ?: false,
                ) ?: throw IllegalStateException("WebP statico non creato")
            }

            "encodeAnimated" -> background(result) {
                BenitoWebP.encodeAnimatedFromFile(
                    File(call.argument<String>("framesPath")!!),
                    call.argument<List<Int>>("durations")!!,
                    call.argument<Int>("width")!!,
                    call.argument<Int>("height")!!,
                    (call.argument<Double>("quality") ?: 60.0).toFloat(),
                ) ?: throw IllegalStateException("WebP animato non creato")
            }

            // Cartelle di WhatsApp, in sola lettura: "saved" = Backups/Stickers, altrimenti "WhatsApp Stickers".
            "waFolderReady" -> result.success(readableTree(call.argument<Boolean>("saved") ?: false) != null)
            "waPickFolder" -> openTreePicker(call.argument<Boolean>("saved") ?: false, result)
            "waListStickers" -> background(result) { listStickers() }
            "waCopyStickers" -> background(result) {
                copyStickers(call.argument<List<String>>("ids")!!, File(call.argument<String>("dir")!!))
            }
            "waListSaved" -> background(result) { listSaved() }

            "removeBackground" -> scope.launch {
                try {
                    val path = withContext(Dispatchers.IO) {
                        BenitoBackground.removeBackground(context!!, File(call.argument<String>("path")!!))
                    }
                    result.success(path)
                } catch (e: Exception) {
                    result.error("NO_BG_FAILED", e.message ?: e.toString(), null)
                }
            }

            // Aggiungi a WhatsApp (provider BenitoSticker, vedi whatsapp/)
            "waSend" -> {
                val activity = activityBinding?.activity
                if (activity == null) {
                    result.error("NO_ACTIVITY", "App non in primo piano", null)
                } else {
                    pendingAddResult?.success(mapOf("status" to "cancelled"))
                    pendingAddResult = result
                    val ok = try {
                        BenitoWhatsApp.startAdd(
                            activity, call.argument<String>("identifier")!!, call.argument<String>("name")!!, REQ_WA_ADD
                        )
                    } catch (e: Exception) {
                        pendingAddResult = null
                        result.success(mapOf("status" to "error", "error" to e.toString()))
                        return
                    }
                    if (!ok) {
                        pendingAddResult = null
                        result.success(mapOf("status" to "no_whatsapp"))
                    }
                }
            }

            "waIsAdded" -> background(result) {
                BenitoWhatsApp.isAdded(context!!, call.argument<String>("identifier")!!) ?: false
            }

            "waDiagnose" -> background(result) {
                BenitoWhatsApp.diagnose(context!!, call.argument<String>("identifier")!!, call.argument<String>("error"))
            }

            "keyboardEnabled" -> {
                val imm = context!!.getSystemService(Context.INPUT_METHOD_SERVICE)
                        as android.view.inputmethod.InputMethodManager
                result.success(imm.enabledInputMethodList.any {
                    it.packageName == context!!.packageName
                })
            }

            "openKeyboardSettings" -> {
                val i = Intent(android.provider.Settings.ACTION_INPUT_METHOD_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context!!.startActivity(i)
                result.success(null)
            }

            "showKeyboardPicker" -> {
                val imm = context!!.getSystemService(Context.INPUT_METHOD_SERVICE)
                        as android.view.inputmethod.InputMethodManager
                imm.showInputMethodPicker()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, block: () -> Any) {
        scope.launch {
            try {
                result.success(withContext(Dispatchers.Default) { block() })
            } catch (e: Exception) {
                result.error("BENITO_ERROR", e.message, null)
            }
        }
    }

    // --- Sticker ricevuti su WhatsApp (Storage Access Framework) ---

    private fun prefs() = context!!.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Cartella già autorizzata e ancora leggibile, o null. */
    private fun readableTree(saved: Boolean): Uri? {
        val uri = prefs().getString(if (saved) KEY_WA_SAVED_TREE else KEY_WA_TREE, null)?.let(Uri::parse)
        return uri?.takeIf { u ->
            context!!.contentResolver.persistedUriPermissions.any { it.uri == u && it.isReadPermission }
        }
    }

    private fun openTreePicker(saved: Boolean, result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (activity == null) {
            result.error("NO_ACTIVITY", "App non in primo piano", null)
            return
        }
        pendingTreeResult?.error("CANCELLED", "Nuova richiesta", null)
        pendingTreeResult = result
        pendingTreeSaved = saved
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                putExtra(
                    DocumentsContract.EXTRA_INITIAL_URI,
                    DocumentsContract.buildDocumentUri(
                        "com.android.externalstorage.documents", if (saved) WA_SAVED_DOC else WA_STICKERS_DOC
                    )
                )
            }
        }
        activity.startActivityForResult(intent, REQ_WA_TREE)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQ_WA_ADD) {
            val r = pendingAddResult ?: return true
            pendingAddResult = null
            val extras = data?.extras
            val status = when {
                resultCode == Activity.RESULT_OK && extras?.containsKey("already_added") == true -> mapOf("status" to "already")
                resultCode == Activity.RESULT_OK -> mapOf("status" to "added")
                data?.getStringExtra("validation_error") != null ->
                    mapOf("status" to "error", "error" to data?.getStringExtra("validation_error"))
                else -> mapOf("status" to "cancelled")
            }
            r.success(status)
            return true
        }
        if (requestCode != REQ_WA_TREE) return false
        val result = pendingTreeResult ?: return true
        pendingTreeResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false) // annullato dall'utente
            return true
        }
        try {
            context!!.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: SecurityException) {
        }
        prefs().edit().putString(if (pendingTreeSaved) KEY_WA_SAVED_TREE else KEY_WA_TREE, uri.toString()).apply()
        result.success(true)
        return true
    }

    /** Legge una riga per ogni file della cartella. Una cartella illeggibile è un errore, non un elenco vuoto. */
    private fun <T : Any> listTree(saved: Boolean, row: (Cursor) -> T?): List<T> {
        val tree = readableTree(saved) ?: throw IllegalStateException("Cartella non autorizzata")
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val cursor = context!!.contentResolver.query(
            children,
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_SIZE,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
            ),
            null, null, null
        ) ?: throw IllegalStateException("Cartella non leggibile")
        return cursor.use { c ->
            val out = mutableListOf<T>()
            while (c.moveToNext()) row(c)?.let(out::add)
            out
        }
    }

    private fun listStickers(): List<Map<String, Any>> = listTree(false) { c ->
        val name = c.getString(1) ?: return@listTree null
        val lower = name.lowercase()
        if (!lower.endsWith(".webp") && !lower.endsWith(".png") && !lower.endsWith(".gif")) return@listTree null
        mapOf("id" to c.getString(0), "name" to name, "size" to c.getLong(2), "modified" to c.getLong(3))
    }

    /** Copia i file in [dir] come "<sha256>.webp". Restituisce gli sha256, null per quelli non riusciti. */
    private fun copyStickers(ids: List<String>, dir: File): List<String?> {
        val tree = readableTree(false) ?: throw IllegalStateException("Cartella non autorizzata")
        dir.mkdirs()
        return ids.map { id ->
            val tmp = File(dir, "copia.tmp")
            try {
                val digest = MessageDigest.getInstance("SHA-256")
                context!!.contentResolver.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, id))!!
                    .use { input -> DigestOutputStream(tmp.outputStream(), digest).use { input.copyTo(it) } }
                val sha = digest.digest().toHex()
                val target = File(dir, "$sha.webp")
                if (target.exists() || tmp.renameTo(target)) sha else null
            } catch (_: Exception) {
                null
            } finally {
                tmp.delete()
            }
        }
    }

    /**
     * Sticker che WhatsApp tiene salvati (preferiti, recenti e creati). I file sono cifrati: si legge solo il
     * nome, "<sha256 in base64, con - al posto di />.webp.crypt…".
     */
    private fun listSaved(): List<String> = listTree(true) { c ->
        val name = c.getString(1) ?: return@listTree null
        val end = name.indexOf('=')
        if (end <= 0) return@listTree null
        try {
            Base64.decode(name.substring(0, end + 1).replace('-', '/'), Base64.DEFAULT)
                .takeIf { it.size == 32 }?.toHex()
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    private fun ByteArray.toHex() = joinToString("") { "%02x".format(it) }
}
