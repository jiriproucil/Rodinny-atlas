package cz.rodinnyatlas.family_atlas

import android.content.ContentResolver
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private companion object {
        const val SAVE_BACKUP = 0x4154
    }

    private class Backup(val file: File, val size: Long, val result: MethodChannel.Result)

    private var channel: MethodChannel? = null
    private var pending: Backup? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cz.rodinnyatlas/backup")
        channel?.setMethodCallHandler(::saveBackup)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        pending?.result?.error("backup_interrupted", "Backup interrupted", null)
        pending = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun saveBackup(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "saveBackup") return result.notImplemented()
        if (pending != null) return result.error("backup_busy", "Backup in progress", null)

        val args = call.arguments as? Map<*, *>
        val path = args?.get("path") as? String
        val name = args?.get("name") as? String
        if (path == null || !File(path).isAbsolute || name == null ||
            !name.endsWith(".atlas", ignoreCase = true) ||
            name.any { it == '/' || it == '\\' || it.isISOControl() }
        ) {
            return result.error("backup_invalid", "Invalid backup path or name", null)
        }

        try {
            val source = File(path).canonicalFile
            val privateFile = listOf(filesDir, cacheDir).any {
                source.path.startsWith(it.canonicalPath + File.separator)
            }
            if (!privateFile || !source.isFile || source.length() == 0L) {
                return result.error("backup_invalid", "Invalid backup source", null)
            }
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_TITLE, name)
            }
            pending = Backup(source, source.length(), result)
            startActivityForResult(intent, SAVE_BACKUP)
        } catch (e: Exception) {
            pending = null
            result.error("backup_picker", e.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val request = pending
        if (requestCode != SAVE_BACKUP || request == null) {
            return super.onActivityResult(requestCode, resultCode, data)
        }
        val uri = data?.data
        if (resultCode == RESULT_CANCELED) {
            pending = null
            return request.result.success(false)
        }
        if (resultCode != RESULT_OK || uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT) {
            pending = null
            return request.result.error("backup_destination", "Invalid destination", null)
        }

        // Keep the entire archive off the platform channel and the UI thread.
        thread(name = "Atlas backup") {
            val error = try {
                request.file.inputStream().use { input ->
                    val stream = contentResolver.openOutputStream(uri, "wt")
                        ?: throw IOException("Cannot open destination")
                    stream.use { output ->
                        if (input.copyTo(output, 256 * 1024) != request.size) {
                            throw IOException("Incomplete backup")
                        }
                        output.flush()
                    }
                }
                null
            } catch (e: Exception) {
                e
            }
            runOnUiThread {
                if (pending !== request) return@runOnUiThread
                pending = null
                if (error == null) request.result.success(true)
                else request.result.error("backup_write", error.message, null)
            }
        }
    }
}
