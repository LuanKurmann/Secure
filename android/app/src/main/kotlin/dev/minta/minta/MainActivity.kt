package dev.minta.minta

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var stick: StickPlugin? = null
    private var files: FilePort? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Keine Screenshots, keine Bildschirmaufnahme, leere Vorschau in
        // „Zuletzt verwendet“.
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        stick = StickPlugin(this, flutterEngine.dartExecutor.binaryMessenger)
        files = FilePort(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "minta/clipboard")
            .setMethodCallHandler { call, result ->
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
        super.onDestroy()
    }
}
