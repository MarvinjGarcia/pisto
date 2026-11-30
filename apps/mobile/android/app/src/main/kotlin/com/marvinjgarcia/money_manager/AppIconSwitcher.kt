package com.marvinjgarcia.money_manager

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import org.json.JSONArray

/**
 * El icono de temporada en el launcher, como hace Duolingo: un activity-alias por
 * temporada (ver AndroidManifest.xml) y solo uno encendido.
 *
 * Dart decide las fechas (la misma temporada que pinta la app, con el ajuste de
 * Apariencia) y manda un plan: una lista de `{at, icon}` con la hora en que
 * empieza cada icono. Aquí se guarda y se aplica, nunca con la app a la vista:
 *  - con una alarma en la fecha del próximo cambio, aunque la app no se abra;
 *  - si en ese momento la app se veía (o se cambió el ajuste en Apariencia),
 *    15 minutos después de salir de ella y solo si sigue sin verse;
 *  - al reiniciar el teléfono o actualizar la app, se vuelve a programar.
 *
 * Cambiar de alias cierra la tarea de la app y la quita de Recientes (el
 * proceso sigue; comprobado en un Pixel): por eso nunca se cambia mientras la
 * persona podría volver a lo que estaba haciendo.
 */
object AppIconSwitcher {
    private const val PREFS = "pisto_app_icon"
    private const val KEY_PLAN = "plan"
    const val ACTION_CHANGE = "com.marvinjgarcia.money_manager.APP_ICON_CHANGE"

    /** Temporada (o null, la marca base) → nombre del alias en el manifiesto. */
    private val aliases = linkedMapOf(
        null to "LauncherBase",
        "patrio" to "LauncherPatrio",
        "navidad" to "LauncherNavidad",
        "verano" to "LauncherVerano",
    )

    /** La app está a la vista: el cambio espera a que se salga de ella. */
    @Volatile
    var visible = false

    private fun component(context: Context, alias: String): ComponentName {
        // Los alias se declaran relativos al namespace, que es el paquete de las clases.
        val namespace = MainActivity::class.java.name.substringBeforeLast('.')
        return ComponentName(context.packageName, "$namespace.$alias")
    }

    /** El icono que se ve ahora (null: el de la marca base). */
    fun current(context: Context): String? {
        val pm = context.packageManager
        for ((icon, alias) in aliases) {
            val state = pm.getComponentEnabledSetting(component(context, alias))
            val enabled = when (state) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> icon == null
                else -> false
            }
            if (enabled) return icon
        }
        return null
    }

    /** Guarda el plan que manda Dart y programa el próximo cambio. */
    fun savePlan(context: Context, plan: String) {
        JSONArray(plan) // Que sea válido antes de guardarlo.
        prefs(context).edit().putString(KEY_PLAN, plan).apply()
        scheduleNext(context)
    }

    /** Margen para cambiar el icono si la app quedó atrás sin salir de ella. */
    private const val LATER_MS = 15 * 60 * 1000L

    /** El icono que el plan pide para ahora, si no es el que ya está. */
    private fun pending(context: Context): Wanted? {
        val plan = readPlan(context) ?: return null
        val now = System.currentTimeMillis()
        var due: Entry? = null
        for (entry in plan) {
            if (entry.at <= now && (due == null || entry.at >= due.at)) due = entry
        }
        val icon = due?.icon ?: return null
        val wanted = icon.ifEmpty { null }
        if (!aliases.containsKey(wanted) || wanted == current(context)) return null
        return Wanted(wanted)
    }

    /** Pone el icono que toca ahora según el plan, si no es el que ya está. */
    fun applyDue(context: Context) {
        val wanted = pending(context) ?: return
        switchTo(context, wanted.icon)
    }

    /** La app quedó atrás: el cambio pendiente, más tarde. */
    fun applyLater(context: Context) {
        if (pending(context) == null) return
        schedule(context, System.currentTimeMillis() + LATER_MS)
    }

    private fun switchTo(context: Context, icon: String?) {
        val pm = context.packageManager
        // Primero el nuevo, luego los demás: nunca queda la app sin icono.
        pm.setComponentEnabledSetting(
            component(context, aliases.getValue(icon)),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        for ((other, alias) in aliases) {
            if (other == icon) continue
            pm.setComponentEnabledSetting(
                component(context, alias),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    /** Una alarma (no exacta: basta con que sea ese día) para el próximo cambio. */
    fun scheduleNext(context: Context) {
        val now = System.currentTimeMillis()
        val next = readPlan(context)?.filter { it.at > now }?.minByOrNull { it.at }
        schedule(context, next?.at)
    }

    private fun schedule(context: Context, at: Long?) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, AppIconReceiver::class.java).setAction(ACTION_CHANGE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (at == null) alarms.cancel(intent)
        else alarms.setAndAllowWhileIdle(AlarmManager.RTC, at, intent)
    }

    private data class Entry(val at: Long, val icon: String)

    /** Un icono pedido (null dentro es la marca base). */
    private class Wanted(val icon: String?)

    private fun readPlan(context: Context): List<Entry>? {
        val raw = prefs(context).getString(KEY_PLAN, null) ?: return null
        return try {
            val array = JSONArray(raw)
            (0 until array.length()).map {
                val item = array.getJSONObject(it)
                Entry(item.getLong("at"), item.optString("icon", ""))
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}

/** La alarma del próximo cambio, el reinicio y la actualización de la app. */
class AppIconReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!AppIconSwitcher.visible) AppIconSwitcher.applyDue(context)
        AppIconSwitcher.scheduleNext(context)
    }
}
