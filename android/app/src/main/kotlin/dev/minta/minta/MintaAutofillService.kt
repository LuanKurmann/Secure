package dev.minta.minta

import android.app.PendingIntent
import android.content.Intent
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveRequest
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import java.util.concurrent.atomic.AtomicInteger

/**
 * Autofill-Dienst. Kennt selbst keine Passwörter: Er bietet nur
 * „Mit Minta ausfüllen“ an. Erst nach Stick + Master-Passwort und der
 * Auswahl eines Eintrags in [AutofillActivity] wird etwas eingefüllt.
 */
@RequiresApi(26)
class MintaAutofillService : AutofillService() {

    override fun onFillRequest(request: FillRequest, cancel: CancellationSignal, callback: FillCallback) {
        val structure = request.fillContexts.lastOrNull()?.structure ?: return callback.onSuccess(null)
        val parsed = try {
            AutofillParser(structure).parse()
        } catch (e: Exception) {
            return callback.onSuccess(null)
        }
        // Minta füllt sich nie selbst aus.
        if (parsed.packageName == packageName || !parsed.isLogin) return callback.onSuccess(null)

        val intent = Intent(this, AutofillActivity::class.java)
            .putExtra(AutofillActivity.EXTRA_PACKAGE, parsed.packageName)
            .putExtra(AutofillActivity.EXTRA_DOMAIN, parsed.webDomain)
            .putExtra(AutofillActivity.EXTRA_SCHEME, parsed.webScheme)
            .putParcelableArrayListExtra(AutofillActivity.EXTRA_USER_IDS, parsed.usernameIds)
            .putParcelableArrayListExtra(AutofillActivity.EXTRA_PASSWORD_IDS, parsed.passwordIds)
        // MUTABLE: Android ergänzt beim Öffnen die Bildschirmstruktur.
        val pending = PendingIntent.getActivity(
            this,
            requestCodes.incrementAndGet(),
            intent,
            PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_MUTABLE,
        )
        val presentation = presentation(this, getString(R.string.autofill_open), parsed.webDomain ?: "")
        @Suppress("DEPRECATION")
        val dataset = Dataset.Builder(presentation).apply {
            for (id in parsed.allIds) setValue(id, null)
            setAuthentication(pending.intentSender)
        }.build()
        callback.onSuccess(FillResponse.Builder().addDataset(dataset).build())
    }

    // Speichern neuer Logins kommt später; ohne SaveInfo ruft Android das nie auf.
    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) = callback.onSuccess()

    companion object {
        private val requestCodes = AtomicInteger()

        fun presentation(service: android.content.Context, title: String, subtitle: String): RemoteViews =
            RemoteViews(service.packageName, R.layout.autofill_item).apply {
                setTextViewText(R.id.autofill_title, title)
                setTextViewText(R.id.autofill_subtitle, subtitle)
                setViewVisibility(
                    R.id.autofill_subtitle,
                    if (subtitle.isEmpty()) android.view.View.GONE else android.view.View.VISIBLE,
                )
            }
    }
}
