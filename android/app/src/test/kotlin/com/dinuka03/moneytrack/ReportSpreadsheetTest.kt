package com.dinuka03.moneytrack

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.ZipInputStream
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReportSpreadsheetTest {
    @Test fun xlsxUsesTypedMoneyAndEscapesLabels() {
        val output = ByteArrayOutputStream()
        writeSpreadsheet(output, listOf(ExportRow("=A1 & <Bills>", -125), ExportRow("Income", 1000)))
        val parts = mutableMapOf<String, String>()
        ZipInputStream(ByteArrayInputStream(output.toByteArray())).use { zip ->
            while (true) {
                val part = zip.nextEntry ?: break
                parts[part.name] = zip.readBytes().toString(Charsets.UTF_8)
            }
        }
        assertEquals(5, parts.size)
        val sheet = parts.getValue("xl/worksheets/sheet1.xml")
        assertTrue(sheet.contains("=A1 &amp; &lt;Bills&gt;"))
        assertFalse(sheet.contains("<f>"))
        assertTrue(sheet.contains("<v>-1.25</v>"))
        assertTrue(sheet.contains("<v>10.00</v>"))
    }
}
