package dev.minta.minta

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.service.autofill.Dataset
import android.view.autofill.AutofillId
import android.view.autofill.AutofillManager
import android.view.autofill.AutofillValue
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Wird vom Autofill-Dienst geöffnet. Eigene Flutter-Engine mit Einstieg
 * `autofillMain`: Stick → Master-Passwort → Eintrag wählen → ausfüllen.
 * Danach schliesst sich die Activity und die Engine samt Tresor wird verworfen.
 */
class AutofillActivity : MintaActivity() {

    override fun getDartEntrypointFunctionName(): String = "autofillMain"

    override fun onAutofill(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "request" -> result.success(
                mapOf(
                    "package" to intent.getStringExtra(EXTRA_PACKAGE),
                    "domain" to intent.getStringExtra(EXTRA_DOMAIN),
                    "scheme" to intent.getStringExtra(EXTRA_SCHEME),
                    "label" to appLabel(intent.getStringExtra(EXTRA_PACKAGE)),
                    "hasUser" to ids(EXTRA_USER_IDS).isNotEmpty(),
                    "hasPassword" to ids(EXTRA_PASSWORD_IDS).isNotEmpty(),
                ),
            )
            "fill" -> {
                val user = call.argument<String>("username") ?: ""
                val password = call.argument<String>("password") ?: ""
                result.success(fill(user, password))
            }
            "cancel" -> {
                setResult(Activity.RESULT_CANCELED)
                finish()
                result.success(null)
            }
            else -> super.onAutofill(call, result)
        }
    }

    private fun fill(user: String, password: String): Boolean {
        if (Build.VERSION.SDK_INT < 26) return false
        val userIds = ids(EXTRA_USER_IDS)
        val passwordIds = ids(EXTRA_PASSWORD_IDS)
        val label = user.ifEmpty { getString(R.string.autofill_filled) }
        val presentation = MintaAutofillService.presentation(this, label, "Minta")
        @Suppress("DEPRECATION")
        val builder = Dataset.Builder(presentation)
        var any = false
        if (user.isNotEmpty()) {
            for (id in userIds) { builder.setValue(id, AutofillValue.forText(user)); any = true }
        }
        if (password.isNotEmpty()) {
            for (id in passwordIds) { builder.setValue(id, AutofillValue.forText(password)); any = true }
        }
        if (!any) return false
        setResult(
            Activity.RESULT_OK,
            Intent().putExtra(AutofillManager.EXTRA_AUTHENTICATION_RESULT, builder.build()),
        )
        finish()
        return true
    }

    private fun ids(key: String): List<AutofillId> =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableArrayListExtra(key, AutofillId::class.java) ?: emptyList()
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra<AutofillId>(key) ?: emptyList()
        }

    /** Name der App, falls Android ihn verrät (sonst nur der Paketname). */
    private fun appLabel(pkg: String?): String? {
        if (pkg.isNullOrEmpty()) return null
        return try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (e: Exception) {
            null
        }
    }

    companion object {
        const val EXTRA_PACKAGE = "minta.package"
        const val EXTRA_DOMAIN = "minta.domain"
        const val EXTRA_SCHEME = "minta.scheme"
        const val EXTRA_USER_IDS = "minta.userIds"
        const val EXTRA_PASSWORD_IDS = "minta.passwordIds"
    }
}
