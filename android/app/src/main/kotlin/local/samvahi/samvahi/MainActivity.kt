package local.samvahi.samvahi

import android.content.ActivityNotFoundException
import android.app.DownloadManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PersistableBundle
import android.provider.DocumentsContract
import android.provider.Settings
import android.security.keystore.KeyInfo
import android.security.keystore.KeyProperties
import android.view.WindowManager
import androidx.activity.result.contract.ActivityResultContracts
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.security.KeyFactory
import java.security.KeyStore
import java.security.MessageDigest
import java.security.PrivateKey
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import kotlin.concurrent.thread

/** Screenshot rules, Android's file screens, free space, and a read-only look at key protection. No cryptography. */
class MainActivity : FlutterFragmentActivity() {
    private var reply: MethodChannel.Result? = null
    private var file: File? = null

    private val saver = registerForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri ->
        finishWith(uri) { source, target -> save(source, target) }
    }
    private val opener = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        finishWith(uri) { target, source -> open(source, target) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Protected until the app has decided that the first screen may be captured.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "samvahi/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "sdk" -> result.success(Build.VERSION.SDK_INT)
                "secure" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "freeBytes" -> result.success(filesDir.usableSpace)
                "version" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                "canInstall" -> result.success(packageManager.canRequestPackageInstalls())
                "install" -> {
                    val path = call.argument<String>("path")!!
                    val expected = call.argument<String>("sha256")
                    thread {
                        val answer = try { install(File(path).canonicalFile, expected) } catch (_: Exception) { "failed" }
                        runOnUiThread { result.success(answer) }
                    }
                }
                "download" -> result.success(download(call.argument<String>("url")!!))
                "downloadState" -> {
                    val id = call.argument<Number>("id")!!.toLong()
                    val path = call.argument<String>("path")!!
                    thread {
                        val state = try { downloadState(id, File(path).canonicalFile) } catch (_: Exception) { mapOf("status" to "failed") }
                        runOnUiThread { result.success(state) }
                    }
                }
                // Google's scanning screen: it uses the camera itself, so Samvahi asks for no camera permission.
                "scan" -> {
                    val options = GmsBarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build()
                    GmsBarcodeScanning.getClient(this, options).startScan()
                        .addOnSuccessListener { result.success(it.rawValue ?: "") }
                        .addOnCanceledListener { result.success(null) }
                        .addOnFailureListener { result.success("") }
                }
                // Only secure web pages, in whatever browser the person uses.
                "openPage" -> {
                    val page = Uri.parse(call.argument<String>("url"))
                    result.success(page.scheme == "https" && try {
                        startActivity(Intent(Intent.ACTION_VIEW, page).addCategory(Intent.CATEGORY_BROWSABLE))
                        true
                    } catch (_: ActivityNotFoundException) {
                        false
                    })
                }
                "keyProtection" -> result.success(keyProtection())
                "keysOnDisk" -> {
                    val name = call.argument<String>("name")!!
                    val present = call.argument<Boolean>("present")!!
                    thread {
                        val done = keysOnDisk(name, present)
                        runOnUiThread { result.success(done) }
                    }
                }
                "saveFile" -> pick(result, call.argument("path")) { saver.launch(call.argument<String>("name")!!) }
                "openFile" -> pick(result, call.argument("path")) { opener.launch(arrayOf("*/*")) }
                "notificationSettings" -> {
                    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                    result.success(null)
                }
                "copy" -> {
                    val clip = ClipData.newPlainText("", call.arguments as String)
                    // The name of ClipDescription.EXTRA_IS_SENSITIVE, which older Android versions simply ignore.
                    clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
                    (getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(clip)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Fetches an update with Android's download manager, which carries on while the app is in the background or closed and
     * shows its progress in the notifications. Asking again for the same address picks up the download already there.
     */
    private fun download(url: String): Long {
        require(url.startsWith(RELEASES))
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val saved = getSharedPreferences("update", MODE_PRIVATE)
        val before = saved.getLong("id", -1)
        if (before >= 0) {
            val alive = saved.getString("url", null) == url && manager.query(DownloadManager.Query().setFilterById(before)).use {
                it.moveToFirst() && it.getInt(it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)) != DownloadManager.STATUS_FAILED
            }
            if (alive) return before
            manager.remove(before)
        }
        val id = manager.enqueue(
            DownloadManager.Request(Uri.parse(url))
                .setTitle("Samvahi update")
                .setMimeType("application/vnd.android.package-archive")
                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                .setDestinationInExternalFilesDir(this, null, "update.apk"),
        )
        saved.edit().putString("url", url).putLong("id", id).apply()
        return id
    }

    /** A finished download is copied into the app's private folder, where [install] checks it, and then removed. */
    private fun downloadState(id: Long, target: File): Map<String, Any> {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        var status = DownloadManager.STATUS_FAILED
        var got = 0L
        var total = 0L
        manager.query(DownloadManager.Query().setFilterById(id)).use {
            if (it.moveToFirst()) {
                status = it.getInt(it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                got = it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
                total = it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
            }
        }
        val tooLarge = got > MAX_UPDATE || total > MAX_UPDATE
        if (status != DownloadManager.STATUS_SUCCESSFUL && status != DownloadManager.STATUS_FAILED && !tooLarge) {
            return mapOf("status" to "running", "share" to if (total > 0) got.toDouble() / total else 0.0)
        }
        val done = status == DownloadManager.STATUS_SUCCESSFUL && !tooLarge && target.path.startsWith(filesDir.canonicalPath + File.separator)
        if (done) {
            android.os.ParcelFileDescriptor.AutoCloseInputStream(manager.openDownloadedFile(id)).use { input ->
                target.outputStream().use { input.copyTo(it) }
            }
        }
        manager.remove(id)
        return mapOf("status" to if (done) "done" else "failed")
    }

    /**
     * Hands a newer version of this app to Android's installer. Android accepts it only when it is signed with the same key,
     * and keeps the app's data. The person confirms, unless Android allows an app to update itself without asking.
     */
    private fun install(apk: File, expected: String?): String {
        if (!apk.path.startsWith(filesDir.canonicalPath + File.separator)) return "failed"
        if (!packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return "permission"
        }
        if (expected != null) {
            val digest = MessageDigest.getInstance("SHA-256")
            apk.inputStream().use { input ->
                val buffer = ByteArray(1 shl 16)
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    digest.update(buffer, 0, n)
                }
            }
            if (!digest.digest().joinToString("") { "%02x".format(it) }.equals(expected, ignoreCase = true)) return "failed"
        }
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(packageName)
        if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("update", 0, apk.length()).use { out ->
                apk.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val status = Intent(this, MainActivity::class.java).setAction(INSTALL_STATUS)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
            session.commit(PendingIntent.getActivity(this, id, status, flags).intentSender)
        }
        return "started"
    }

    override fun onNewIntent(intent: Intent) {
        // Android's answer to an install: when it wants the person's yes, show its own screen for that.
        if (intent.action == INSTALL_STATUS) {
            if (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1) == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)?.let(::startActivity)
            }
            return
        }
        super.onNewIntent(intent)
    }

    private fun pick(result: MethodChannel.Result, path: String?, launch: () -> Unit) {
        val f = path?.let { File(it).canonicalFile }
        if (reply != null || f == null || !f.path.startsWith(filesDir.canonicalPath + File.separator)) return result.success("failed")
        reply = result
        file = f
        try {
            launch()
        } catch (_: android.content.ActivityNotFoundException) {
            reply = null
            result.success("failed")
        }
    }

    private fun finishWith(uri: Uri?, work: (File, Uri) -> Boolean) {
        val result = reply ?: return
        val f = file!!
        reply = null
        if (uri == null) return result.success("cancelled")
        thread {
            val ok = try { work(f, uri) } catch (_: Exception) { false }
            runOnUiThread { result.success(if (ok) "done" else "failed") }
        }
    }

    /** Writes, then reads the saved file back and compares it. A bad copy is removed. */
    private fun save(source: File, target: Uri): Boolean {
        contentResolver.openOutputStream(target, "wt")!!.use { out -> source.inputStream().use { it.copyTo(out) } }
        val same = contentResolver.openInputStream(target)!!.buffered().use { a -> source.inputStream().buffered().use { b -> same(a, b) } }
        if (!same) DocumentsContract.deleteDocument(contentResolver, target)
        return same
    }

    private fun same(a: InputStream, b: InputStream): Boolean {
        while (true) {
            val x = a.read()
            if (x != b.read()) return false
            if (x == -1) return true
        }
    }

    private fun open(source: Uri, target: File): Boolean {
        contentResolver.openInputStream(source)!!.use { input ->
            target.outputStream().use { out ->
                val buffer = ByteArray(1 shl 16)
                var total = 0L
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) return true
                    total += n
                    if (total > MAX_BACKUP) break
                    out.write(buffer, 0, n)
                }
            }
        }
        target.delete()
        return false
    }

    /**
     * flutter_secure_storage saves with apply(), which returns before the key is on disk. A stop in that moment would leave a
     * database without its key. Android documents that commit() on the same preferences waits for every earlier apply() and
     * reports whether the write succeeded, so that is the guarantee used here. No file is read or parsed.
     *
     * The three names belong to the package (pinned to 11.2.0). If they ever change, the key isn't found and setup is refused.
     */
    private fun keysOnDisk(name: String, present: Boolean): Boolean = try {
        fun prefs(file: String) = getSharedPreferences(file, MODE_PRIVATE)
        val written = listOf("FlutterSecureStorageConfiguration:FlutterSecureStorage", "FlutterSecureKeyStorage", "FlutterSecureStorage")
            .all { prefs(it).edit().commit() }
        val stored = prefs("FlutterSecureStorage").all.any { it.key.endsWith("_$name") && !(it.value as? String).isNullOrEmpty() }
        written && if (present) stored && prefs("FlutterSecureKeyStorage").all.isNotEmpty() else !stored
    } catch (_: Exception) {
        false
    }

    /** The weakest protection among this app's own keys: strongbox, hardware, software or unknown. */
    private fun keyProtection(): String = try {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val levels = store.aliases().toList().mapNotNull { alias ->
            when (val key = store.getKey(alias, null)) {
                is PrivateKey -> KeyFactory.getInstance(key.algorithm, "AndroidKeyStore").getKeySpec(key, KeyInfo::class.java)
                is SecretKey -> SecretKeyFactory.getInstance(key.algorithm, "AndroidKeyStore").getKeySpec(key, KeyInfo::class.java) as KeyInfo
                else -> null
            }
        }.map(::level)
        listOf("unknown", "software", "hardware", "strongbox").firstOrNull { it in levels } ?: "unknown"
    } catch (_: Exception) {
        "unknown"
    }

    private fun level(info: KeyInfo): String {
        if (Build.VERSION.SDK_INT >= 31) return when (info.securityLevel) {
            KeyProperties.SECURITY_LEVEL_STRONGBOX -> "strongbox"
            KeyProperties.SECURITY_LEVEL_TRUSTED_ENVIRONMENT, KeyProperties.SECURITY_LEVEL_UNKNOWN_SECURE -> "hardware"
            KeyProperties.SECURITY_LEVEL_SOFTWARE -> "software"
            else -> "unknown"
        }
        @Suppress("DEPRECATION")
        return if (info.isInsideSecureHardware) "hardware" else "software"
    }

    private companion object {
        const val MAX_BACKUP = 256L * 1024 * 1024
        const val MAX_UPDATE = 300L shl 20
        const val RELEASES = "https://github.com/navarojreddy48/samvahi/releases/download/"
        const val INSTALL_STATUS = "samvahi.INSTALL_STATUS"
    }
}
