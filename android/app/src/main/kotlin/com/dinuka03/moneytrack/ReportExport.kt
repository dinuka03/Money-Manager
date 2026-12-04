package com.dinuka03.moneytrack

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.pdf.PdfDocument
import android.text.TextPaint
import android.text.TextUtils
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream

internal class ReportExport(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "moneytrack/report-export")
    private var pending: Request? = null

    private data class Request(val pdf: Boolean, val rows: List<ExportRow>, val result: MethodChannel.Result)

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "export") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (pending != null) {
                result.error("pending", "A report export is already open", null)
                return@setMethodCallHandler
            }
            val rows = call.argument<List<Map<String, Any?>>>("rows")
            val format = call.argument<String>("format")
            if (rows == null || rows.isEmpty() || rows.size > 8000 || format !in listOf("pdf", "xlsx")) {
                result.error("report", "Invalid or oversized report", null)
                return@setMethodCallHandler
            }
            val pdf = format == "pdf"
            val data = rows.map { ExportRow(it["label"] as? String ?: "", (it["amount"] as? Number)?.toLong()) }
            pending = Request(pdf, data, result)
            try {
                @Suppress("DEPRECATION")
                activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(if (pdf) "application/pdf" else "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
                    .putExtra(Intent.EXTRA_TITLE, "MoneyTrack-report.$format"), REQUEST)
            } catch (_: Exception) {
                pending = null
                result.error("picker", "The document picker is unavailable", null)
            }
        }
    }

    fun finish(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST) return
        val request = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            request.result.success(false)
            return
        }
        Thread {
            try {
                val output = activity.contentResolver.openOutputStream(uri, "w") ?: error("No output stream")
                output.use { if (request.pdf) writePdf(it, request.rows) else writeSpreadsheet(it, request.rows) }
                activity.runOnUiThread { request.result.success(true) }
            } catch (_: Exception) {
                activity.runOnUiThread { request.result.error("write", "Could not write the report", null) }
            }
        }.start()
    }

    fun close() {
        channel.setMethodCallHandler(null)
        pending?.result?.success(false)
        pending = null
    }

    private fun writePdf(output: OutputStream, rows: List<ExportRow>) {
        val pdf = PdfDocument()
        try {
            val paint = TextPaint().apply { color = Color.BLACK; textSize = 12f; isAntiAlias = true }
            rows.chunked(43).forEachIndexed { index, pageRows ->
                val page = pdf.startPage(PdfDocument.PageInfo.Builder(595, 842, index + 1).create())
                try {
                    page.canvas.drawText("MoneyTrack • Spending report (LKR) • ${index + 1}", 36f, 38f, paint)
                    pageRows.forEachIndexed { number, row ->
                        val y = 63f + number * 17f
                        val label = TextUtils.ellipsize(row.label, paint, if (row.amount == null) 520f else 404f, TextUtils.TruncateAt.END)
                        page.canvas.drawText(label.toString(), 36f, y, paint)
                        row.amount?.let { amount ->
                            val value = decimalRupees(amount)
                            page.canvas.drawText(value, 559f - paint.measureText(value), y, paint)
                        }
                    }
                } finally {
                    pdf.finishPage(page)
                }
            }
            pdf.writeTo(output)
        } finally {
            pdf.close()
        }
    }

    private companion object { const val REQUEST = 6104 }
}
