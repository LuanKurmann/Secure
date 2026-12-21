package dev.minta.minta

import android.content.Context
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Texterkennung mit Tesseract, vollständig auf dem Gerät.
 * - Sprachmodelle (Deutsch + Englisch, „fast“) liegen in der App und werden einmalig
 *   in den App-Speicher kopiert; sie enthalten keine Nutzerdaten.
 * - Das Bild kommt nur als Bytes im Speicher an, es wird keine Datei geschrieben.
 */
class OcrPlugin(context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "minta/ocr").also { it.setMethodCallHandler(this) }
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Nur im Worker-Thread benutzen. */
    private var api: TessBaseAPI? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "recognize" -> {
                val bytes = call.argument<ByteArray>("image")
                    ?: return result.error("args", "Bild fehlt", null)
                worker.execute {
                    try {
                        val text = recognize(bytes)
                        main.post { result.success(text) }
                    } catch (e: Throwable) {
                        main.post { result.error("ocr", e.message ?: e.javaClass.simpleName, null) }
                    } finally {
                        bytes.fill(0)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun recognize(bytes: ByteArray): String {
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IllegalArgumentException("Bild lässt sich nicht lesen")
        try {
            val tess = api ?: open().also { api = it }
            tess.setImage(bitmap)
            val text = tess.utF8Text ?: ""
            tess.clear()
            return text
        } finally {
            bitmap.recycle()
        }
    }

    private fun open(): TessBaseAPI {
        val base = File(app.noBackupFilesDir, "ocr")
        val dir = File(base, "tessdata")
        dir.mkdirs()
        for (lang in LANGUAGES) {
            val target = File(dir, "$lang.traineddata")
            val asset = "tessdata/$lang.traineddata"
            val size = app.assets.openFd(asset).use { it.length }.takeIf { it > 0 }
            if (target.exists() && (size == null || target.length() == size)) continue
            val tmp = File(dir, "$lang.tmp")
            app.assets.open(asset).use { input -> tmp.outputStream().use { input.copyTo(it) } }
            if (!tmp.renameTo(target)) throw IllegalStateException("Sprachmodell nicht kopierbar")
        }
        val tess = TessBaseAPI()
        if (!tess.init(base.absolutePath, LANGUAGES.joinToString("+"), TessBaseAPI.OEM_LSTM_ONLY)) {
            tess.recycle()
            throw IllegalStateException("Texterkennung konnte nicht starten")
        }
        tess.pageSegMode = TessBaseAPI.PageSegMode.PSM_AUTO
        return tess
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        worker.execute {
            api?.recycle()
            api = null
        }
        worker.shutdown()
    }

    private companion object {
        val LANGUAGES = listOf("deu", "eng")
    }
}
