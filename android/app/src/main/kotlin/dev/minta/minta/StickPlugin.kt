package dev.minta.minta

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.storage.StorageManager
import android.os.StatFs
import android.os.storage.StorageVolume
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Brücke zum USB-Stick.
 *
 * - Erkennung: USB-Geräte (Massenspeicher-Klasse) + eingehängte, entfernbare Volumes.
 * - Zugriff: nur über das Storage Access Framework (Dateiauswahl), keine Speicher-Berechtigung.
 * - Auf dem Handy bleibt nur die Android-Freigabe (welcher Stick darf gelesen werden),
 *   nie Inhalte oder Schlüssel.
 */
class StickPlugin(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val methods = MethodChannel(messenger, "minta/stick")
    private val events = EventChannel(messenger, "minta/stick/events")
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private val storage = activity.getSystemService(Context.STORAGE_SERVICE) as StorageManager
    private val usb = activity.getSystemService(Context.USB_SERVICE) as UsbManager

    private var sink: EventChannel.EventSink? = null
    private var pendingAccess: Pair<String, MethodChannel.Result>? = null
    private var lastSent: List<Map<String, String>>? = null

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            log("Broadcast ${intent.action?.substringAfterLast('.')}")
            when (intent.action) {
                // Physisch abgezogen: sofort melden, nicht erst auf das Aushängen warten.
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    send(emptyList())
                    rescanSoon()
                }
                UsbManager.ACTION_USB_DEVICE_ATTACHED -> rescanSoon()
                else -> send(scan())
            }
        }
    }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    // ---- Erkennung ------------------------------------------------------

    private fun removableVolumes(): List<StorageVolume> = storage.storageVolumes.filter {
        it.isRemovable && it.uuid != null && it.state == Environment.MEDIA_MOUNTED
    }

    /**
     * Liste der gesteckten Sticks = eingehängte, entfernbare Volumes.
     *
     * Test 1 hat zusätzlich einen USB-Massenspeicher in `UsbManager` verlangt – auf dem Pixel
     * wurde der Stick damit nicht erkannt. Die USB-Info wird nur noch protokolliert.
     */
    private fun scan(): List<Map<String, String>> = removableVolumes().map {
        mapOf("id" to it.uuid!!, "label" to (it.getDescription(activity) ?: "USB-Stick"))
    }

    private fun send(list: List<Map<String, String>>) {
        if (list == lastSent) return
        log("melde ${list.size} Stick(s): ${list.joinToString { it["label"] + " " + it["id"] }}")
        lastSent = list
        sink?.success(list)
    }

    // ---- Diagnose --------------------------------------------------------

    private val eventLog = ArrayDeque<String>()
    private val started = System.currentTimeMillis()

    private fun log(msg: String) {
        val t = (System.currentTimeMillis() - started) / 100 / 10.0
        eventLog.addLast("+${t}s $msg")
        while (eventLog.size > 40) eventLog.removeFirst()
    }

    private fun diagnose(): String = buildString {
        appendLine("Minta-Diagnose")
        appendLine("Gerät: ${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
        appendLine()
        appendLine("USB-Geräte (${usb.deviceList.size}):")
        for (dev in usb.deviceList.values) {
            val classes = (0 until dev.interfaceCount).map { dev.getInterface(it).interfaceClass }
            appendLine("- ${dev.productName ?: "?"} vid=${dev.vendorId} pid=${dev.productId} klassen=$classes")
        }
        appendLine()
        appendLine("Laufwerke (${storage.storageVolumes.size}):")
        for (v in storage.storageVolumes) {
            appendLine(
                "- ${v.getDescription(activity)} | entfernbar=${v.isRemovable} primär=${v.isPrimary} " +
                    "uuid=${v.uuid} status=${v.state}",
            )
        }
        appendLine()
        appendLine("Freigaben: ${activity.contentResolver.persistedUriPermissions.size}")
        appendLine("Gemeldet: ${lastSent?.size ?: "noch nichts"}")
        appendLine()
        appendLine("Ereignisse:")
        eventLog.forEach { appendLine(it) }
    }

    /** Nach dem Anstecken braucht Android einige Sekunden zum Einhängen. */
    private fun rescanSoon() {
        for (delay in longArrayOf(500, 1500, 3000, 5000, 8000, 12000)) {
            main.postDelayed({ send(scan()) }, delay)
        }
    }

    private val volumeCallback: Any? = if (Build.VERSION.SDK_INT >= 30) {
        object : StorageManager.StorageVolumeCallback() {
            override fun onStateChanged(volume: StorageVolume) {
                main.post {
                    log("Volume ${volume.uuid} → ${volume.state}")
                    send(scan())
                }
            }
        }
    } else {
        null
    }

    fun onResume() {
        log("App im Vordergrund")
        send(scan())
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        lastSent = null
        val filter = IntentFilter().apply {
            addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        val media = IntentFilter().apply {
            addAction(Intent.ACTION_MEDIA_MOUNTED)
            addAction(Intent.ACTION_MEDIA_UNMOUNTED)
            addAction(Intent.ACTION_MEDIA_EJECT)
            addAction(Intent.ACTION_MEDIA_REMOVED)
            addAction(Intent.ACTION_MEDIA_BAD_REMOVAL)
            addDataScheme("file")
        }
        register(filter)
        register(media)
        if (Build.VERSION.SDK_INT >= 30) {
            storage.registerStorageVolumeCallback(
                activity.mainExecutor,
                volumeCallback as StorageManager.StorageVolumeCallback,
            )
        }
        log("Überwachung gestartet")
        send(scan())
    }

    private fun register(filter: IntentFilter) {
        if (Build.VERSION.SDK_INT >= 33) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            activity.registerReceiver(receiver, filter)
        }
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        runCatching { activity.unregisterReceiver(receiver) }
        if (Build.VERSION.SDK_INT >= 30) {
            runCatching {
                storage.unregisterStorageVolumeCallback(volumeCallback as StorageManager.StorageVolumeCallback)
            }
        }
    }

    fun dispose() {
        onCancel(null)
        main.removeCallbacksAndMessages(null)
        io.shutdown()
    }

    // ---- Freigabe (SAF) --------------------------------------------------

    /**
     * Wurzel des Sticks. Im CI-Test-Build ein Unterordner: Der Emulator kennt nur
     * SD-Karten, und deren oberste Ebene lässt Android nicht freigeben (USB-Sticks schon).
     */
    private fun rootDocId(id: String) = if (BuildConfig.MINTA_CI) "$id:$CI_STICK_DIR" else "$id:"

    private fun treeUri(id: String): Uri? = activity.contentResolver.persistedUriPermissions
        .firstOrNull {
            it.isReadPermission && it.isWritePermission &&
                runCatching { DocumentsContract.getTreeDocumentId(it.uri) }.getOrNull() == rootDocId(id)
        }?.uri

    private fun requestAccess(id: String, result: MethodChannel.Result) {
        if (pendingAccess != null) {
            result.error("busy", "Freigabe läuft bereits", null)
            return
        }
        val volume = removableVolumes().firstOrNull { it.uuid == id }
        val intent = if (volume != null && Build.VERSION.SDK_INT >= 29) {
            volume.createOpenDocumentTreeIntent()
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        }
        pendingAccess = id to result
        activity.startActivityForResult(intent, REQUEST_ACCESS)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_ACCESS) return false
        val (id, result) = pendingAccess ?: return true
        pendingAccess = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success("cancelled")
            return true
        }
        val docId = runCatching { DocumentsContract.getTreeDocumentId(uri) }.getOrNull()
        when {
            docId == null || !docId.startsWith(rootDocId(id)) -> result.success("wrongVolume")
            docId != rootDocId(id) -> result.success("wrongFolder")
            else -> {
                activity.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
                result.success("granted")
            }
        }
        return true
    }

    // ---- Dateien ---------------------------------------------------------

    private fun findChild(tree: Uri, parentId: String, name: String): String? {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        activity.contentResolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                if (c.getString(1) == name) return c.getString(0)
            }
        }
        return null
    }

    /** Dokument-ID zu `a/b/c`, optional Ordner unterwegs anlegen. */
    private fun resolve(tree: Uri, id: String, parts: List<String>, createDirs: Boolean): String? {
        var current = rootDocId(id)
        for (part in parts) {
            current = findChild(tree, current, part) ?: if (createDirs) {
                val parent = DocumentsContract.buildDocumentUriUsingTree(tree, current)
                val created = DocumentsContract.createDocument(
                    activity.contentResolver, parent, DocumentsContract.Document.MIME_TYPE_DIR, part,
                ) ?: return null
                DocumentsContract.getDocumentId(created)
            } else {
                return null
            }
        }
        return current
    }

    private fun read(id: String, path: String): ByteArray? {
        val tree = treeUri(id) ?: throw IllegalStateException("Kein Zugriff auf den Stick")
        val docId = resolve(tree, id, path.split('/'), false) ?: return null
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, docId)
        return activity.contentResolver.openInputStream(uri)?.use { it.readBytes() }
    }

    private fun write(id: String, path: String, bytes: ByteArray) {
        val tree = treeUri(id) ?: throw IllegalStateException("Kein Zugriff auf den Stick")
        val parts = path.split('/')
        val name = parts.last()
        val dirId = resolve(tree, id, parts.dropLast(1), true)
            ?: throw IllegalStateException("Ordner konnte nicht angelegt werden")
        val dir = DocumentsContract.buildDocumentUriUsingTree(tree, dirId)
        val resolver = activity.contentResolver

        // 1) In temporäre Datei schreiben und auf den Stick zwingen (fsync).
        findChild(tree, dirId, "$name.tmp")?.let {
            DocumentsContract.deleteDocument(resolver, DocumentsContract.buildDocumentUriUsingTree(tree, it))
        }
        val tmp = DocumentsContract.createDocument(resolver, dir, "application/octet-stream", "$name.tmp")
            ?: throw IllegalStateException("Datei konnte nicht angelegt werden")
        resolver.openFileDescriptor(tmp, "wt")!!.use { pfd ->
            FileOutputStream(pfd.fileDescriptor).use { out ->
                out.write(bytes)
                out.flush()
                pfd.fileDescriptor.sync()
            }
        }
        // 2) Alte Datei weg, temporäre umbenennen.
        findChild(tree, dirId, name)?.let {
            DocumentsContract.deleteDocument(resolver, DocumentsContract.buildDocumentUriUsingTree(tree, it))
        }
        DocumentsContract.renameDocument(resolver, tmp, name)
            ?: throw IllegalStateException("Umbenennen fehlgeschlagen")
    }

    private fun delete(id: String, path: String) {
        val tree = treeUri(id) ?: throw IllegalStateException("Kein Zugriff auf den Stick")
        val docId = resolve(tree, id, path.split('/'), false) ?: return
        DocumentsContract.deleteDocument(
            activity.contentResolver, DocumentsContract.buildDocumentUriUsingTree(tree, docId),
        )
    }

    private fun list(id: String, path: String): List<String> {
        val tree = treeUri(id) ?: throw IllegalStateException("Kein Zugriff auf den Stick")
        val dirId = resolve(tree, id, path.split('/'), false) ?: return emptyList()
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, dirId)
        val names = mutableListOf<String>()
        activity.contentResolver.query(
            children, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null,
        )?.use { c -> while (c.moveToNext()) names.add(c.getString(0)) }
        return names
    }

    /** Grösse/frei über das Dateisystem des Volumes (nur Zahlen, keine Inhalte). */
    private fun space(id: String): Map<String, Long>? {
        val volume = storage.storageVolumes.firstOrNull { it.uuid == id } ?: return null
        val dir = if (Build.VERSION.SDK_INT >= 30) volume.directory else null
        val path = dir?.path ?: "/storage/$id"
        return runCatching {
            val fs = StatFs(path)
            mapOf("total" to fs.totalBytes, "free" to fs.availableBytes)
        }.getOrNull()
    }

    // ---- Kanal -----------------------------------------------------------

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        when (call.method) {
            "diagnose" -> result.success(diagnose())
            "hasAccess" -> result.success(id != null && treeUri(id) != null)
            "requestAccess" -> if (id == null) result.error("args", "id fehlt", null) else requestAccess(id, result)
            "read" -> background(result) { read(id!!, call.argument<String>("path")!!) }
            "write" -> background(result) {
                write(id!!, call.argument<String>("path")!!, call.argument<ByteArray>("data")!!)
                null
            }
            "delete" -> background(result) {
                delete(id!!, call.argument<String>("path")!!)
                null
            }
            "list" -> background(result) { list(id!!, call.argument<String>("path")!!) }
            "space" -> background(result) { space(id!!) }
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            val outcome = runCatching(work)
            main.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("io", it.message ?: it.javaClass.simpleName, null) },
                )
            }
        }
    }

    companion object {
        /** Nur im CI-Test-Build, siehe [rootDocId]. */
        const val CI_STICK_DIR = "minta-stick"

        private const val REQUEST_ACCESS = 0x4D49 // "MI"
    }
}
