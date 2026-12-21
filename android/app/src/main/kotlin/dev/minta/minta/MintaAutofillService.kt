package dev.minta.minta

import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.Intent
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.os.Build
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
        val response = FillResponse.Builder().addDataset(dataset)
        // Mit SaveInfo fragt Android nach dem Absenden „In Minta speichern?“ –
        // nur wenn ein Passwort eingetippt wurde, das nicht aus Minta stammt.
        if (parsed.passwordIds.isNotEmpty()) {
            var type = SaveInfo.SAVE_DATA_TYPE_PASSWORD
            if (parsed.usernameIds.isNotEmpty()) type = type or SaveInfo.SAVE_DATA_TYPE_USERNAME
            val save = SaveInfo.Builder(type, parsed.passwordIds.toTypedArray())
            if (parsed.usernameIds.isNotEmpty()) save.setOptionalIds(parsed.usernameIds.toTypedArray())
            // Webseiten blenden das Formular oft nur aus statt die Seite zu wechseln.
            save.setFlags(SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE)
            response.setSaveInfo(save.build())
        }
        callback.onSuccess(response.build())
    }

    /**
     * Der Nutzer hat „In Minta speichern“ gewählt. Benutzer und Passwort
     * gehen nur im Arbeitsspeicher an [AutofillActivity]; erst dort wird
     * nach Stick und Master-Passwort verschlüsselt gespeichert.
     */
    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        try {
            val structure = request.fillContexts.lastOrNull()?.structure ?: return callback.onSuccess()
            val parsed = AutofillParser(structure).parse()
            if (parsed.packageName == packageName) return callback.onSuccess()
            val password = parsed.valueOf(parsed.passwordIds)
            if (password.isEmpty()) return callback.onSuccess()
            var user = parsed.valueOf(parsed.usernameIds)
            // Zweistufige Logins: Benutzer stand auf einer früheren Seite.
            if (user.isEmpty()) {
                for (ctx in request.fillContexts.dropLast(1).asReversed()) {
                    val p = AutofillParser(ctx.structure).parse()
                    user = p.valueOf(p.usernameIds)
                    if (user.isNotEmpty()) break
                }
            }
            val token = PendingSave.put(PendingSave.Login(user, password))
            val intent = Intent(this, AutofillActivity::class.java)
                .putExtra(AutofillActivity.EXTRA_MODE, AutofillActivity.MODE_SAVE)
                .putExtra(AutofillActivity.EXTRA_TOKEN, token)
                .putExtra(AutofillActivity.EXTRA_PACKAGE, parsed.packageName)
                .putExtra(AutofillActivity.EXTRA_DOMAIN, parsed.webDomain)
                .putExtra(AutofillActivity.EXTRA_SCHEME, parsed.webScheme)
            if (Build.VERSION.SDK_INT >= 28) {
                val pending = PendingIntent.getActivity(
                    this,
                    requestCodes.incrementAndGet(),
                    intent,
                    PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    allowBackgroundStart(),
                )
                callback.onSuccess(pending.intentSender)
            } else {
                startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                callback.onSuccess()
            }
        } catch (e: Exception) {
            callback.onFailure(getString(R.string.autofill_save_failed))
        }
    }

    /**
     * Android 14+: Den Speichern-Dialog startet die fremde App im Hintergrund von Minta.
     * Ohne diese Erlaubnis des Erstellers blockiert Android den Start („BAL“) – der Nutzer
     * tippt „Speichern“ und es passiert nichts.
     */
    private fun allowBackgroundStart(): android.os.Bundle? = when {
        Build.VERSION.SDK_INT >= 36 -> ActivityOptions.makeBasic()
            .setPendingIntentCreatorBackgroundActivityStartMode(
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOW_ALWAYS,
            ).toBundle()
        Build.VERSION.SDK_INT >= 34 -> @Suppress("DEPRECATION") ActivityOptions.makeBasic()
            .setPendingIntentCreatorBackgroundActivityStartMode(
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED,
            ).toBundle()
        else -> null
    }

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
