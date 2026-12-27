package com.dulcegestion.mobile

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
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
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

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
            if (call.method == "openImage") {
                openImage(call.arguments as? String, result)
                return@setMethodCallHandler
            }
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
                val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveWithMediaStore(bytes, name)
                } else {
                    saveLegacy(bytes, name)
                }
                main.post { result.success(uri?.toString()) }
            } catch (_: Exception) {
                main.post { result.error("failed", "No se pudo guardar la imagen.", null) }
            }
        }.start()
    }

    private fun saveWithMediaStore(bytes: ByteArray, name: String): Uri? {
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
        return uri
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(bytes: ByteArray, name: String): Uri? {
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            ALBUM,
        )
        if (!dir.exists() && !dir.mkdirs()) throw IllegalStateException("dir")
        val file = File(dir, name)
        file.writeBytes(bytes)
        // El escáner devuelve la URI content:// de MediaStore (no file://).
        var scanned: Uri? = null
        val latch = CountDownLatch(1)
        MediaScannerConnection.scanFile(
            activity,
            arrayOf(file.absolutePath),
            arrayOf("image/png"),
        ) { _, uri ->
            scanned = uri
            latch.countDown()
        }
        latch.await(5, TimeUnit.SECONDS)
        return scanned
    }

    /** Abre la imagen guardada con el selector nativo (URI de MediaStore). */
    private fun openImage(raw: String?, result: MethodChannel.Result) {
        val uri = raw?.let(Uri::parse)
        if (uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT ||
            uri.authority != MediaStore.AUTHORITY
        ) {
            result.error("invalid", "URI no válida.", null)
            return
        }
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "image/png")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (view.resolveActivity(activity.packageManager) == null) {
            result.error("no_app", "No hay una aplicación para abrir imágenes.", null)
            return
        }
        try {
            activity.startActivity(Intent.createChooser(view, "Abrir imagen"))
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.error("no_app", "No hay una aplicación para abrir imágenes.", null)
        }
    }

    fun dispose() {
        pending?.third?.error("cancelled", null, null)
        pending = null
        channel.setMethodCallHandler(null)
    }
}
