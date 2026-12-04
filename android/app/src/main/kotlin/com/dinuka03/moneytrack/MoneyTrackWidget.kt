package com.dinuka03.moneytrack

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

internal fun moneyTrackRoute(context: Context, route: String): PendingIntent = PendingIntent.getActivity(
    context, 0, Intent(context, MainActivity::class.java).setAction("com.dinuka03.moneytrack.OPEN.$route")
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        .putExtra("moneytrackRoute", route),
    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)

class MoneyTrackWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val layout = RemoteViews(context.packageName, R.layout.moneytrack_widget).apply {
            setOnClickPendingIntent(R.id.widget_title, moneyTrackRoute(context, "open"))
            setOnClickPendingIntent(R.id.widget_income, moneyTrackRoute(context, "income"))
            setOnClickPendingIntent(R.id.widget_expense, moneyTrackRoute(context, "expense"))
            setOnClickPendingIntent(R.id.widget_food, moneyTrackRoute(context, "food-report"))
        }
        manager.updateAppWidget(ids, layout)
    }
}
