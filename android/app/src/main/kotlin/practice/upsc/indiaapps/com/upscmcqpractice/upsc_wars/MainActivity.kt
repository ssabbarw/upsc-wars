package practice.upsc.indiaapps.com.upscmcqpractice

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import androidx.activity.enableEdgeToEdge
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.util.zip.Inflater
import java.util.zip.InflaterInputStream
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val TAG = "UpscWarsIntent"
        private const val SHARE_CHANNEL = "upsc_wars/share"
        private const val SHARE_EVENTS = "upsc_wars/share/events"
        private const val ASSET_COPY_CHANNEL = "upsc_wars/asset_copy"
        private const val CONSUMED_EXTRA = "upsc_wars_share_consumed"
    }

    @Volatile
    private var pendingArticleUrl: String? = null
    private var shareEvents: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "consumeSharedArticleUrl") {
                    val url = pendingArticleUrl
                    pendingArticleUrl = null
                    logDebug("consumeSharedArticleUrl=$url")
                    result.success(url)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ASSET_COPY_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "copyAssetToFile") {
                    val assetPath = call.argument<String>("assetPath")
                    val targetPath = call.argument<String>("targetPath")
                    if (assetPath.isNullOrBlank() || targetPath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "assetPath and targetPath are required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val lookupKey = FlutterInjector.instance()
                                .flutterLoader()
                                .getLookupKeyForAsset(assetPath)
                            val targetFile = File(targetPath)
                            targetFile.parentFile?.mkdirs()
                            val tmpFile = File("$targetPath.tmp")
                            if (tmpFile.exists()) tmpFile.delete()
                            if (assetPath.endsWith(".enc")) {
                                decryptAndInflateAsset(lookupKey, tmpFile)
                            } else {
                                assets.open(lookupKey).use { input ->
                                    FileOutputStream(tmpFile).use { output ->
                                        val buffer = ByteArray(64 * 1024)
                                        while (true) {
                                            val read = input.read(buffer)
                                            if (read == -1) break
                                            output.write(buffer, 0, read)
                                        }
                                        output.flush()
                                        output.fd.sync()
                                    }
                                }
                            }
                            if (targetFile.exists()) targetFile.delete()
                            if (!tmpFile.renameTo(targetFile)) {
                                throw IllegalStateException("Failed to rename $tmpFile to $targetFile")
                            }
                            runOnUiThread { result.success(null) }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("COPY_FAILED", e.message, null)
                            }
                        }
                    }.start()
                } else {
                    result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_EVENTS)
            .setStreamHandler(
                object : EventChannel.StreamHandler {
                    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                        shareEvents = events
                        pendingArticleUrl?.let { url ->
                            events?.success(url)
                        }
                    }

                    override fun onCancel(arguments: Any?) {
                        shareEvents = null
                    }
                },
            )
    }

    /**
     * Streaming AES-256-GCM decrypt + zlib inflate for `UWQ1` assets
     * (see tools/prepare_question_db.py). Two passes over temp files keep
     * peak memory at one 64 KB buffer plus one decrypted chunk.
     */
    private fun decryptAndInflateAsset(lookupKey: String, tmpFile: File) {
        val compressedTmp = File("${tmpFile.path}.zlib")
        try {
            val secretKey = SecretKeySpec(QuestionDbKey.keyBytes, "AES")
            assets.open(lookupKey).use { input ->
                val header = ByteArray(12)
                readFully(input, header)
                if (String(header, 0, 4, Charsets.US_ASCII) != "UWQ1") {
                    throw IllegalStateException("Bad encrypted DB header")
                }
                val baseNonce = header.copyOfRange(4, 12)
                FileOutputStream(compressedTmp).use { output ->
                    var index = 0
                    while (true) {
                        val lenBytes = ByteArray(4)
                        val read = readUpTo(input, lenBytes)
                        if (read == -1) break
                        if (read != 4) {
                            throw IllegalStateException("Truncated chunk length")
                        }
                        val ctLength = ByteBuffer.wrap(lenBytes).int
                        if (ctLength < 16) {
                            throw IllegalStateException("Invalid chunk length $ctLength")
                        }
                        val cipherText = ByteArray(ctLength)
                        readFully(input, cipherText)
                        val nonce = ByteArray(12)
                        System.arraycopy(baseNonce, 0, nonce, 0, 8)
                        ByteBuffer.wrap(nonce).putInt(8, index)
                        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                        cipher.init(
                            Cipher.DECRYPT_MODE,
                            secretKey,
                            GCMParameterSpec(128, nonce),
                        )
                        output.write(cipher.doFinal(cipherText))
                        index++
                    }
                    if (index == 0) {
                        throw IllegalStateException("Encrypted DB contained no chunks")
                    }
                    output.flush()
                    output.fd.sync()
                }
            }
            FileInputStream(compressedTmp).use { compressedIn ->
                InflaterInputStream(compressedIn, Inflater(false)).use { inflated ->
                    FileOutputStream(tmpFile).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        while (true) {
                            val read = inflated.read(buffer)
                            if (read == -1) break
                            output.write(buffer, 0, read)
                        }
                        output.flush()
                        output.fd.sync()
                    }
                }
            }
        } finally {
            if (compressedTmp.exists()) compressedTmp.delete()
        }
    }

    private fun readFully(input: InputStream, buffer: ByteArray) {
        var offset = 0
        while (offset < buffer.size) {
            val read = input.read(buffer, offset, buffer.size - offset)
            if (read == -1) {
                throw IllegalStateException("Unexpected end of encrypted DB")
            }
            offset += read
        }
    }

    private fun readUpTo(input: InputStream, buffer: ByteArray): Int {
        var offset = 0
        while (offset < buffer.size) {
            val read = input.read(buffer, offset, buffer.size - offset)
            if (read == -1) return if (offset == 0) -1 else offset
            offset += read
        }
        return offset
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Play Console looks for this call. FlutterActivity is a plain Activity,
        // so the host is FlutterFragmentActivity (a ComponentActivity). Call it
        // before super so Android 14 and below draw edge-to-edge too, not only
        // Android 15+ where targetSdk 36 forces it.
        enableEdgeToEdge()
        logIntent("onCreate", intent)
        rewriteShareIntent(intent)
        super.onCreate(savedInstanceState)
        // The embedding then paints a translucent status bar. Put edge-to-edge back.
        enableEdgeToEdge()
        ensureNotificationChannel()
    }

    private fun logDebug(message: String) {
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) == 0) return
        Log.i(TAG, message)
    }

    /** Dumps action/data/extras so notification-tap delivery can be traced. */
    private fun logIntent(where: String, intent: Intent?) {
        if (intent == null) {
            logDebug("$where intent=null")
            return
        }
        val extras = intent.extras
        val keys = extras?.keySet()?.joinToString(",") ?: "none"
        val payload = extras?.getString("payload")
        logDebug(
            "$where action=${intent.action} data=${intent.data} " +
                "type=${intent.type} flags=0x${Integer.toHexString(intent.flags)} " +
                "extraKeys=[$keys] payload=$payload",
        )
    }

    /**
     * FCM uses the channel declared in AndroidManifest meta-data.
     * Create it with IMPORTANCE_HIGH so notifications show as heads-up banners.
     * Safe to call multiple times — Android no-ops if the channel already exists.
     */
    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channelId = getString(R.string.default_notification_channel_id)
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(channelId) != null) return
        val channel = NotificationChannel(
            channelId,
            "UPSC Wars Alerts",
            NotificationManager.IMPORTANCE_MAX,
        ).apply {
            description = "Breaking news quizzes and battle invites"
            enableVibration(true)
        }
        nm.createNotificationChannel(channel)
    }

    override fun onNewIntent(intent: Intent) {
        logIntent("onNewIntent", intent)
        rewriteShareIntent(intent)
        setIntent(intent)
        super.onNewIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        rewriteShareIntent(intent)
    }

    /**
     * Chrome/Samsung Internet share a page as ACTION_SEND text / ClipData.
     * Convert that to upscwars://pulse-article?url=… so app_links can open
     * the Pulse article screen, and also keep the URL for a Dart MethodChannel
     * fallback (app_links often ignores ACTION_SEND).
     */
    private fun rewriteShareIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.getBooleanExtra(CONSUMED_EXTRA, false)) return
        val articleUrl = extractSharedHttpUrl(intent) ?: return
        intent.putExtra(CONSUMED_EXTRA, true)
        captureArticleUrl(articleUrl)
        if (Intent.ACTION_SEND != intent.action &&
            Intent.ACTION_SEND_MULTIPLE != intent.action
        ) {
            return
        }
        val dest = Uri.Builder()
            .scheme("upscwars")
            .authority("pulse-article")
            .appendQueryParameter("url", articleUrl)
            .build()
        intent.action = Intent.ACTION_VIEW
        intent.data = dest
        intent.addCategory(Intent.CATEGORY_BROWSABLE)
        logDebug("rewrote share -> $dest")
    }

    private fun captureArticleUrl(url: String) {
        pendingArticleUrl = url
        shareEvents?.success(url)
    }

    private fun extractSharedHttpUrl(intent: Intent): String? {
        val chunks = mutableListOf<String>()
        extraText(intent, Intent.EXTRA_TEXT)?.let(chunks::add)
        extraText(intent, Intent.EXTRA_SUBJECT)?.let(chunks::add)
        extraText(intent, Intent.EXTRA_HTML_TEXT)?.let(chunks::add)
        extraText(intent, Intent.EXTRA_PROCESS_TEXT)?.let(chunks::add)
        intent.dataString?.let(chunks::add)

        val clip = intent.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) {
                val item = clip.getItemAt(i)
                item.text?.toString()?.let(chunks::add)
                item.htmlText?.let(chunks::add)
                item.uri?.toString()?.let(chunks::add)
            }
        }

        streamUri(intent)?.toString()?.let(chunks::add)
        collectExtraStrings(intent, chunks)

        for (chunk in chunks) {
            val url = firstHttpUrl(chunk)
            if (url != null) return url
        }
        return null
    }

    @Suppress("DEPRECATION")
    private fun collectExtraStrings(intent: Intent, chunks: MutableList<String>) {
        val extras = intent.extras ?: return
        for (key in extras.keySet()) {
            if (key == CONSUMED_EXTRA) continue
            when (val value = extras.get(key)) {
                is CharSequence -> chunks.add(value.toString())
                is Uri -> chunks.add(value.toString())
                is Array<*> -> value.forEach { item ->
                    when (item) {
                        is CharSequence -> chunks.add(item.toString())
                        is Uri -> chunks.add(item.toString())
                    }
                }
            }
        }
    }

    private fun extraText(intent: Intent, key: String): String? {
        return intent.getCharSequenceExtra(key)?.toString()
            ?: intent.getStringExtra(key)
    }

    private fun streamUri(intent: Intent): Uri? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    }

    private fun firstHttpUrl(text: String): String? {
        val trimmed = text.trim().trim('<', '>')
        if (trimmed.startsWith("upscwars://", ignoreCase = true)) {
            val nested = Uri.parse(trimmed).getQueryParameter("url")
            if (!nested.isNullOrBlank()) return firstHttpUrl(nested)
        }
        val regex = Regex("""https?://[^\s<>"'\)\]]+""", RegexOption.IGNORE_CASE)
        val match = regex.find(trimmed)
        if (match != null) {
            return match.value.trim().trimEnd('.', ',', ']', ')')
        }
        if (trimmed.startsWith("www.", ignoreCase = true)) {
            return "https://$trimmed"
        }
        return null
    }
}
