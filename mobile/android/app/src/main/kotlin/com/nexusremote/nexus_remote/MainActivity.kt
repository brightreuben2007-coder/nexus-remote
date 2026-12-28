package com.nexusremote.nexus_remote

import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    @Suppress("DEPRECATION")
    private val motor by lazy { getSystemService(VIBRATOR_SERVICE) as Vibrator }

    override fun onPause() {
        motor.cancel()
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nexus/display")
            .setMethodCallHandler { call, result ->
                if (call.method == "rumble") {
                    val power = (call.arguments as? Int ?: 0).coerceIn(0, 255)
                    if (power == 0 || !hasWindowFocus()) {
                        motor.cancel()
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val strength = if (motor.hasAmplitudeControl()) power else VibrationEffect.DEFAULT_AMPLITUDE
                        motor.vibrate(VibrationEffect.createOneShot(160L, strength))
                    } else {
                        @Suppress("DEPRECATION")
                        motor.vibrate(160L)
                    }
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method != "awake") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) {
                    window.addFlags(flag)
                } else {
                    window.clearFlags(flag)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    window.insetsController?.apply {
                        if (call.arguments == true) {
                            systemBarsBehavior =
                                WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                            hide(WindowInsets.Type.systemBars())
                        } else {
                            show(WindowInsets.Type.systemBars())
                        }
                    }
                }
                result.success(null)
            }
    }
}
