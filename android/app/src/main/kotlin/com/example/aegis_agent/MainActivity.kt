package com.example.aegis_agent

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.aegis.agent/tools"
    private val NOTIF_CHANNEL = "aegis_background_channel"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createNotificationChannel()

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
                "consumeQuickScan" -> {
                    val req = AegisAccessibilityService.quickScanRequested
                    AegisAccessibilityService.quickScanRequested = false
                    result.success(req)
                }
                "setOrbState" -> {
                    val st = call.argument<String>("state") ?: "IDLE"
                    val ag = call.argument<String>("agent") ?: ""
                    if (st in listOf("WORKING", "CYBER", "CODE", "SHIZUKU")) {
                        AegisAccessibilityService.stopRequested = false
                        showPersistentNotification("Aegis Active: $ag", "Boss ka target poora kar rahi hun...")
                    } else if (st == "IDLE") {
                        cancelPersistentNotification()
                    }
                    AegisAccessibilityService.instance?.setOrbState(st, ag)
                    result.success("OK")
                }
                "isStopRequested" -> {
                    result.success(AegisAccessibilityService.stopRequested)
                }
                "copyToClipboard" -> {
                    val text = call.argument<String>("text") ?: ""
                    val cb = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    cb.setPrimaryClip(ClipData.newPlainText("AegisReply", text))
                    result.success("Copied")
                }
                "readScreen" -> {
                    val service = AegisAccessibilityService.instance
                    if (service != null) {
                        service.setOrbState("SEEING", "SCREEN PILOT")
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
                        service.setOrbState("WORKING", "SCREEN PILOT")
                        val ok = when (action) {
                            "scroll_down" -> service.performScroll(true)
                            "scroll_up" -> service.performScroll(false)
                            "back" -> service.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_BACK)
                            "home" -> service.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME)
                            "recents" -> service.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_RECENTS)
                            "click" -> service.clickNodeByText(value)
                            "type" -> service.typeTextAndSubmit(value, false)
                            "type_enter" -> service.typeTextAndSubmit(value, true)
                            "tap_xy" -> {
                                val parts = value.split(",")
                                val xp = parts.getOrNull(0)?.trim()?.toFloatOrNull() ?: 50f
                                val yp = parts.getOrNull(1)?.trim()?.toFloatOrNull() ?: 50f
                                service.tapAtPercent(xp, yp)
                            }
                            else -> false
                        }
                        result.success(if (ok) "Done: $action ($value)" else "Failed: $action ($value)")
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
                        try {
                            startService(intent)
                        } catch (_: Exception) {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            }
                        }
                        result.success("Termux me command chala di: $cmd")
                    } catch (e: Exception) {
                        result.success("Termux error: ${e.message}")
                    }
                }
                "launchApp" -> {
                    val target = (call.argument<String>("target") ?: "").lowercase().trim()
                    try {
                        if (target.startsWith("http://") || target.startsWith("https://")) {
                            val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse(target))
                            webIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(webIntent)
                            result.success("URL khol diya: $target")
                        } else if (target.contains("setting")) {
                            val sIntent = Intent(Settings.ACTION_SETTINGS)
                            sIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(sIntent)
                            result.success("Phone Settings khol di")
                        } else {
                            var pkg = when {
                                target.contains("insta") -> "com.instagram.android"
                                target.contains("whatsapp") -> "com.whatsapp"
                                target.contains("youtube") -> "com.google.android.youtube"
                                target.contains("termux") -> "com.termux"
                                target.contains("chrome") || target.contains("browser") -> "com.android.chrome"
                                target.contains("capcut") -> "com.lemon.lvoverseas"
                                target.contains("vn") -> "com.frontrow.vlog"
                                target.contains("chatgpt") -> "com.openai.chatgpt"
                                else -> ""
                            }

                            if (pkg.isEmpty()) {
                                val apps = packageManager.getInstalledApplications(PackageManager.GET_META_DATA)
                                for (app in apps) {
                                    val label = packageManager.getApplicationLabel(app).toString().lowercase()
                                    if (label.contains(target) || app.packageName.lowercase().contains(target)) {
                                        if (packageManager.getLaunchIntentForPackage(app.packageName) != null) {
                                            pkg = app.packageName
                                            break
                                        }
                                    }
                                }
                            }

                            if (pkg.isNotEmpty()) {
                                val launchIntent = packageManager.getLaunchIntentForPackage(pkg)
                                if (launchIntent != null) {
                                    launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    startActivity(launchIntent)
                                    result.success("App khol diya: $target ($pkg)")
                                } else {
                                    result.success("App launchable nahi hai: $pkg")
                                }
                            } else {
                                result.success("Phone me '$target' app nahi mila")
                            }
                        }
                    } catch (e: Exception) {
                        result.success("Launch error: ${e.message}")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(NOTIF_CHANNEL, "Aegis Autonomous Background", NotificationManager.IMPORTANCE_LOW)
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }
    }

    private fun showPersistentNotification(title: String, body: String) {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, NOTIF_CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notif = builder
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .build()
        val manager = getSystemService(NotificationManager::class.java)
        manager?.notify(1001, notif)
    }

    private fun cancelPersistentNotification() {
        val manager = getSystemService(NotificationManager::class.java)
        manager?.cancel(1001)
    }
}
