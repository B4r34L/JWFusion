package com.b4r34l.jwfusion

import android.app.Activity
import android.content.Intent
import com.google.android.play.core.review.ReviewManagerFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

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
        private const val REVIEW_CHANNEL = "com.b4r34l.jwfusion/review"
        private const val REQUEST_CREATE_DOCUMENT = 0x4A57
    }
}
