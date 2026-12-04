package com.dinuka03.moneytrack

import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

internal const val MAX_BACKUP_BYTES = 24 * 1024 * 1024
private val random = SecureRandom()
private val backupMagic = byteArrayOf(0x4d, 0x54, 0x42, 0x01)

internal fun secretSalt(size: Int) = ByteArray(size).also(random::nextBytes)

internal fun deriveSecret(secret: CharArray, salt: ByteArray, sha256: Boolean): ByteArray {
    val rounds = if (sha256) 600_000 else 1_300_000
    val algorithm = if (sha256) "PBKDF2WithHmacSHA256" else "PBKDF2WithHmacSHA1"
    val spec = PBEKeySpec(secret, salt, rounds, 256)
    return try { SecretKeyFactory.getInstance(algorithm).generateSecret(spec).encoded }
    finally { spec.clearPassword() }
}

internal fun encryptBackup(plain: ByteArray, password: CharArray, sha256: Boolean): ByteArray {
    require(plain.size in 1..MAX_BACKUP_BYTES)
    val nonce = secretSalt(12)
    val salt = secretSalt(16)
    val header = backupMagic + byteArrayOf(if (sha256) 1 else 2) + salt + nonce
    return header + backupCipher(Cipher.ENCRYPT_MODE, password, sha256, salt, nonce, header).doFinal(plain)
}

internal fun decryptBackup(encrypted: ByteArray, password: CharArray): ByteArray {
    require(encrypted.size in 50..(MAX_BACKUP_BYTES + 49))
    require(encrypted.copyOfRange(0, 4).contentEquals(backupMagic))
    val sha256 = when (encrypted[4].toInt()) { 1 -> true; 2 -> false; else -> error("Unsupported backup") }
    val header = encrypted.copyOfRange(0, 33)
    return backupCipher(Cipher.DECRYPT_MODE, password, sha256, header.copyOfRange(5, 21),
        header.copyOfRange(21, 33), header).doFinal(encrypted, 33, encrypted.size - 33)
}

private fun backupCipher(mode: Int, password: CharArray, sha256: Boolean, salt: ByteArray,
    nonce: ByteArray, header: ByteArray): Cipher {
    val key = deriveSecret(password, salt, sha256)
    return try {
        Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
            updateAAD(header)
        }
    } finally { key.fill(0) }
}

internal fun pinMatches(actual: ByteArray, stored: ByteArray): Boolean = java.security.MessageDigest.isEqual(actual, stored)

internal fun pinDelayMillis(failures: Int): Long = if (failures < 5) 0L else
    (30_000L shl (failures - 5).coerceAtMost(5)).coerceAtMost(900_000L)
