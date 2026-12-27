package com.dulcegestion.mobile

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Guarda el ticket comercial (PNG) en la galería del dispositivo.
 *
 * - Android 10+ (API 29+): MediaStore en «Pictures/DulceGestion», sin permisos.
 * - Android 6–9 (API 23–28): carpeta pública de imágenes con
 *   WRITE_EXTERNAL_STORAGE solicitado en tiempo de ejecución.
 */
class ReceiptExportChannelHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    companion object {
        const val PERMISSION_REQUEST = 272
        private const val ALBUM = "DulceGestion"
        private const val MAX_BYTES = 25 * 1024 * 1024
        private val NAME = Regex("^[A-Za-z0-9_.-]{1,120}\\.png$")
        private val PNG = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47)
    }

    private val channel = MethodChannel(messenger, "dulcegestion/receipt_export")
    private val main = Handler(Looper.getMainLooper())
    private var pending: Triple<ByteArray, String, MethodChannel.Result>? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "saveImage") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val args = call.arguments as? Map<*, *>
            val bytes = args?.get("bytes") as? ByteArray
            val name = args?.get("name") as? String
            if (bytes == null || name == null || !NAME.matches(name) ||
                bytes.size < 8 || bytes.size > MAX_BYTES ||
                !bytes.copyOfRange(0, 4).contentEquals(PNG)
            ) {
                result.error("invalid", "Imagen no válida.", null)
                return@setMethodCallHandler
            }
            if (pending != null) {
                result.error("busy", null, null)
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ||
                activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            ) {
                save(bytes, name, result)
            } else {
                pending = Triple(bytes, name, result)
                activity.requestPermissions(
                    arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                    PERMISSION_REQUEST,
                )
            }
        }
    }

    /** Devuelve `true` si la respuesta de permisos pertenecía a este canal. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        val request = pending ?: return true
        pending = null
        if (grantResults.any { it == PackageManager.PERMISSION_GRANTED }) {
            save(request.first, request.second, request.third)
        } else {
            request.third.error("denied", "Permiso de almacenamiento denegado.", null)
        }
        return true
    }

    private fun save(bytes: ByteArray, name: String, result: MethodChannel.Result) {
        Thread {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveWithMediaStore(bytes, name)
                } else {
                    saveLegacy(bytes, name)
                }
                main.post { result.success(true) }
            } catch (_: Exception) {
                main.post { result.error("failed", "No se pudo guardar la imagen.", null) }
            }
        }.start()
    }

    private fun saveWithMediaStore(bytes: ByteArray, name: String) {
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/$ALBUM")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("insert")
        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("stream")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(bytes: ByteArray, name: String) {
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            ALBUM,
        )
        if (!dir.exists() && !dir.mkdirs()) throw IllegalStateException("dir")
        val file = File(dir, name)
        file.writeBytes(bytes)
        MediaScannerConnection.scanFile(
            activity,
            arrayOf(file.absolutePath),
            arrayOf("image/png"),
            null,
        )
    }

    fun dispose() {
        pending?.third?.error("cancelled", null, null)
        pending = null
        channel.setMethodCallHandler(null)
    }
}
