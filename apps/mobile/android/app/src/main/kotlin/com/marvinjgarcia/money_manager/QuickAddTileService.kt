package com.marvinjgarcia.money_manager

import android.app.PendingIntent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Mosaico «Registrar gasto» del panel de Ajustes rápidos (donde están la linterna
 * o la calculadora). Al tocarlo cierra el panel y abre Pisto en el registro de
 * un movimiento. La persona lo agrega una vez desde «Editar» en el panel.
 *
 * No lleva datos: es solo un lanzador, así que no muestra nada del dinero ni del
 * espacio. El candado biométrico de la app sigue pasando primero.
 */
class QuickAddTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        val tile = qsTile ?: return
        // Es una acción, no un interruptor: nunca queda «encendido».
        tile.state = Tile.STATE_INACTIVE
        // Sin subtítulo, Android muestra el estado («Desactivado») bajo el nombre.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = getString(R.string.quick_add_tile_subtitle)
        }
        tile.updateTile()
    }

    override fun onClick() {
        super.onClick()
        // Con el teléfono bloqueado se pide desbloquear antes de abrir la app.
        if (isLocked) unlockAndRun { openQuickAdd() } else openQuickAdd()
    }

    private fun openQuickAdd() {
        val intent = QuickAddLauncher.intent(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            // Desde Android 14 el sistema exige un PendingIntent.
            val pending = PendingIntent.getActivity(
                this,
                0,
                intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            startActivityAndCollapse(pending)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
