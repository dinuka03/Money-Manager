package com.dinuka03.moneytrack

import javax.crypto.AEADBadTagException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class ProtectionCryptoTest {
    @Test fun envelopeAuthenticatesPayloadHeaderAndPassphrase() {
        val bytes = "fixture ledger".toByteArray()
        val password = "fixture backup phrase".toCharArray()
        val envelope = encryptBackup(bytes, password, sha256 = true)
        assertArrayEquals(bytes, decryptBackup(envelope, password))
        assertFalse(envelope.contentEquals(encryptBackup(bytes, password, sha256 = true)))
        assertThrows(AEADBadTagException::class.java) {
            decryptBackup(envelope, "another fixture phrase".toCharArray())
        }
        val modified = envelope.copyOf().also { it[6] = (it[6].toInt() xor 1).toByte() }
        assertThrows(AEADBadTagException::class.java) { decryptBackup(modified, password) }
        assertThrows(IllegalArgumentException::class.java) { decryptBackup(envelope.copyOf(10), password) }
    }

    @Test fun pinVerificationUsesBoundedBackoff() {
        assertTrue(pinMatches(byteArrayOf(1), byteArrayOf(1)))
        assertFalse(pinMatches(byteArrayOf(1), byteArrayOf(2)))
        assertEquals(0L, pinDelayMillis(4))
        assertEquals(30_000L, pinDelayMillis(5))
        assertEquals(60_000L, pinDelayMillis(6))
        assertEquals(900_000L, pinDelayMillis(Int.MAX_VALUE))
    }

    @Test fun backupSizeLimitRejectsOversizedInputBeforeDerivingAKey() {
        val oversized = ByteArray(MAX_BACKUP_BYTES + 50)
        val password = "fixture backup phrase".toCharArray()
        assertThrows(IllegalArgumentException::class.java) { encryptBackup(oversized, password, sha256 = true) }
        assertThrows(IllegalArgumentException::class.java) { decryptBackup(oversized, password) }
    }
}
