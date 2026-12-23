package cn.lifelens.lifelens

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val storageChannelName = "cn.lifelens.lifelens/storage"
    private var storageResult: MethodChannel.Result? = null
    private var avatarResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storageChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isExternalStorageManager" -> result.success(canWritePublicStorage())
                    "openAllFilesAccessSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            storageResult = result
                            try {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                    Uri.parse("package:$packageName")
                                )
                                startActivityForResult(intent, ALL_FILES_ACCESS_REQUEST)
                            } catch (_: Exception) {
                                storageResult = null
                                result.success(null)
                            }
                        } else {
                            result.success(null)
                        }
                    }
                    "pickAvatarImage" -> {
                        avatarResult = result
                        try {
                            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                                type = "image/*"
                                addCategory(Intent.CATEGORY_OPENABLE)
                            }
                            startActivityForResult(
                                Intent.createChooser(intent, "选择助手头像"),
                                PICK_AVATAR_REQUEST
                            )
                        } catch (_: Exception) {
                            avatarResult = null
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == ALL_FILES_ACCESS_REQUEST) {
            storageResult?.success(null)
            storageResult = null
            return
        }
        if (requestCode == PICK_AVATAR_REQUEST) {
            val pending = avatarResult
            avatarResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                pending?.success(copyAvatarToPrivateDir(data.data!!))
            } else {
                pending?.success(null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun copyAvatarToPrivateDir(uri: Uri): String? {
        return try {
            val dir = File(filesDir, "avatars")
            dir.mkdirs()
            val dest = File(dir, "lens_${System.currentTimeMillis()}.jpg")
            contentResolver.openInputStream(uri)?.use { input ->
                dest.outputStream().use { output -> input.copyTo(output) }
            } ?: return null
            dest.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun canWritePublicStorage(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            true
        }

    companion object {
        private const val ALL_FILES_ACCESS_REQUEST = 2001
        private const val PICK_AVATAR_REQUEST = 2002
    }
}
