package com.example.aegis_agent

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.graphics.Color
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.MotionEvent
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.TextView
import kotlin.math.abs

class AegisAccessibilityService : AccessibilityService() {

    companion object {
        var instance: AegisAccessibilityService? = null
        var lastScreenText: String = "Screen abhi read nahi hui hai."
    }

    private var windowManager: WindowManager? = null
    private var floatingOrb: TextView? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        showFloatingCornerOrb()
    }

    private fun showFloatingCornerOrb() {
        if (floatingOrb != null) return
        try {
            windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
            val orb = TextView(this).apply {
                text = "⚡"
                textSize = 18f
                setTextColor(Color.CYAN)
                gravity = Gravity.CENTER
                val bg = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.parseColor("#CC0F172A"))
                    setStroke(4, Color.parseColor("#00F0FF"))
                }
                background = bg
                elevation = 12f
            }

            val params = WindowManager.LayoutParams(
                125,
                125,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.END
                x = 20
                y = 350
            }

            var initialX = 0
            var initialY = 0
            var initialTouchX = 0f
            var initialTouchY = 0f

            orb.setOnTouchListener { v, event ->
                when (event.action) {
                    MotionEvent.ACTION_DOWN -> {
                        initialX = params.x
                        initialY = params.y
                        initialTouchX = event.rawX
                        initialTouchY = event.rawY
                        true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        params.x = initialX - (event.rawX - initialTouchX).toInt()
                        params.y = initialY + (event.rawY - initialTouchY).toInt()
                        windowManager?.updateViewLayout(orb, params)
                        true
                    }
                    MotionEvent.ACTION_UP -> {
                        val moved = abs(event.rawX - initialTouchX) + abs(event.rawY - initialTouchY)
                        if (moved < 15) {
                            v.performClick()
                            captureCurrentScreen()
                            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                            launchIntent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            if (launchIntent != null) startActivity(launchIntent)
                        }
                        true
                    }
                    else -> false
                }
            }

            floatingOrb = orb
            windowManager?.addView(orb, params)
        } catch (_: Exception) {}
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        captureCurrentScreen()
    }

    fun captureCurrentScreen(): String {
        val root = rootInActiveWindow ?: return lastScreenText
        val sb = StringBuilder()
        traverseNodes(root, sb)
        val result = sb.toString().trim()
        if (result.isNotEmpty() && !result.contains("AEGIS // BOSS LOYAL AI")) {
            lastScreenText = if (result.length > 1500) result.substring(0, 1500) else result
        }
        return lastScreenText
    }

    private fun traverseNodes(node: AccessibilityNodeInfo?, sb: StringBuilder) {
        if (node == null) return
        val txt = node.text?.toString()?.trim()
        val desc = node.contentDescription?.toString()?.trim()
        if (!txt.isNullOrEmpty()) {
            sb.append(txt).append(" | ")
        } else if (!desc.isNullOrEmpty()) {
            sb.append(desc).append(" | ")
        }
        for (i in 0 until node.childCount) {
            traverseNodes(node.getChild(i), sb)
        }
    }

    fun clickNodeByText(targetText: String): Boolean {
        val root = rootInActiveWindow ?: return false
        val nodes = root.findAccessibilityNodeInfosByText(targetText) ?: return false
        for (node in nodes) {
            var clickable: AccessibilityNodeInfo? = node
            while (clickable != null && !clickable.isClickable) {
                clickable = clickable.parent
            }
            if (clickable != null && clickable.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                return true
            }
        }
        return false
    }

    fun typeTextInFocusedField(textToType: String): Boolean {
        val root = rootInActiveWindow ?: return false
        val focused = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return false
        val args = Bundle()
        args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, textToType)
        return focused.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }

    fun performScroll(down: Boolean): Boolean {
        val displayMetrics = resources.displayMetrics
        val midX = displayMetrics.widthPixels / 2f
        val startY = if (down) displayMetrics.heightPixels * 0.75f else displayMetrics.heightPixels * 0.25f
        val endY = if (down) displayMetrics.heightPixels * 0.25f else displayMetrics.heightPixels * 0.75f

        val path = Path().apply {
            moveTo(midX, startY)
            lineTo(midX, endY)
        }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 300))
            .build()
        return dispatchGesture(gesture, null, null)
    }

    override fun onInterrupt() {}

    override fun onDestroy() {
        super.onDestroy()
        try {
            if (floatingOrb != null) {
                windowManager?.removeView(floatingOrb)
                floatingOrb = null
            }
        } catch (_: Exception) {}
        instance = null
    }
}
