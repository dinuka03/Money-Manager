package com.dinuka03.moneytrack

import android.app.Activity
import android.content.Context
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.SystemClock
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey

internal fun protectionEnabled(context: Context): Boolean =
    context.getSharedPreferences("moneytrack_protection", Context.MODE_PRIVATE).contains("verifier")

internal class AppProtection(private val activity: Activity, messenger: BinaryMessenger) {
    private val preferences = activity.getSharedPreferences("moneytrack_protection", Context.MODE_PRIVATE)
    private val channel = MethodChannel(messenger, "moneytrack/protection")
    private val worker = Executors.newSingleThreadExecutor()
    private var busy = false
    private var prompt: CancellationSignal? = null
    private var stoppedAt: Long? = null
    @Volatile private var unlocked = false
    private val enabled get() = preferences.contains("verifier")
    private val delay get() = preferences.getInt("minutes", 0)
    private val bio get() = preferences.getBoolean("bio", false)
    private val pinAlias = "moneytrack-pin-v1"
    private val bioAlias = "moneytrack-bio-v1"

    init {
        applyWindowFlag()
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> result.success(state())
                "lock" -> { unlocked = false; result.success(state()) }
                "unlock" -> operation(result) { unlocked = checkPin(call.argument<String>("pin")); state() }
                "configure" -> operation(result) {
                    // Authenticate before changing or removing an existing lock.
                    if (enabled && !checkPin(call.argument<String>("current"))) error("No authorization")
                    val next = call.argument<String>("next")
                    if (call.argument<Boolean>("disable") == true) {
                        check(preferences.edit().clear().commit())
                        keyStore().deleteEntry(bioAlias)
                    } else {
                        val minutes = call.argument<Int>("minutes") ?: 0
                        val biometric = call.argument<Boolean>("bio") == true
                        require(minutes in setOf(0, 1, 5, 15))
                        if (biometric) {
                            require(canBiometric())
                            biometricKey(allowCreate = true, replace = true)
                        } else {
                            keyStore().deleteEntry(bioAlias)
                        }
                        val edit = preferences.edit().putInt("minutes", minutes).putBoolean("bio", biometric)
                        if (next != null) {
                            require(next.matches(Regex("[0-9]{6,12}")))
                            val salt = secretSalt(16)
                            val sha = Build.VERSION.SDK_INT >= 26
                            val bytes = verifier(next, salt, sha, allowCreate = !enabled)
                            edit.putString("salt", Base64.encodeToString(salt, Base64.NO_WRAP))
                                .putString("verifier", Base64.encodeToString(bytes, Base64.NO_WRAP)).putBoolean("sha256", sha)
                            bytes.fill(0)
                        } else {
                            require(enabled)
                        }
                        check(edit.commit())
                    }
                    unlocked = true
                    state()
                }
                "biometric" -> authenticate(result)
                else -> result.notImplemented()
            }
        }
    }

    private fun applyWindowFlag() {
        if (enabled) activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        if (enabled) Reminders(activity).hideProtectedAmounts()
    }

    private fun state(): Map<String, Any> = mapOf("enabled" to enabled, "locked" to (enabled && !unlocked),
        "minutes" to delay, "bio" to bio, "available" to canBiometric(),
        "waitSeconds" to ((preferences.getLong("retryAt", 0L) - System.currentTimeMillis()).coerceAtLeast(0L) + 999L) / 1000L)

    private fun operation(result: MethodChannel.Result, block: () -> Map<String, Any>) {
        if (busy || prompt != null) { result.error("busy", "Authentication is in progress", null); return }
        busy = true
        worker.execute {
            try {
                val reply = block()
                activity.runOnUiThread { busy = false; applyWindowFlag(); result.success(reply) }
            } catch (_: Exception) {
                activity.runOnUiThread { busy = false; applyWindowFlag(); result.error("security", "The security operation could not be completed", null) }
            }
        }
    }

    private fun checkPin(pin: String?): Boolean {
        if (!enabled || pin == null || !pin.matches(Regex("[0-9]{6,12}"))) return false
        val now = System.currentTimeMillis()
        if (now < preferences.getLong("retryAt", 0)) return false
        val salt = Base64.decode(preferences.getString("salt", null), Base64.NO_WRAP)
        val expected = Base64.decode(preferences.getString("verifier", null), Base64.NO_WRAP)
        val actual = verifier(pin, salt, preferences.getBoolean("sha256", true), allowCreate = false)
        val valid = try { pinMatches(actual, expected) } finally { actual.fill(0); expected.fill(0) }
        val failures = if (valid) 0 else (preferences.getInt("failures", 0) + 1).coerceAtMost(32)
        check(preferences.edit().putInt("failures", failures)
            .putLong("retryAt", if (valid) 0 else now + pinDelayMillis(failures)).commit())
        return valid
    }

    private fun keyStore() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun verifier(pin: String, salt: ByteArray, sha: Boolean, allowCreate: Boolean): ByteArray {
        val store = keyStore()
        val key = store.getKey(pinAlias, null) as? SecretKey ?: run {
            check(allowCreate)
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_HMAC_SHA256, "AndroidKeyStore").apply {
                init(KeyGenParameterSpec.Builder(pinAlias, KeyProperties.PURPOSE_SIGN).build())
            }.generateKey()
        }
        val chars = pin.toCharArray()
        val derived = try { deriveSecret(chars, salt, sha) } finally { chars.fill('\u0000') }
        return try { Mac.getInstance("HmacSHA256").apply { init(key) }.doFinal(derived) }
        finally { derived.fill(0) }
    }

    private fun canBiometric(): Boolean = Build.VERSION.SDK_INT >= 30 &&
        activity.getSystemService(BiometricManager::class.java)?.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS

    private fun biometricKey(allowCreate: Boolean, replace: Boolean = false): SecretKey {
        check(Build.VERSION.SDK_INT >= 30)
        val store = keyStore()
        if (replace) store.deleteEntry(bioAlias)
        return store.getKey(bioAlias, null) as? SecretKey ?: run {
            check(allowCreate)
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
                init(KeyGenParameterSpec.Builder(bioAlias, KeyProperties.PURPOSE_ENCRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setUserAuthenticationRequired(true)
                    .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                    .setInvalidatedByBiometricEnrollment(true).build())
            }.generateKey()
        }
    }

    private fun authenticate(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 30 || !enabled || !bio || !canBiometric() || busy || prompt != null) {
            result.error("biometric", "Use your MoneyTrack PIN", null)
            return
        }
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, biometricKey(false)) }
            val cancel = CancellationSignal()
            prompt = cancel
            val builder = BiometricPrompt.Builder(activity).setTitle("Unlock MoneyTrack")
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .setNegativeButton("Use PIN", activity.mainExecutor) { _, _ ->
                    if (prompt === cancel) {
                        prompt = null
                        result.success(state())
                    }
                }
            builder.build().authenticate(BiometricPrompt.CryptoObject(cipher), cancel, activity.mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(response: BiometricPrompt.AuthenticationResult) {
                        if (prompt !== cancel) return
                        prompt = null
                        unlocked = try { response.cryptoObject?.cipher?.doFinal(byteArrayOf(1)) != null } catch (_: Exception) { false }
                        result.success(state())
                    }
                    override fun onAuthenticationError(code: Int, message: CharSequence) {
                        if (prompt !== cancel) return
                        prompt = null
                        result.success(state())
                    }
                })
        } catch (_: Exception) {
            prompt = null
            result.error("biometric", "Use your PIN and re-enable biometrics in Security", null)
        }
    }

    fun stop() { stoppedAt = SystemClock.elapsedRealtime() }
    fun authorized(): Boolean = !enabled || unlocked
    fun start() {
        val stopped = stoppedAt ?: return
        stoppedAt = null
        if (SystemClock.elapsedRealtime() - stopped >= delay * 60_000L) unlocked = false
    }

    fun close() {
        prompt?.cancel()
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
}
