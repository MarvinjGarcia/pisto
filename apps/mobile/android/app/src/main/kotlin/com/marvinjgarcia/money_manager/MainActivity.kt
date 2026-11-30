package com.marvinjgarcia.money_manager

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // El icono de temporada del launcher (lib/core/brand/app_icon.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pisto/app_icon")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "plan" -> {
                        val plan = call.arguments as? String
                        if (plan == null) {
                            result.error("plan", "Falta el plan del icono.", null)
                        } else {
                            try {
                                AppIconSwitcher.savePlan(this, plan)
                                result.success(null)
                            } catch (error: Exception) {
                                result.error("plan", error.message, null)
                            }
                        }
                    }
                    "current" -> result.success(AppIconSwitcher.current(this))
                    else -> result.notImplemented()
                }
            }
    }

    override fun onStart() {
        super.onStart()
        AppIconSwitcher.visible = true
    }

    /**
     * La app quedó atrás. Cambiar el icono ahora cerraría su tarea, y se puede
     * volver enseguida (otra app, un selector de archivos, la pantalla apagada):
     * si hay un cambio pendiente, se hace 15 minutos después.
     */
    override fun onStop() {
        super.onStop()
        AppIconSwitcher.visible = false
        AppIconSwitcher.applyLater(this)
    }
}
