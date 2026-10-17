package com.marvinjgarcia.money_manager

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/**
 * Widget de la pantalla de inicio: un botón amarillo «Registrar gasto» que abre
 * Pisto en el registro de un movimiento.
 *
 * Es solo un botón: no se actualiza solo (`updatePeriodMillis = 0`) y no muestra
 * saldos ni importes, para que sea seguro dejarlo a la vista en la pantalla de
 * inicio. El candado biométrico de la app sigue pasando primero.
 */
class QuickAddWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val pending = PendingIntent.getActivity(
            context,
            0,
            QuickAddLauncher.intent(context),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_add)
            views.setOnClickPendingIntent(R.id.widget_quick_add_root, pending)
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
