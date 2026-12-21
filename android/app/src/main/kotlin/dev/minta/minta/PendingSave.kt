package dev.minta.minta

import android.os.SystemClock
import java.security.SecureRandom

/**
 * Übergabe eines zu speichernden Logins vom Autofill-Dienst an
 * [AutofillActivity] – nur im Arbeitsspeicher dieses Prozesses, nie in
 * einem Intent. Jeder Eintrag lässt sich genau einmal abholen und
 * verfällt nach 5 Minuten.
 */
object PendingSave {
    class Login(val username: String, val password: String)

    private class Slot(val login: Login, val until: Long)

    private const val TTL_MS = 5 * 60 * 1000L
    private val slots = HashMap<String, Slot>()
    private val random = SecureRandom()

    @Synchronized
    fun put(login: Login): String {
        purge()
        val bytes = ByteArray(16).also(random::nextBytes)
        val token = bytes.joinToString("") { "%02x".format(it) }
        slots[token] = Slot(login, SystemClock.elapsedRealtime() + TTL_MS)
        return token
    }

    @Synchronized
    fun take(token: String?): Login? {
        purge()
        return token?.let { slots.remove(it)?.login }
    }

    private fun purge() {
        val now = SystemClock.elapsedRealtime()
        slots.entries.removeAll { it.value.until < now }
    }
}
