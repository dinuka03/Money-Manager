package com.dinuka03.moneytrack

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.zip.ZipFile

internal const val MAX_UPDATE_BYTES = 20L * 1024 * 1024
private const val APK_MIME = "application/vnd.android.package-archive"

class UpdateFileProvider : FileProvider()

internal fun updateMatches(
    expectedPackage: String,
    expectedCode: Long,
    expectedAbi: String,
    installedCode: Long,
    installedSigners: Set<String>,
    archivePackage: String,
    archiveCode: Long,
    archiveSigners: Set<String>,
    archiveAbis: Set<String>,
): Boolean = archivePackage == expectedPackage && archiveCode == expectedCode &&
    archiveCode > installedCode && (installedCode < 1000 || archiveCode / 1000 == installedCode / 1000) &&
    installedSigners.isNotEmpty() &&
    installedSigners == archiveSigners && archiveAbis == setOf(expectedAbi)

internal class VerifiedUpdate(private val activity: Activity, private val unlocked: () -> Boolean) {
    private data class Request(val code: Long, val abi: String, val digest: String, val result: MethodChannel.Result)

    private var pending: Request? = null
    private var verifying = false
    private var ready: File? = null

    fun allowed() = Build.VERSION.SDK_INT < 26 || activity.packageManager.canRequestPackageInstalls()

    fun settings() {
        if (Build.VERSION.SDK_INT >= 26) activity.startActivity(Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}"),
        ))
    }

    fun pick(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null || verifying || !unlocked() || !allowed()) {
            result.error("update", "Unlock MoneyTrack and allow installation before verifying an update.", null)
            return
        }
        val code = call.argument<Int>("code") ?: 0
        val digest = call.argument<String>("digest").orEmpty()
        val abi = when (code / 1000) {
            1 -> "armeabi-v7a"
            2 -> "arm64-v8a"
            else -> ""
        }
        if (abi !in Build.SUPPORTED_ABIS || code % 1000 == 0 || !digest.matches(Regex("[a-f0-9]{64}"))) {
            result.error("update", "The release metadata is invalid.", null)
            return
        }
        try {
            ready?.delete()
            ready = null
            pending = Request(code.toLong(), abi, digest, result)
            @Suppress("DEPRECATION")
            activity.startActivityForResult(
                Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(APK_MIME),
                REQUEST,
            )
        } catch (_: Exception) {
            pending = null
            result.error("update", "Could not open the Android file picker.", null)
        }
    }

    fun finish(request: Int, status: Int, intent: Intent?) {
        if (request != REQUEST) return
        val operation = pending ?: return
        pending = null
        val selected = intent?.data
        if (status != Activity.RESULT_OK || selected == null) {
            operation.result.success(false)
            return
        }
        verifying = true
        Thread {
            var file: File? = null
            try {
                val directory = File(activity.cacheDir, "verified-updates")
                check(directory.isDirectory || directory.mkdirs())
                directory.listFiles()?.filter { it.lastModified() < System.currentTimeMillis() - 86_400_000 }
                    ?.forEach { it.delete() }
                val staged = File.createTempFile("MoneyTrack-", ".apk", directory)
                file = staged
                val hash = MessageDigest.getInstance("SHA-256")
                requireNotNull(activity.contentResolver.openInputStream(selected)).use { input ->
                    staged.outputStream().use { output ->
                        val buffer = ByteArray(32 * 1024)
                        var written = 0L
                        while (true) {
                            val length = input.read(buffer)
                            if (length < 0) break
                            written += length
                            require(written <= MAX_UPDATE_BYTES)
                            hash.update(buffer, 0, length)
                            output.write(buffer, 0, length)
                        }
                    }
                }
                require(hash.digest().hex() == operation.digest)
                val manager = activity.packageManager
                @Suppress("DEPRECATION")
                val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
                    else PackageManager.GET_SIGNATURES
                @Suppress("DEPRECATION")
                val installed = manager.getPackageInfo(activity.packageName, flags)
                @Suppress("DEPRECATION")
                val archive = requireNotNull(manager.getPackageArchiveInfo(staged.path, flags))
                val abis = ZipFile(staged).use { zip ->
                    zip.entries().asSequence().filter { it.name.startsWith("lib/") && it.name.endsWith(".so") }
                        .map { it.name.split('/')[1] }.toSet()
                }
                require(updateMatches(activity.packageName, operation.code, operation.abi,
                    installed.code(), installed.signers(), archive.packageName, archive.code(), archive.signers(), abis))
                activity.runOnUiThread {
                    verifying = false
                    if (activity.isFinishing || activity.isDestroyed) {
                        staged.delete()
                        operation.result.success(false)
                    } else {
                        ready = staged
                        operation.result.success(true)
                    }
                }
            } catch (_: Exception) {
                file?.delete()
                activity.runOnUiThread {
                    verifying = false
                    operation.result.error("update", "The APK failed verification or exceeds the size limit.", null)
                }
            }
        }.start()
    }

    fun launch(result: MethodChannel.Result) {
        try {
            val staged = requireNotNull(ready)
            check(allowed() && unlocked() && staged.isFile)
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", staged)
            activity.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, APK_MIME)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            ready = null
            result.success(null)
        } catch (_: Exception) {
            result.error("update", "Could not open the Android installer. Check installation permission.", null)
        }
    }

    private companion object { const val REQUEST = 8101 }
}

@Suppress("DEPRECATION")
private fun PackageInfo.code(): Long =
    if (Build.VERSION.SDK_INT >= 28) longVersionCode else versionCode.toLong()

@Suppress("DEPRECATION")
private fun PackageInfo.signers(): Set<String> {
    val signatures = if (Build.VERSION.SDK_INT >= 28) signingInfo?.apkContentsSigners else this.signatures
    return signatures.orEmpty().map { MessageDigest.getInstance("SHA-256").digest(it.toByteArray()).hex() }.toSet()
}

private fun ByteArray.hex() = joinToString("") { "%02x".format(it.toInt() and 255) }
