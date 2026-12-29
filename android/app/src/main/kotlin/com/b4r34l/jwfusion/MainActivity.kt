package com.b4r34l.jwfusion

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import androidx.core.content.FileProvider
import com.google.android.play.core.review.ReviewManagerFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private var downloadsPickRequest: Int? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveFile" -> {
                        if (pendingResult != null) {
                            result.error("busy", "A save is already in progress.", null)
                            return@setMethodCallHandler
                        }
                        val fileName = call.argument<String>("fileName")
                        val bytes = call.argument<ByteArray>("bytes")
                        if (fileName.isNullOrEmpty() || bytes == null) {
                            result.error("bad_args", "fileName and bytes are required.", null)
                            return@setMethodCallHandler
                        }
                        pendingResult = result
                        pendingBytes = bytes
                        // application/octet-stream has no registered extension,
                        // so SAF keeps EXTRA_TITLE exactly as given. (file_picker
                        // instead sniffed the ZIP bytes, set application/zip,
                        // and SAF appended .zip - the double-extension bug.)
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/octet-stream"
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQUEST_CREATE_DOCUMENT)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareFile" -> try {
                        shareFile(call.argument<String>("path")!!)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("share_failed", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, REVIEW_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestReview" -> {
                        requestReview()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PLAY_PAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openPlayPage" -> try {
                        openPlayPage()
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("open_failed", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Starts the first backup pick in Downloads, where most backups land.
     *
     * Every pick is started by the file_picker plugin, which has no way to
     * set a starting folder on Android, so it is added on the way through.
     * After one successful pick Android itself reopens the folder last used,
     * which suits people who keep their backups somewhere else.
     */
    @Deprecated("Deprecated in Java")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        if (intent.action == Intent.ACTION_OPEN_DOCUMENT &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !pickPrefs().getBoolean(KEY_HAS_PICKED, false)
        ) {
            intent.putExtra(
                DocumentsContract.EXTRA_INITIAL_URI,
                DocumentsContract.buildDocumentUri(
                    "com.android.externalstorage.documents", "primary:Download"
                )
            )
            downloadsPickRequest = requestCode
        }
        @Suppress("DEPRECATION")
        super.startActivityForResult(intent, requestCode, options)
    }

    private fun pickPrefs() = getSharedPreferences("backup_picker", Context.MODE_PRIVATE)

    /**
     * Opens Android's share sheet with a copy of the merged backup. Only the
     * share folder is visible to the provider (res/xml/share_paths.xml), and
     * it only ever holds the last backup shared.
     */
    private fun shareFile(path: String) {
        val folder = File(cacheDir, "share")
        folder.deleteRecursively()
        val copy = File(path).copyTo(File(folder, File(path).name))
        val uri = FileProvider.getUriForFile(this, "$packageName.share", copy)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "application/octet-stream"
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri(copy.name, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(send, null))
    }

    /**
     * Opens JW Fusion's page in the Google Play app, or in the browser on a
     * device without it. In a task of its own, so installing the update there
     * doesn't close the page along with this app.
     */
    private fun openPlayPage() {
        fun view(address: String) = Intent(Intent.ACTION_VIEW, Uri.parse(address))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(
                view("market://details?id=$PLAY_ID").setPackage("com.android.vending")
            )
        } catch (e: ActivityNotFoundException) {
            startActivity(view("https://play.google.com/store/apps/details?id=$PLAY_ID"))
        }
    }

    /**
     * Asks Google Play to show its own review card. Play decides whether the
     * card appears (it has a quota) and never reports back, so every outcome,
     * including no Play Store or no connection, is deliberately silent.
     */
    private fun requestReview() {
        val manager = ReviewManagerFactory.create(this)
        manager.requestReviewFlow().addOnCompleteListener { request ->
            if (request.isSuccessful && !isFinishing && !isDestroyed) {
                manager.launchReviewFlow(this, request.result)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == downloadsPickRequest) {
            downloadsPickRequest = null
            if (resultCode == Activity.RESULT_OK) {
                pickPrefs().edit().putBoolean(KEY_HAS_PICKED, true).apply()
            }
        }
        if (requestCode != REQUEST_CREATE_DOCUMENT) return
        val result = pendingResult ?: return
        val bytes = pendingBytes
        pendingResult = null
        pendingBytes = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(null) // user cancelled
            return
        }
        val uri = data?.data
        if (uri == null || bytes == null) {
            result.error("no_uri", "No destination was returned.", null)
            return
        }
        try {
            val stream = contentResolver.openOutputStream(uri, "wt")
                ?: throw IllegalStateException("Could not open destination for writing.")
            stream.use { it.write(bytes) }
            result.success(uri.toString())
        } catch (e: Exception) {
            result.error("write_failed", e.message, null)
        }
    }

    companion object {
        private const val CHANNEL = "com.b4r34l.jwfusion/save_file"
        private const val SHARE_CHANNEL = "com.b4r34l.jwfusion/share_file"
        private const val KEY_HAS_PICKED = "hasPicked"
        private const val PLAY_PAGE_CHANNEL = "com.b4r34l.jwfusion/play_page"
        // Not packageName: test builds have another id, with no page on Play.
        private const val PLAY_ID = "com.b4r34l.jwfusion"
        private const val REVIEW_CHANNEL = "com.b4r34l.jwfusion/review"
        private const val REQUEST_CREATE_DOCUMENT = 0x4A57
    }
}
