package com.dinuka03.moneytrack

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException

internal sealed interface NotificationSaveResult {
    data class Saved(val entryId: Long, val amountMinor: Long, val walletName: String) : NotificationSaveResult
    data object SavedFree : NotificationSaveResult
    data object Duplicate : NotificationSaveResult
    data object MissingWallet : NotificationSaveResult
    data object Failed : NotificationSaveResult
}

internal object NotificationLedger {
    private val builtInExpenses = listOf(
        "Food and Drinks / Breakfast",
        "Food and Drinks / Lunch",
        "Food and Drinks / Dinner",
        "Food and Drinks / Snacks",
        "Food and Drinks / Tea and Drinks",
        "Food and Drinks",
        "Transport",
        "Transport / Bus",
        "Transport / Train",
        "Transport / Taxi",
        "Transport / Fuel",
        "Education",
        "Mobile and Internet",
        "Accommodation",
        "Shopping",
        "Health",
        "Entertainment",
        "Bills",
        "Family and Friends",
        "Loans and Debts",
        "Other Expenses",
    )

    private val builtInIncome = listOf(
        "Salary",
        "Family Allowance",
        "Scholarship",
        "Freelancing",
        "Business",
        "Gifts",
        "Other Income",
    )

    private fun openWritable(context: Context): SQLiteDatabase? {
        val file = context.getDatabasePath("moneytrack.db")
        if (!file.isFile) return null
        return try {
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE).apply {
                execSQL("PRAGMA foreign_keys = ON")
                execSQL(
                    """CREATE TABLE IF NOT EXISTS notification_entries (
                    occurrence_key TEXT PRIMARY KEY,
                    entry_id INTEGER REFERENCES entries(id) ON DELETE CASCADE,
                    kind TEXT NOT NULL,
                    created_at INTEGER NOT NULL)""".trimIndent(),
                )
            }
        } catch (_: SQLiteException) {
            null
        }
    }

    private fun openReadable(context: Context): SQLiteDatabase? {
        val file = context.getDatabasePath("moneytrack.db")
        if (!file.isFile) return null
        return try {
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY)
        } catch (_: SQLiteException) {
            null
        }
    }

    fun wallets(context: Context): List<Pair<Long, String>> {
        val db = openReadable(context) ?: return emptyList()
        return db.use {
            try {
                it.rawQuery("SELECT id, name FROM wallets ORDER BY name", null).use { cursor ->
                    buildList {
                        while (cursor.moveToNext()) {
                            add(cursor.getLong(0) to cursor.getString(1))
                        }
                    }
                }
            } catch (_: SQLiteException) {
                emptyList()
            }
        }
    }

    fun categories(context: Context, kind: String): List<String> {
        val defaults = if (kind == "income") builtInIncome else builtInExpenses
        val db = openReadable(context) ?: return defaults
        return db.use {
            try {
                val custom = it.rawQuery(
                    """SELECT c.name FROM custom_categories c
                    LEFT JOIN archived_categories a ON a.kind = c.kind AND a.name = c.name
                    WHERE c.kind = ? AND a.name IS NULL ORDER BY c.name""".trimIndent(),
                    arrayOf(kind),
                ).use { cursor ->
                    buildList {
                        while (cursor.moveToNext()) add(cursor.getString(0))
                    }
                }
                (defaults + custom).distinct()
            } catch (_: SQLiteException) {
                defaults
            }
        }
    }

    fun resolveWallet(context: Context, preferredId: Long): Pair<Long, String>? {
        val all = wallets(context)
        if (all.isEmpty()) return null
        return all.firstOrNull { it.first == preferredId } ?: all.first()
    }

    fun saveMealFromNotification(
        context: Context,
        mealId: Int,
        occurrence: Long,
        amountMinor: Long,
        preferredWalletId: Long,
        noteLabel: String,
    ): NotificationSaveResult {
        val category = mealCategoryForId(mealId) ?: return NotificationSaveResult.Failed
        if (amountMinor < 0L || amountMinor > MAX_MINOR) return NotificationSaveResult.Failed
        val db = openWritable(context) ?: return NotificationSaveResult.MissingWallet
        val key = notificationOccurrenceKey("meal", mealId, occurrence)
        return db.use {
            it.beginTransaction()
            try {
                val exists = it.rawQuery(
                    "SELECT 1 FROM notification_entries WHERE occurrence_key = ? LIMIT 1",
                    arrayOf(key),
                ).use { c -> c.moveToFirst() }
                if (exists) {
                    it.setTransactionSuccessful()
                    return@use NotificationSaveResult.Duplicate
                }
                val now = System.currentTimeMillis()
                if (amountMinor == 0L) {
                    val values = ContentValues().apply {
                        put("occurrence_key", key)
                        putNull("entry_id")
                        put("kind", "meal_free")
                        put("created_at", now)
                    }
                    it.insertOrThrow("notification_entries", null, values)
                    it.setTransactionSuccessful()
                    return@use NotificationSaveResult.SavedFree
                }
                val wallet = findWalletInTx(it, preferredWalletId) ?: return@use NotificationSaveResult.MissingWallet
                val entryValues = ContentValues().apply {
                    put("wallet", wallet.first)
                    putNull("target")
                    put("kind", "expense")
                    put("amount", amountMinor)
                    put("category", category)
                    put("note", noteLabel)
                    put("occurred", now)
                }
                val entryId = it.insertOrThrow("entries", null, entryValues)
                val linkValues = ContentValues().apply {
                    put("occurrence_key", key)
                    put("entry_id", entryId)
                    put("kind", "meal")
                    put("created_at", now)
                }
                it.insertOrThrow("notification_entries", null, linkValues)
                it.setTransactionSuccessful()
                NotificationSaveResult.Saved(entryId, amountMinor, wallet.second)
            } catch (_: Exception) {
                NotificationSaveResult.Failed
            } finally {
                it.endTransaction()
            }
        }
    }

    fun saveQuickTransaction(
        context: Context,
        kind: String,
        walletId: Long,
        targetWalletId: Long?,
        amountMinor: Long,
        category: String,
        note: String,
        occurrenceKey: String? = null,
    ): NotificationSaveResult {
        if (kind !in listOf("income", "expense", "transfer") || amountMinor !in 1L..MAX_MINOR) {
            return NotificationSaveResult.Failed
        }
        if (kind == "transfer" && (targetWalletId == null || targetWalletId == walletId)) {
            return NotificationSaveResult.Failed
        }
        if (kind != "transfer" && (targetWalletId != null || category.trim().isEmpty())) {
            return NotificationSaveResult.Failed
        }
        val db = openWritable(context) ?: return NotificationSaveResult.MissingWallet
        return db.use {
            it.beginTransaction()
            try {
                if (occurrenceKey != null) {
                    val exists = it.rawQuery(
                        "SELECT 1 FROM notification_entries WHERE occurrence_key = ? LIMIT 1",
                        arrayOf(occurrenceKey),
                    ).use { c -> c.moveToFirst() }
                    if (exists) {
                        it.setTransactionSuccessful()
                        return@use NotificationSaveResult.Duplicate
                    }
                }
                val source = findWalletInTx(it, walletId) ?: return@use NotificationSaveResult.MissingWallet
                if (targetWalletId != null && findWalletInTx(it, targetWalletId) == null) {
                    return@use NotificationSaveResult.MissingWallet
                }
                val now = System.currentTimeMillis()
                val entryValues = ContentValues().apply {
                    put("wallet", source.first)
                    if (targetWalletId != null) put("target", targetWalletId) else putNull("target")
                    put("kind", kind)
                    put("amount", amountMinor)
                    put("category", if (kind == "transfer") "" else category.trim())
                    put("note", note.trim())
                    put("occurred", now)
                }
                val entryId = it.insertOrThrow("entries", null, entryValues)
                if (occurrenceKey != null) {
                    val linkValues = ContentValues().apply {
                        put("occurrence_key", occurrenceKey)
                        put("entry_id", entryId)
                        put("kind", kind)
                        put("created_at", now)
                    }
                    it.insertOrThrow("notification_entries", null, linkValues)
                }
                it.setTransactionSuccessful()
                NotificationSaveResult.Saved(entryId, amountMinor, source.second)
            } catch (_: Exception) {
                NotificationSaveResult.Failed
            } finally {
                it.endTransaction()
            }
        }
    }

    fun undoNotificationEntry(context: Context, occurrenceKey: String): Boolean {
        val db = openWritable(context) ?: return false
        return db.use {
            it.beginTransaction()
            try {
                var found = false
                val entryId: Long? = it.rawQuery(
                    "SELECT entry_id FROM notification_entries WHERE occurrence_key = ?",
                    arrayOf(occurrenceKey),
                ).use { cursor ->
                    if (cursor.moveToFirst()) {
                        found = true
                        if (cursor.isNull(0)) null else cursor.getLong(0)
                    } else {
                        null
                    }
                }
                if (!found) return@use false
                if (entryId != null) {
                    val hasLinks = it.rawQuery(
                        """SELECT 1 FROM refunds WHERE original = ?
                        UNION ALL SELECT 1 FROM shared_expense_shares WHERE original = ?
                        UNION ALL SELECT 1 FROM bill_payments WHERE entry = ?
                        LIMIT 1""".trimIndent(),
                        arrayOf(entryId.toString(), entryId.toString(), entryId.toString()),
                    ).use { c -> c.moveToFirst() }
                    if (hasLinks) return@use false
                    it.delete("entries", "id = ?", arrayOf(entryId.toString()))
                }
                it.delete("notification_entries", "occurrence_key = ?", arrayOf(occurrenceKey))
                it.setTransactionSuccessful()
                true
            } catch (_: Exception) {
                false
            } finally {
                it.endTransaction()
            }
        }
    }

    private fun findWalletInTx(db: SQLiteDatabase, preferredId: Long): Pair<Long, String>? {
        if (preferredId > 0L) {
            db.rawQuery("SELECT id, name FROM wallets WHERE id = ?", arrayOf(preferredId.toString())).use { c ->
                if (c.moveToFirst()) return c.getLong(0) to c.getString(1)
            }
        }
        return db.rawQuery("SELECT id, name FROM wallets ORDER BY name LIMIT 1", null).use { c ->
            if (c.moveToFirst()) c.getLong(0) to c.getString(1) else null
        }
    }
}
