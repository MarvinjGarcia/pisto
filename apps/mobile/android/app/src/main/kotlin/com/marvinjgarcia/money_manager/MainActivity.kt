package com.marvinjgarcia.money_manager

import android.graphics.Color
import android.os.Build
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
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
        // Tapar la app en las recientes (lib/core/auth/recents_cover.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pisto/recents")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "cover" -> result.success(coverRecents(call.arguments == true))
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Que la miniatura de las apps recientes no lleve el contenido. Antes de
     * Android 13 solo se puede marcando la ventana como segura, que además impide
     * las capturas de pantalla: devuelve si este es el caso.
     */
    private fun coverRecents(cover: Boolean): Boolean {
        covering = cover
        if (!cover) uncover()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!cover)
            return false
        }
        if (cover) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
        return true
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

    private var covering = false
    private var cover: View? = null

    /**
     * Al abrir las recientes desde la propia app, Android no enseña una miniatura
     * sino la ventana en vivo: hay que ponerle algo encima en cuanto deja de estar
     * delante. En pantalla dividida perder el foco no es irse, y no se tapa.
     */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) uncover() else if (!isInMultiWindowMode) cover()
    }

    override fun onPause() {
        cover()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        // Si aún no tiene el foco, lo quita onWindowFocusChanged.
        if (hasWindowFocus() || isInMultiWindowMode) uncover()
    }

    private fun cover() {
        if (!covering || cover != null) return
        val side = (72 * resources.displayMetrics.density).toInt()
        val icon = ImageView(this).apply {
            setImageDrawable(packageManager.getApplicationIcon(packageName))
        }
        cover = FrameLayout(this).apply {
            setBackgroundColor(background())
            // Lo de debajo no se toca ni se lee mientras tanto.
            isClickable = true
            addView(icon, FrameLayout.LayoutParams(side, side, Gravity.CENTER))
        }.also {
            addContentView(
                it,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT,
                ),
            )
        }
    }

    private fun uncover() {
        cover?.let { (it.parent as? ViewGroup)?.removeView(it) }
        cover = null
    }

    /** El fondo de la ventana, claro u oscuro como el teléfono. */
    private fun background(): Int {
        val value = TypedValue()
        val found = theme.resolveAttribute(android.R.attr.colorBackground, value, true)
        val isColor = value.type in TypedValue.TYPE_FIRST_COLOR_INT..TypedValue.TYPE_LAST_COLOR_INT
        return if (found && isColor) value.data else Color.BLACK
    }
}
