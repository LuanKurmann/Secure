package dev.minta.minta

import android.app.assist.AssistStructure
import android.os.Build
import android.text.InputType
import android.view.View
import android.view.autofill.AutofillId
import androidx.annotation.RequiresApi

/**
 * Sucht in der Bildschirmstruktur einer fremden App die Login-Felder.
 * Liest nur Feldtypen und Hinweise – Inhalte nur über [valueOf], und das
 * nur, wenn der Nutzer „In Minta speichern“ gewählt hat.
 */
@RequiresApi(26)
class AutofillParser(private val structure: AssistStructure) {
    val usernameIds = ArrayList<AutofillId>()
    val passwordIds = ArrayList<AutofillId>()
    var webDomain: String? = null
        private set
    var webScheme: String? = null
        private set

    /** Paket der anfragenden App, z. B. `com.android.chrome`. */
    val packageName: String = structure.activityComponent.packageName

    /** Letztes Textfeld vor dem ersten Passwortfeld (Benutzername-Kandidat). */
    private var lastText: AutofillId? = null
    private var fallbackUser: AutofillId? = null

    /** Benutzername nur aus eindeutigen Hinweisen (für Seiten ohne Passwortfeld). */
    private var explicitUser = false

    fun parse(): AutofillParser {
        for (i in 0 until structure.windowNodeCount) {
            visit(structure.getWindowNodeAt(i).rootViewNode)
        }
        if (usernameIds.isEmpty() && passwordIds.isNotEmpty()) {
            fallbackUser?.let { usernameIds.add(it) }
        }
        return this
    }

    /** Lohnt sich ein Vorschlag? Passwortfeld oder eindeutiges Benutzerfeld. */
    val isLogin: Boolean
        get() = passwordIds.isNotEmpty() || (usernameIds.isNotEmpty() && explicitUser)

    val allIds: List<AutofillId> get() = usernameIds + passwordIds

    private fun visit(node: AssistStructure.ViewNode) {
        if (webDomain == null && !node.webDomain.isNullOrEmpty()) {
            webDomain = node.webDomain
            if (Build.VERSION.SDK_INT >= 28) webScheme = node.webScheme
        }
        val id = node.autofillId
        if (id != null && node.autofillType == View.AUTOFILL_TYPE_TEXT && node.visibility == View.VISIBLE) {
            when (classify(node)) {
                Kind.PASSWORD -> {
                    if (passwordIds.isEmpty()) fallbackUser = lastText
                    passwordIds.add(id)
                }
                Kind.USERNAME -> {
                    usernameIds.add(id)
                    explicitUser = true
                }
                Kind.MAYBE_USERNAME -> {
                    usernameIds.add(id)
                }
                Kind.TEXT -> if (passwordIds.isEmpty()) lastText = id
                Kind.OTHER -> {}
            }
        }
        for (i in 0 until node.childCount) visit(node.getChildAt(i))
    }

    /**
     * Nur fürs Speichern (der Nutzer hat „Speichern“ bestätigt): Text der
     * angegebenen Felder. Bei mehreren Feldern zählt das erste nicht leere.
     */
    fun valueOf(ids: List<AutofillId>): String {
        val wanted = ids.toSet()
        var found: String? = null
        fun walk(node: AssistStructure.ViewNode) {
            if (found != null) return
            val id = node.autofillId
            if (id != null && id in wanted) {
                val v = node.autofillValue
                if (v != null && v.isText) {
                    val t = v.textValue.toString()
                    if (t.isNotEmpty()) { found = t; return }
                }
            }
            for (i in 0 until node.childCount) walk(node.getChildAt(i))
        }
        for (i in 0 until structure.windowNodeCount) walk(structure.getWindowNodeAt(i).rootViewNode)
        return found ?: ""
    }

    private enum class Kind { USERNAME, MAYBE_USERNAME, PASSWORD, TEXT, OTHER }

    private fun classify(node: AssistStructure.ViewNode): Kind {
        // 1. Ausdrückliche Autofill-Hinweise der App.
        node.autofillHints?.map { it.lowercase() }?.let { hints ->
            if (hints.any { it.contains("password") }) return Kind.PASSWORD
            if (hints.any { it.contains("username") || it.contains("email") }) return Kind.USERNAME
            if (hints.isNotEmpty()) return Kind.OTHER // z. B. Telefonnummer, Adresse, Code
        }
        // 2. HTML-Attribute (Browser).
        node.htmlInfo?.let { html ->
            if (!html.tag.equals("input", ignoreCase = true)) return Kind.OTHER
            val attrs = html.attributes?.associate { it.first.lowercase() to (it.second ?: "").lowercase() }
                ?: emptyMap()
            val type = attrs["type"] ?: "text"
            val auto = attrs["autocomplete"] ?: ""
            if (type == "password") return Kind.PASSWORD
            if (type == "hidden" || type == "checkbox" || type == "radio" || type == "submit") return Kind.OTHER
            if (auto.contains("username") || auto.contains("email") || type == "email") return Kind.USERNAME
            val name = (attrs["name"] ?: "") + " " + (attrs["id"] ?: "")
            if (USER_WORDS.any { name.contains(it) }) return Kind.MAYBE_USERNAME
            if (auto.contains("one-time-code") || auto.contains("search")) return Kind.OTHER
            return Kind.TEXT
        }
        // 3. Eingabetyp.
        val type = node.inputType
        if (type and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_TEXT) {
            when (type and InputType.TYPE_MASK_VARIATION) {
                InputType.TYPE_TEXT_VARIATION_PASSWORD,
                InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
                InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD -> return Kind.PASSWORD
                InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
                InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS -> return Kind.USERNAME
            }
        } else if (type and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_NUMBER) {
            if (type and InputType.TYPE_MASK_VARIATION == InputType.TYPE_NUMBER_VARIATION_PASSWORD) {
                return Kind.PASSWORD
            }
            return Kind.OTHER
        } else if (type != 0) {
            return Kind.OTHER
        }
        // 4. Namen und Platzhalter des Feldes.
        val words = listOfNotNull(node.idEntry, node.hint, node.contentDescription?.toString())
            .joinToString(" ").lowercase()
        if (PASSWORD_WORDS.any { words.contains(it) }) return Kind.PASSWORD
        if (USER_WORDS.any { words.contains(it) }) return Kind.MAYBE_USERNAME
        if (SKIP_WORDS.any { words.contains(it) }) return Kind.OTHER
        return if (node.className?.endsWith("EditText") == true) Kind.TEXT else Kind.OTHER
    }

    private companion object {
        val PASSWORD_WORDS = listOf("password", "passwort", "kennwort", "passwd", "pwd", "mot de passe")
        val USER_WORDS = listOf("user", "login", "email", "e-mail", "mail", "benutzer", "konto", "account", "identifiant")
        val SKIP_WORDS = listOf("search", "suche", "otp", "code", "pin")
    }
}
