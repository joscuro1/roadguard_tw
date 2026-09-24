package tw.roadguard.roadguard_tw

import android.app.PictureInPictureParams
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.system.exitProcess

class MainActivity : FlutterActivity() {
    private lateinit var hud: SpeedHud
    private lateinit var overlayChannel: MethodChannel
    private var floating = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        hud = SpeedHud.of(applicationContext)
        overlayChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tw.roadguard/overlay")
        hud.onEvent = { event ->
            overlayChannel.invokeMethod(event, null)
        }
        overlayChannel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "canDraw" -> result.success(
                        if (Build.VERSION.SDK_INT >= 23) Settings.canDrawOverlays(this) else true
                    )
                    "requestPermission" -> {
                        if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this)) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName"),
                            )
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                        }
                        result.success(null)
                    }
                    "show" -> {
                        hud.show()
                        result.success(null)
                    }
                    "hide" -> {
                        hud.hide()
                        result.success(null)
                    }
                    "setFloating" -> {
                        floating = call.arguments as? Boolean ?: false
                        result.success(null)
                    }
                    "enterPip" -> {
                        enterPip()
                        result.success(null)
                    }
                    "moveToBack" -> {
                        moveTaskToBack(true)
                        result.success(null)
                    }
                    "update" -> {
                        val args = call.arguments as? Map<*, *>
                        val speed = (args?.get("speed") as? Number)?.toInt() ?: 0
                        val limit = (args?.get("limit") as? Number)?.toInt()
                        val dist = (args?.get("dist") as? Number)?.toInt()
                        val over = args?.get("over") as? Boolean ?: false
                        hud.update(speed, limit, dist, over)
                        result.success(null)
                    }
                    "share" -> {
                        val text = call.arguments as? String ?: ""
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        startActivity(Intent.createChooser(send, "Share"))
                        result.success(null)
                    }
                    "forceClose" -> {
                        floating = false
                        hud.hide()
                        if (Build.VERSION.SDK_INT >= 21) {
                            finishAndRemoveTask()
                        } else {
                            finishAffinity()
                        }
                        result.success(null)
                        Process.killProcess(Process.myPid())
                        exitProcess(0)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (floating && !hud.isShowing()) enterPip()
    }

    private fun enterPip() {
        if (Build.VERSION.SDK_INT < 26) return
        try {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(9, 16))
                .build()
            enterPictureInPictureMode(params)
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        if (!isChangingConfigurations && !floating && ::hud.isInitialized) hud.hide()
        super.onDestroy()
    }
}
