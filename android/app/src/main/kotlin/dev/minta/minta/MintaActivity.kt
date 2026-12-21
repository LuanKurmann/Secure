package dev.minta.minta

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import android.provider.Settings
import android.view.WindowManager
import android.view.autofill.AutofillManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Gemeinsame Basis für die normale App und den Autofill-Dialog:
 * FLAG_SECURE, Stick, Dateien, Zwischenablage, Autofill-Status.
 * Jede Instanz hat ihre eigene Flutter-Engine – also auch ihren eigenen,
 * anfangs gesperrten Tresor.
 */
open class MintaActivity : FlutterActivity() {
    private var stick: StickPlugin? = null
    private var files: FilePort? = null
    private var ocr: OcrPlugin? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Keine Screenshots, keine Bildschirmaufnahme, leere Vorschau in
        // „Zuletzt verwendet“. Ausnahme nur im Test-Build der Emulator-Tests.
        if (!BuildConfig.MINTA_CI) {
            window.setFlags(
                WindowManager.LayoutParams.FLAG_SECURE,
                WindowManager.LayoutParams.FLAG_SECURE,
            )
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        stick = StickPlugin(this, messenger)
        files = FilePort(this, messenger)
        ocr = OcrPlugin(this, messenger)
        MethodChannel(messenger, "minta/clipboard").setMethodCallHandler(::onClipboard)
        MethodChannel(messenger, "minta/autofill").setMethodCallHandler(::onAutofill)
    }

    private fun onClipboard(call: MethodCall, result: MethodChannel.Result) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        when (call.method) {
            "copy" -> {
                val clip = ClipData.newPlainText("Minta", call.argument<String>("text"))
                if (call.argument<Boolean>("sensitive") == true) {
                    // Android 13+: keine Vorschau im System-Hinweis, nicht in Vorschlägen.
                    clip.description.extras = PersistableBundle().apply {
                        val key = if (Build.VERSION.SDK_INT >= 33) {
                            ClipDescription.EXTRA_IS_SENSITIVE
                        } else {
                            "android.content.extra.IS_SENSITIVE"
                        }
                        putBoolean(key, true)
                    }
                }
                clipboard.setPrimaryClip(clip)
                result.success(null)
            }
            "clear" -> {
                if (Build.VERSION.SDK_INT >= 28) {
                    clipboard.clearPrimaryClip()
                } else {
                    clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Autofill-Kanal; [AutofillActivity] ergänzt request/fill/cancel. */
    protected open fun onAutofill(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(autofillStatus())
            "enable" -> {
                if (Build.VERSION.SDK_INT < 26) return result.success(false)
                val intent = Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE)
                    .setData(Uri.parse("package:$packageName"))
                try {
                    startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
            "request" -> result.success(null)
            else -> result.notImplemented()
        }
    }

    /** "unsupported", "off" oder "on" (Minta ist der Autofill-Dienst). */
    private fun autofillStatus(): String {
        if (Build.VERSION.SDK_INT < 26) return "unsupported"
        val manager = getSystemService(AutofillManager::class.java) ?: return "unsupported"
        if (!manager.isAutofillSupported) return "unsupported"
        return if (manager.hasEnabledAutofillServices()) "on" else "off"
    }

    override fun onResume() {
        super.onResume()
        stick?.onResume()
    }

    @Deprecated("Activity-Result-API von FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (stick?.onActivityResult(requestCode, resultCode, data) != true &&
            files?.onActivityResult(requestCode, resultCode, data) != true
        ) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        stick?.dispose()
        stick = null
        files?.dispose()
        files = null
        ocr?.dispose()
        ocr = null
        super.onDestroy()
    }
}
