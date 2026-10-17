package com.marvinjgarcia.money_manager

import android.content.Context
import android.content.Intent

/**
 * El intent que abre Pisto directamente en el registro rápido de un movimiento.
 *
 * Es el mismo que arma el plugin `quick_actions` para el acceso directo del icono
 * («Registrar gasto»): acción `RUN` y un extra con el tipo del acceso. Así lo
 * recibe el plugin tanto con la app cerrada (arranque en frío) como abierta
 * (`onNewIntent`) y lo entrega a Dart (`AppShortcuts.addExpense`), donde el
 * shell abre la hoja de registro solo si quien entra puede escribir. Si algún día
 * cambia el plugin, el cambio va en estas dos constantes.
 */
object QuickAddLauncher {
    /** Clave del extra que lee `quick_actions_android` (`QuickActions.EXTRA_ACTION`). */
    private const val EXTRA_ACTION = "some unique action key"

    /** Tipo del acceso en Dart: `AppShortcuts.addExpense`. */
    private const val ADD_EXPENSE = "add_expense"

    fun intent(context: Context): Intent {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: Intent(context, MainActivity::class.java)
        return launch
            .setAction(Intent.ACTION_RUN)
            .putExtra(EXTRA_ACTION, ADD_EXPENSE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
    }
}
