package com.dinuka03.moneytrack

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream

internal class SecurityFiles(private val activity: Activity, messenger: BinaryMessenger,
    private val authorized: () -> Boolean) {
    private val channel = MethodChannel(messenger, "moneytrack/protected-files")
    private data class Request(val mode: String, val password: CharArray, val payload: String?, val result: MethodChannel.Result)
    private var pending: Request? = null
    private var working = false

    init {
        channel.setMethodCallHandler { call, result ->
            if (!authorized() && call.method != "validateReminders") {
                result.error("locked", "Unlock MoneyTrack first", null)
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "reminders" -> result.success(Reminders(activity).backupSettings())
                    "validateReminders", "restoreReminders" -> {
                        Reminders(activity).restoreSettings(call.arguments as String, apply = call.method == "restoreReminders")
                        result.success(null)
                    }
                    "backup", "restore", "receipt" -> {
                        if (pending != null || working) {
                            result.error("busy", "A file operation is in progress", null)
                            return@setMethodCallHandler
                        }
                        val password = call.argument<String>("password")?.toCharArray() ?: CharArray(0)
                        if (call.method != "receipt" && password.size !in 12..256) {
                            password.fill('\u0000')
                            result.error("password", "Use a backup passphrase of at least 12 characters", null)
                            return@setMethodCallHandler
                        }
                        val saving = call.method == "backup"
                        pending = Request(call.method, password, call.argument("payload"), result)
                        val picker = Intent(if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(if (call.method == "receipt") "image/*" else "application/octet-stream")
                        if (saving) picker.putExtra(Intent.EXTRA_TITLE, "MoneyTrack-encrypted.mtb")
                        @Suppress("DEPRECATION")
                        activity.startActivityForResult(picker, REQUEST)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                pending?.password?.fill('\u0000')
                pending = null
                result.error("file", "The requested operation could not be completed", null)
            }
        }
    }

    fun finish(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST) return
        val request = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            request.password.fill('\u0000')
            request.result.success(null)
            return
        }
        working = true
        Thread {
            try {
                val reply: Any = when (request.mode) {
                    "backup" -> {
                        val payload = requireNotNull(request.payload).toByteArray(Charsets.UTF_8)
                        val encrypted = try { encryptBackup(payload, request.password, Build.VERSION.SDK_INT >= 26) }
                            finally { payload.fill(0) }
                        requireNotNull(activity.contentResolver.openOutputStream(uri, "w")).use { it.write(encrypted) }
                        true
                    }
                    "restore" -> {
                        val file = requireNotNull(activity.contentResolver.openInputStream(uri)).use { boundedRead(it, MAX_BACKUP_BYTES + 49) }
                        val clear = decryptBackup(file, request.password)
                        try { clear.toString(Charsets.UTF_8) } finally { clear.fill(0) }
                    }
                    else -> {
                        val photo = requireNotNull(activity.contentResolver.openInputStream(uri)).use { boundedRead(it, 20 * 1024 * 1024) }
                        receiptJpeg(photo)
                    }
                }
                activity.runOnUiThread { working = false; request.result.success(reply) }
            } catch (_: Exception) {
                activity.runOnUiThread { working = false; request.result.error("file", "Could not read or write this file. Check the file and passphrase.", null) }
            } finally {
                request.password.fill('\u0000')
            }
        }.start()
    }

    fun close() {
        pending?.password?.fill('\u0000')
        pending = null
        channel.setMethodCallHandler(null)
    }

    private companion object { const val REQUEST = 7101 }
}

private fun boundedRead(input: InputStream, limit: Int): ByteArray {
    val output = ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    while (true) {
        val count = input.read(buffer)
        if (count < 0) return output.toByteArray()
        require(output.size() + count <= limit)
        output.write(buffer, 0, count)
    }
}

private fun receiptJpeg(bytes: ByteArray): ByteArray {
    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    require(options.outWidth in 1..30_000 && options.outHeight in 1..30_000)
    var sample = 1
    while (maxOf(options.outWidth, options.outHeight) / sample > 1800) sample *= 2
    options.inJustDecodeBounds = false
    options.inSampleSize = sample
    val decoded = requireNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options))
    var oriented = decoded
    try {
        val rotation = try {
            when (ExifInterface(bytes.inputStream()).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } catch (_: Exception) { 0f }
        val factor = minOf(1f, 1440f / maxOf(decoded.width, decoded.height))
        val matrix = Matrix().apply { postScale(factor, factor); postRotate(rotation) }
        oriented = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        for (quality in listOf(82, 72, 60, 48, 36)) {
            val output = ByteArrayOutputStream()
            check(oriented.compress(Bitmap.CompressFormat.JPEG, quality, output))
            if (output.size() <= 650_000) return output.toByteArray()
        }
        error("Receipt too large")
    } finally {
        if (oriented !== decoded) oriented.recycle()
        decoded.recycle()
    }
}
