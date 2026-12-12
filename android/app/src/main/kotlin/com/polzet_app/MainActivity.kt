package com.polzet_app

import android.os.Build
import android.os.Bundle
import androidx.annotation.NonNull
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugins.GeneratedPluginRegistrant
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import androidx.core.app.Person
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import java.io.File

class MainActivity: FlutterFragmentActivity() {
    private val CHANNEL = "com.polzet_app/shortcuts"
    private val VIDEO_EDITOR_CHANNEL = "com.polzet_app/video_editor"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            // Android 15+ (API 35+)
            WindowCompat.setDecorFitsSystemWindows(window, false)
        }
    }
    
    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        GeneratedPluginRegistrant.registerWith(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "createConversationShortcut") {
                val shortcutId = call.argument<String>("shortcutId")
                val displayName = call.argument<String>("displayName")
                val iconPath = call.argument<String>("iconPath")
                
                if (shortcutId != null && displayName != null) {
                    try {
                        createConversationShortcut(shortcutId, displayName, iconPath)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHORTCUT_ERROR", e.message, null)
                    }
                } else {
                    result.error("INVALID_ARGUMENTS", "shortcutId and displayName are required", null)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VIDEO_EDITOR_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "extractVideoThumbnail") {
                val inputPath = call.argument<String>("inputPath")
                if (inputPath.isNullOrEmpty()) {
                    result.error("INVALID_ARGUMENTS", "inputPath is required", null)
                    return@setMethodCallHandler
                }
                Thread {
                    val bytes = VideoCropTranscoder.extractThumbnail(inputPath)
                    Handler(Looper.getMainLooper()).post {
                        result.success(bytes)
                    }
                }.start()
            } else if (call.method == "rotateVideo" || call.method == "processVideo") {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val degrees = call.argument<Int>("degrees") ?: 0
                val aspectRatio = (call.argument<Any>("aspectRatio") as? Number)?.toDouble()
                val rawMatrix = call.argument<List<Any>>("colorMatrix")
                val colorMatrix = rawMatrix?.mapNotNull { (it as? Number)?.toFloat() }?.toFloatArray()

                if (inputPath.isNullOrEmpty() || outputPath.isNullOrEmpty()) {
                    result.error("INVALID_ARGUMENTS", "inputPath and outputPath are required", null)
                    return@setMethodCallHandler
                }

                Thread {
                    try {
                        val hasCrop = aspectRatio != null && aspectRatio > 0.0
                        val hasColor = colorMatrix != null && colorMatrix.size == 20
                        val processedPath = if (hasCrop || hasColor) {
                            VideoCropTranscoder.cropAndRotate(
                                inputPath,
                                outputPath,
                                degrees,
                                aspectRatio ?: -1.0,
                                colorMatrix
                            )
                        } else {
                            VideoCropTranscoder.rotateLossless(inputPath, outputPath, degrees)
                        }
                        Handler(Looper.getMainLooper()).post {
                            result.success(processedPath)
                        }
                    } catch (e: Exception) {
                        Handler(Looper.getMainLooper()).post {
                            result.error("PROCESS_ERROR", e.message, null)
                        }
                    }
                }.start()
            } else {
                result.notImplemented()
            }
        }
    }
    
    private fun createConversationShortcut(shortcutId: String, displayName: String, iconPath: String?) {
        val intent = Intent(applicationContext, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("shortcut_chat_id", shortcutId)
        }
        
        val personBuilder = Person.Builder()
            .setName(displayName)
            .setKey(shortcutId)
            .setImportant(true)
            
        val shortcutBuilder = ShortcutInfoCompat.Builder(applicationContext, shortcutId)
            .setShortLabel(displayName)
            .setLongLived(true)
            .setIntent(intent)
            
        if (iconPath != null && File(iconPath).exists()) {
            val bitmap = decodeSampledBitmapFromFile(iconPath, 192, 192)
            if (bitmap != null) {
                val icon = IconCompat.createWithBitmap(bitmap)
                personBuilder.setIcon(icon)
                shortcutBuilder.setIcon(icon)
            }
        }
        
        shortcutBuilder.setPerson(personBuilder.build())
        
        ShortcutManagerCompat.pushDynamicShortcut(applicationContext, shortcutBuilder.build())
    }

    private fun decodeSampledBitmapFromFile(path: String, reqWidth: Int, reqHeight: Int): Bitmap? {
        return try {
            val options = BitmapFactory.Options().apply {
                inJustDecodeBounds = true
            }
            BitmapFactory.decodeFile(path, options)

            if (options.outWidth <= 0 || options.outHeight <= 0) {
                return null
            }

            options.inSampleSize = calculateInSampleSize(options, reqWidth, reqHeight)
            options.inJustDecodeBounds = false

            BitmapFactory.decodeFile(path, options)
        } catch (e: Exception) {
            null
        }
    }

    private fun calculateInSampleSize(options: BitmapFactory.Options, reqWidth: Int, reqHeight: Int): Int {
        val height = options.outHeight
        val width = options.outWidth
        var inSampleSize = 1

        if (height > reqHeight || width > reqWidth) {
            val halfHeight = height / 2
            val halfWidth = width / 2

            while (halfHeight / inSampleSize >= reqHeight && halfWidth / inSampleSize >= reqWidth) {
                inSampleSize *= 2
            }
        }

        return inSampleSize
    }
}
