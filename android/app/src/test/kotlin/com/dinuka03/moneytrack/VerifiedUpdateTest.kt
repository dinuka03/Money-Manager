package com.dinuka03.moneytrack

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class VerifiedUpdateTest {
    @Test fun packageVersionAbiAndCertificateMustAllMatch() {
        val app = "com.dinuka03.moneytrack"
        val abi = "arm64-v8a"
        val key = setOf("owner-cert")
        fun matches(name: String = app, code: Long = 2008, installed: Long = 2007,
            signers: Set<String> = key, abis: Set<String> = setOf(abi)) =
            updateMatches(app, 2008, abi, installed, key, name, code, signers, abis)
        assertTrue(matches())
        assertFalse(matches(name = "com.example.other"))
        assertFalse(matches(code = 2009))
        assertFalse(matches(installed = 2008))
        assertFalse(matches(installed = 1007))
        assertFalse(matches(signers = setOf("other-cert")))
        assertFalse(matches(signers = emptySet()))
        assertFalse(matches(abis = setOf(abi, "armeabi-v7a")))
        assertFalse(matches(abis = setOf("armeabi-v7a")))
    }
}
