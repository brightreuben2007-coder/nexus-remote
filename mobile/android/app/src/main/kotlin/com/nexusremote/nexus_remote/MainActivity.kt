package com.nexusremote.nexus_remote

import android.os.Build
import android.content.Intent
import android.net.Uri
import android.net.InetAddresses
import java.net.Inet4Address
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

    private val files by lazy { FilePicker(this) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 7015) {
            files.receive(resultCode, data)
        } else {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onPause() {
        motor.cancel()
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        files.bind(MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nexus/files"))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nexus/viewer")
            .setMethodCallHandler { call, result ->
                if (call.method == "protect" && call.arguments is Boolean) {
                    val flags = WindowManager.LayoutParams.FLAG_SECURE
                    if (call.arguments == true) {
                        window.addFlags(flags)
                    } else {
                        window.clearFlags(flags)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nexus/desktop")
            .setMethodCallHandler { call, result ->
                val client = "com.microsoft.rdc.androidx"
                try {
                    when (call.method) {
                        "installed" -> result.success(packageManager.getLaunchIntentForPackage(client) != null)
                        "store" -> {
                            val url = Uri.parse("https://play.google.com/store/apps/details?id=$client")
                            startActivity(Intent(Intent.ACTION_VIEW, url))
                            result.success(true)
                        }
                        "open" -> {
                            val host = call.arguments as? String
                            val home = packageManager.getLaunchIntentForPackage(client)
                            if (home == null) {
                                result.success("missing")
                                return@setMethodCallHandler
                            }
                            val address = if (host != null && Build.VERSION.SDK_INT >= 29 &&
                                InetAddresses.isNumericAddress(host)
                            ) InetAddresses.parseNumericAddress(host) else null
                            if (address is Inet4Address && address.isSiteLocalAddress &&
                                address.hostAddress == host
                            ) {
                                val uri = Uri.parse("rdp://full%20address=s:$host:3389")
                                val intent = Intent(Intent.ACTION_VIEW, uri).setPackage(client)
                                if (intent.resolveActivity(packageManager) != null) {
                                    startActivity(intent)
                                    result.success("address")
                                    return@setMethodCallHandler
                                }
                            }
                            startActivity(home)
                            result.success("home")
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: android.content.ActivityNotFoundException) {
                    result.error("UNAVAILABLE", "App unavailable", null)
                } catch (error: SecurityException) {
                    result.error("DENIED", "Android blocked app launch", null)
                }
            }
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
