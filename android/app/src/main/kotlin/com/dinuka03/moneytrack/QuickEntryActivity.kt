package com.dinuka03.moneytrack

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.text.InputType
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.Spinner
import android.widget.TextView
import android.widget.Toast

class QuickEntryActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val route = intent?.getStringExtra("moneytrackRoute") ?: "expense"
        if (!canUseBackgroundNotificationEntry(protectionEnabled(this))) {
            startActivity(
                Intent(this, MainActivity::class.java)
                    .setAction("com.dinuka03.moneytrack.OPEN.$route")
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    .putExtra("moneytrackRoute", route),
            )
            finish()
            return
        }

        val reminders = Reminders(this)
        val si = reminders.isSinhala()
        val wallets = NotificationLedger.wallets(this)
        if (wallets.isEmpty()) {
            Toast.makeText(
                this,
                if (si) "පළමුව පසුම්බියක් එක් කරන්න." else "Add a wallet in MoneyTrack first.",
                Toast.LENGTH_SHORT,
            ).show()
            finish()
            return
        }

        val kind = when (route) {
            "income" -> "income"
            "transfer" -> "transfer"
            else -> "expense"
        }
        if (kind == "transfer" && wallets.size < 2) {
            Toast.makeText(
                this,
                if (si) "හුවමාරු කිරීමට පසුම්බි දෙකක් අවශ්‍යයි." else "Create two wallets to transfer money.",
                Toast.LENGTH_SHORT,
            ).show()
            finish()
            return
        }

        val mealId = route.removePrefix("meal:").toIntOrNull()?.takeIf { route.startsWith("meal:") }
        val prefilledCategory = mealId?.let(::mealCategoryForId)
        val categories = if (kind == "transfer") emptyList() else NotificationLedger.categories(this, kind)

        val dp = resources.displayMetrics.density
        val pad = (16 * dp).toInt()
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
        }

        val titleText = when {
            mealId != null -> reminders.mealTitle(mealId)
            kind == "income" -> if (si) "ඉක්මන් ආදායම" else "Quick Income"
            kind == "transfer" -> if (si) "ඉක්මන් හුවමාරුව" else "Quick Transfer"
            else -> if (si) "ඉක්මන් වියදම" else "Quick Expense"
        }
        root.addView(TextView(this).apply {
            text = titleText
            textSize = 18f
            setPadding(0, 0, 0, (12 * dp).toInt())
        })

        val walletNames = wallets.map { it.second }
        val walletSpinner = Spinner(this).apply {
            adapter = ArrayAdapter(this@QuickEntryActivity, android.R.layout.simple_spinner_dropdown_item, walletNames)
        }
        val preferredWallet = reminders.defaultMealWalletId()
        val defaultIdx = wallets.indexOfFirst { it.first == preferredWallet }.takeIf { it >= 0 } ?: 0
        walletSpinner.setSelection(defaultIdx)
        root.addView(TextView(this).apply {
            text = if (kind == "transfer") (if (si) "ප්‍රභව පසුම්බිය" else "From wallet") else (if (si) "පසුම්බිය" else "Wallet")
        })
        root.addView(walletSpinner)

        var targetSpinner: Spinner? = null
        if (kind == "transfer") {
            targetSpinner = Spinner(this).apply {
                adapter = ArrayAdapter(this@QuickEntryActivity, android.R.layout.simple_spinner_dropdown_item, walletNames)
                setSelection(if (defaultIdx == 0) 1 else 0)
            }
            root.addView(TextView(this).apply {
                text = if (si) "ගමනාන්ත පසුම්බිය" else "To wallet"
            })
            root.addView(targetSpinner)
        }

        var categorySpinner: Spinner? = null
        if (kind != "transfer") {
            categorySpinner = Spinner(this).apply {
                adapter = ArrayAdapter(this@QuickEntryActivity, android.R.layout.simple_spinner_dropdown_item, categories)
            }
            if (prefilledCategory != null) {
                val idx = categories.indexOf(prefilledCategory)
                if (idx >= 0) categorySpinner.setSelection(idx)
            }
            root.addView(TextView(this).apply {
                text = if (si) "ප්‍රවර්ගය" else "Category"
            })
            root.addView(categorySpinner)
        }

        val amountInput = EditText(this).apply {
            hint = if (si) "මුදල (රු.)" else "Amount (LKR)"
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
        }
        root.addView(amountInput)

        val noteInput = EditText(this).apply {
            hint = if (si) "සටහන (විකල්ප)" else "Note (optional)"
            inputType = InputType.TYPE_CLASS_TEXT
        }
        root.addView(noteInput)

        val buttons = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, (12 * dp).toInt(), 0, 0)
        }
        val cancelBtn = Button(this).apply {
            text = if (si) "අවලංගු කරන්න" else "Cancel"
            setOnClickListener { finish() }
        }
        val saveBtn = Button(this).apply {
            text = if (si) "සුරකින්න" else "Save"
            setOnClickListener {
                val amount = parsePositiveMinor(amountInput.text?.toString())
                if (amount == null) {
                    amountInput.error = if (si) "වලංගු මුදලක් ඇතුළත් කරන්න" else "Enter a valid positive amount"
                    return@setOnClickListener
                }
                val srcWallet = wallets[walletSpinner.selectedItemPosition].first
                val dstWallet = targetSpinner?.let { wallets[it.selectedItemPosition].first }
                if (kind == "transfer" && srcWallet == dstWallet) {
                    Toast.makeText(
                        this@QuickEntryActivity,
                        if (si) "වෙනස් පසුම්බි තෝරන්න" else "Select two different wallets",
                        Toast.LENGTH_SHORT,
                    ).show()
                    return@setOnClickListener
                }
                val cat = categorySpinner?.selectedItem?.toString() ?: ""
                val key = "quick:${System.currentTimeMillis()}"
                val result = NotificationLedger.saveQuickTransaction(
                    context = this@QuickEntryActivity,
                    kind = kind,
                    walletId = srcWallet,
                    targetWalletId = dstWallet,
                    amountMinor = amount,
                    category = cat,
                    note = noteInput.text?.toString() ?: "",
                    occurrenceKey = key,
                )
                if (result is NotificationSaveResult.Saved) {
                    reminders.refreshQuick()
                    reminders.postSavedConfirmation(
                        notificationId = 900_001,
                        title = titleText,
                        amountMinor = amount,
                        occurrenceKey = key,
                    )
                    finish()
                } else {
                    Toast.makeText(
                        this@QuickEntryActivity,
                        if (si) "සුරැකීමට නොහැකි විය" else "Could not save transaction",
                        Toast.LENGTH_SHORT,
                    ).show()
                }
            }
        }
        buttons.addView(cancelBtn, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        buttons.addView(View(this), LinearLayout.LayoutParams((8 * dp).toInt(), 1))
        buttons.addView(saveBtn, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        root.addView(buttons)
        setContentView(root)
    }
}
