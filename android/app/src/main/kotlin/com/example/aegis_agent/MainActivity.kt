package com.example.aegis_agent

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.aegis.agent/tools"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "openAccessibilitySettings" -> {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
                }
                "isAccessibilityActive" -> {
                    result.success(AegisAccessibilityService.instance != null)
                }
                "consumeQuickScan" -> {
                    val q = AegisAccessibilityService.quickScanRequested
                    AegisAccessibilityService.quickScanRequested = false
                    result.success(q)
                }
                "setOrbState" -> {
                    val st = call.argument<String>("state") ?: "IDLE"
                    val ag = call.argument<String>("agent") ?: ""
                    AegisAccessibilityService.stopRequested = false
                    AegisAccessibilityService.instance?.setOrbState(st, ag)
                    result.success(true)
                }
                "isStopRequested" -> {
                    val stop = AegisAccessibilityService.stopRequested
                    if (stop) AegisAccessibilityService.stopRequested = false
                    result.success(stop)
                }
                "copyToClipboard" -> {
                    val txt = call.argument<String>("text") ?: ""
                    val cb = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                    cb?.setPrimaryClip(ClipData.newPlainText("aegis", txt))
                    result.success(true)
                }
                "readScreen" -> {
                    val svc = AegisAccessibilityService.instance
                    if (svc != null) {
                        result.success(svc.captureCurrentScreen())
                    } else {
                        result.success(AegisAccessibilityService.lastScreenText)
                    }
                }
                "screenAction" -> {
                    val svc = AegisAccessibilityService.instance
                    if (svc == null) {
                        result.success("Failed: Accessibility Service OFF")
                        return@setMethodCallHandler
                    }
                    val action = call.argument<String>("action") ?: ""
                    val value = call.argument<String>("value") ?: ""
                    val ok = when (action) {
                        "click" -> svc.clickNodeByText(value)
                        "type" -> svc.typeTextAndSubmit(value, false)
                        "type_enter" -> svc.typeTextAndSubmit(value, true)
                        "tap_xy" -> {
                            val parts = value.split(",")
                            if (parts.size == 2) {
                                val x = parts[0].trim().toFloatOrNull() ?: 50f
                                val y = parts[1].trim().toFloatOrNull() ?: 50f
                                svc.tapAtPercent(x, y)
                            } else false
                        }
                        "scroll_down" -> svc.performScroll(true)
                        "scroll_up" -> svc.performScroll(false)
                        "back" -> svc.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_BACK)
                        "home" -> svc.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME)
                        else -> false
                    }
                    result.success(if (ok) "Success: $action ($value)" else "Failed: $action ($value)")
                }
                "runTermux" -> {
                    val cmd = call.argument<String>("cmd") ?: ""
                    try {
                        val intent = Intent("com.termux.RUN_COMMAND").apply {
                            setClassName("com.termux", "com.termux.app.RunCommandService")
                            putExtra("com.termux.RUN_COMMAND_PATH", "/data/data/com.termux/files/usr/bin/bash")
                            putExtra("com.termux.RUN_COMMAND_ARGUMENTS", arrayOf("-c", cmd))
                            putExtra("com.termux.RUN_COMMAND_BACKGROUND", true)
                        }
                        startService(intent)
                        result.success("Termux Dispatched: $cmd")
                    } catch (e: Exception) {
                        result.success("Termux Intent Error: ${e.message}")
                    }
                }
                "launchApp" -> {
                    val target = (call.argument<String>("target") ?: "").trim()
                    try {
                        if (target.startsWith("http://") || target.startsWith("https://")) {
                            val i = Intent(Intent.ACTION_VIEW, Uri.parse(target)).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(i)
                            result.success("Opened URL: $target")
                        } else {
                            val pm = packageManager
                            val direct = pm.getLaunchIntentForPackage(target)
                            if (direct != null) {
                                direct.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(direct)
                                result.success("Launched Package: $target")
                            } else {
                                val pkgs = pm.getInstalledApplications(0)
                                val match = pkgs.firstOrNull {
                                    pm.getApplicationLabel(it).toString().contains(target, ignoreCase = true)
                                }
                                if (match != null) {
                                    val launch = pm.getLaunchIntentForPackage(match.packageName)
                                    launch?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    if (launch != null) startActivity(launch)
                                    result.success("Launched App: ${match.packageName}")
                                } else {
                                    result.success("App not found: $target")
                                }
                            }
                        }
                    } catch (e: Exception) {
                        result.success("Launch Error: ${e.message}")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
