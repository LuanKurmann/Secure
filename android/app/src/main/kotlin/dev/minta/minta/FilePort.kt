package dev.minta.minta

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Dateien über die System-Dateiauswahl holen und speichern.
 * Minta bekommt nur die gewählten Dateien zu sehen und behält keine Berechtigung.
 */
class FilePort(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "minta/files").also { it.setMethodCallHandler(this) }
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPick: MethodChannel.Result? = null
    private var pendingSave: Triple<MethodChannel.Result, ByteArray, String>? = null

    /** Zuletzt ausgewählte Dateien (nur für „danach löschen“); bei jeder Auswahl neu. */
    private val picked = HashMap<Int, Uri>()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> {
                if (pendingPick != null) return result.error("busy", "Auswahl läuft bereits", null)
                pendingPick = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
                activity.startActivityForResult(intent, REQUEST_PICK)
            }
            "save" -> {
                if (pendingSave != null) return result.error("busy", "Speichern läuft bereits", null)
                val name = call.argument<String>("name") ?: "Minta-Export"
                val mime = call.argument<String>("mime") ?: "application/octet-stream"
                pendingSave = Triple(result, call.argument<ByteArray>("data")!!, name)
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mime
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                activity.startActivityForResult(intent, REQUEST_SAVE)
            }
            "deletePicked" -> {
                val uri = picked.remove(call.argument<Int>("token") ?: -1)
                    ?: return result.success(false)
                io.execute {
                    val ok = runCatching {
                        DocumentsContract.deleteDocument(activity.contentResolver, uri)
                    }.getOrDefault(false)
                    main.post { result.success(ok) }
                }
            }
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            REQUEST_PICK -> {
                val result = pendingPick ?: return true
                pendingPick = null
                if (resultCode != Activity.RESULT_OK || data == null) {
                    result.success(emptyList<Any>())
                    return true
                }
                val uris = mutableListOf<Uri>()
                data.clipData?.let { clip -> for (i in 0 until clip.itemCount) uris.add(clip.getItemAt(i).uri) }
                if (uris.isEmpty()) data.data?.let { uris.add(it) }
                picked.clear()
                io.execute {
                    val out = runCatching {
                        uris.mapIndexed { i, uri ->
                            main.post { picked[i] = uri }
                            read(uri) + ("token" to i)
                        }
                    }
                    main.post {
                        out.fold(
                            { result.success(it) },
                            { result.error("io", it.message ?: it.javaClass.simpleName, null) },
                        )
                    }
                }
                return true
            }
            REQUEST_SAVE -> {
                val (result, bytes, _) = pendingSave ?: return true
                pendingSave = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    result.success(false)
                    return true
                }
                io.execute {
                    val out = runCatching {
                        activity.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
                    }
                    main.post {
                        out.fold(
                            { result.success(true) },
                            { result.error("io", it.message ?: it.javaClass.simpleName, null) },
                        )
                    }
                }
                return true
            }
        }
        return false
    }

    private fun read(uri: Uri): Map<String, Any?> {
        val resolver = activity.contentResolver
        var name = "Datei"
        var size = -1L
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)
            ?.use { c ->
                if (c.moveToFirst()) {
                    if (!c.isNull(0)) name = c.getString(0)
                    if (!c.isNull(1)) size = c.getLong(1)
                }
            }
        val mime = resolver.getType(uri) ?: "application/octet-stream"
        if (size > MAX_SIZE) return mapOf("name" to name, "mime" to mime, "data" to null)
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val buf = java.io.ByteArrayOutputStream()
            val chunk = ByteArray(1 shl 16)
            var total = 0L
            while (true) {
                val n = input.read(chunk)
                if (n < 0) break
                total += n
                if (total > MAX_SIZE) return mapOf("name" to name, "mime" to mime, "data" to null)
                buf.write(chunk, 0, n)
            }
            buf.toByteArray()
        }
        return mapOf("name" to name, "mime" to mime, "data" to bytes)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        io.shutdown()
    }

    companion object {
        private const val REQUEST_PICK = 0x4D50
        private const val REQUEST_SAVE = 0x4D51
        private const val MAX_SIZE = 64L shl 20
    }
}
