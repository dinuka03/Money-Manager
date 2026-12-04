package com.dinuka03.moneytrack

import java.io.OutputStream
import java.math.BigDecimal
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

internal data class ExportRow(val label: String, val amount: Long?)

internal fun decimalRupees(minor: Long): String = BigDecimal.valueOf(minor, 2).toPlainString()

private fun xmlText(text: String): String = text.filter { it >= ' ' || it == '\n' || it == '\t' || it == '\r' }
    .replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

internal fun writeSpreadsheet(output: OutputStream, rows: List<ExportRow>) {
    val sheet = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    val relationships = "http://schemas.openxmlformats.org/package/2006/relationships"
    val office = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    ZipOutputStream(output).use { zip ->
        fun file(name: String, body: String) {
            zip.putNextEntry(ZipEntry(name))
            zip.write(body.toByteArray(Charsets.UTF_8))
            zip.closeEntry()
        }
        file("[Content_Types].xml", """<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>""")
        file("_rels/.rels", """<Relationships xmlns="$relationships"><Relationship Id="rId1" Type="$office/officeDocument" Target="xl/workbook.xml"/></Relationships>""")
        file("xl/workbook.xml", """<workbook xmlns="$sheet" xmlns:r="$office"><sheets><sheet name="Spending report" sheetId="1" r:id="rId1"/></sheets></workbook>""")
        file("xl/_rels/workbook.xml.rels", """<Relationships xmlns="$relationships"><Relationship Id="rId1" Type="$office/worksheet" Target="worksheets/sheet1.xml"/></Relationships>""")
        file("xl/worksheets/sheet1.xml", buildString {
            append("""<worksheet xmlns="$sheet"><sheetData>""")
            rows.forEachIndexed { index, row ->
                val n = index + 1
                append("""<row r="$n"><c r="A$n" t="inlineStr"><is><t xml:space="preserve">${xmlText(row.label)}</t></is></c>""")
                row.amount?.let { append("""<c r="B$n"><v>${decimalRupees(it)}</v></c>""") }
                append("</row>")
            }
            append("</sheetData></worksheet>")
        })
    }
}
