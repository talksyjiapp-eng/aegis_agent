package com.example.aegis_agent

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.aegis.agent/tools"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "openAccessibilitySettings" -> {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success("Opened")
                }
                "isAccessibilityActive" -> {
                    result.success(AegisAccessibilityService.instance != null)
                }
                "readScreen" -> {
                    val service = AegisAccessibilityService.instance
                    if (service != null) {
                        result.success(service.captureCurrentScreen())
                    } else {
                        result.success("ACCESSIBILITY_OFF")
                    }
                }
                "screenAction" -> {
                    val action = call.argument<String>("action") ?: ""
                    val value = call.argument<String>("value") ?: ""
                    val service = AegisAccessibilityService.instance
                    if (service == null) {
                        result.success("Accessibility service band hai, pehle ON karein.")
                    } else {
                        val ok = when (action) {
                            "scroll_down" -> service.performScroll(true)
                            "scroll_up" -> service.performScroll(false)
                            "back" -> service.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_BACK)
                            "home" -> service.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME)
                            "click" -> service.clickNodeByText(value)
                            "type" -> service.typeTextInFocusedField(value)
                            else -> false
                        }
                        result.success(if (ok) "Action poora hua: $action $value" else "Screen par '$value' nahi mila")
                    }
                }
                "runTermux" -> {
                    val cmd = call.argument<String>("cmd") ?: ""
                    try {
                        val intent = Intent()
                        intent.setClassName("com.termux", "com.termux.app.RunCommandService")
                        intent.action = "com.termux.RUN_COMMAND"
                        intent.putExtra("com.termux.RUN_COMMAND_PATH", "/data/data/com.termux/files/usr/bin/bash")
                        intent.putExtra("com.termux.RUN_COMMAND_ARGUMENTS", arrayOf("-c", cmd))
                        intent.putExtra("com.termux.RUN_COMMAND_BACKGROUND", true)
                        startService(intent)
                        result.success("Sent")
                    } catch (e: Exception) {
                        result.error("TERMUX_ERR", e.message, null)
                    }
                }
                "launchApp" -> {
                    val target = (call.argument<String>("target") ?: "").lowercase()
                    try {
                        val pkg = when {
                            target.contains("insta") -> "com.instagram.android"
                            target.contains("whatsapp") -> "com.whatsapp"
                            target.contains("youtube") -> "com.google.android.youtube"
                            target.contains("termux") -> "com.termux"
                            else -> ""
                        }
                        if (pkg.isNotEmpty()) {
                            val launchIntent = packageManager.getLaunchIntentForPackage(pkg)
                            if (launchIntent != null) {
                                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(launchIntent)
                                result.success("App open kar diya: $pkg")
                            } else if (pkg == "com.instagram.android") {
                                val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://www.instagram.com/imran_vibe.s/"))
                                webIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(webIntent)
                                result.success("Instagram profile browser me khol diya")
                            } else {
                                result.success("App phone me install nahi mila: $pkg")
                            }
                        } else {
                            result.success("Target app samajh nahi aaya: $target")
                        }
                    } catch (e: Exception) {
                        result.success("Launch error: ${e.message}")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
