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
        var isWorkingOnGoal: Boolean = false
        var stopRequested: Boolean = false
    }

    private var windowManager: WindowManager? = null
    private var floatingOrb: TextView? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        showFloatingCornerOrb()
    }

    fun updateOrbState(working: Boolean) {
        isWorkingOnGoal = working
        floatingOrb?.post {
            floatingOrb?.text = if (working) "🛑" else "⚡"
            val bg = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor(if (working) "#DD2E1065" else "#CC0F172A"))
                setStroke(5, Color.parseColor(if (working) "#10B981" else "#00F0FF"))
            }
            floatingOrb?.background = bg
        }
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
                elevation = 14f
            }

            val params = WindowManager.LayoutParams(
                130,
                130,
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
                            if (isWorkingOnGoal) {
                                stopRequested = true
                                updateOrbState(false)
                            } else {
                                captureCurrentScreen()
                                val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                                launchIntent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                                if (launchIntent != null) startActivity(launchIntent)
                            }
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
        val pkg = root.packageName?.toString() ?: "unknown"
        sb.append("[App: ").append(pkg).append("] ")
        traverseNodes(root, sb)
        val result = sb.toString().trim()
        if (result.isNotEmpty() && !pkg.contains("aegis_agent")) {
            lastScreenText = if (result.length > 1800) result.substring(0, 1800) else result
        }
        return lastScreenText
    }

    private fun traverseNodes(node: AccessibilityNodeInfo?, sb: StringBuilder) {
        if (node == null) return
        val txt = node.text?.toString()?.trim()
        val desc = node.contentDescription?.toString()?.trim()
        val editable = if (node.isEditable) "(InputBox)" else ""
        if (!txt.isNullOrEmpty()) {
            sb.append(txt).append(editable).append(" | ")
        } else if (!desc.isNullOrEmpty()) {
            sb.append(desc).append(editable).append(" | ")
        } else if (node.isEditable) {
            sb.append("EmptyInputBox | ")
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

    fun tapAtPercent(xPct: Float, yPct: Float): Boolean {
        val dm = resources.displayMetrics
        val x = (dm.widthPixels * (xPct.coerceIn(5f, 95f) / 100f))
        val y = (dm.heightPixels * (yPct.coerceIn(5f, 95f) / 100f))
        val path = Path().apply { moveTo(x, y) }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 80))
            .build()
        return dispatchGesture(gesture, null, null)
    }

    fun typeTextAndSubmit(textToType: String, submitEnter: Boolean): Boolean {
        val root = rootInActiveWindow ?: return false
        var targetNode: AccessibilityNodeInfo? = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        if (targetNode == null) {
            targetNode = findFirstEditableNode(root)
            targetNode?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        }
        if (targetNode == null) return false

        val args = Bundle()
        args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, textToType)
        val typed = targetNode.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)

        if (typed && submitEnter) {
            val submitLabels = listOf("Send", "Search", "Post", "Go", "Done", "Submit")
            for (lbl in submitLabels) {
                if (clickNodeByText(lbl)) break
            }
        }
        return typed
    }

    private fun findFirstEditableNode(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
        if (node == null) return null
        if (node.isEditable) return node
        for (i in 0 until node.childCount) {
            val found = findFirstEditableNode(node.getChild(i))
            if (found != null) return found
        }
        return null
    }

    fun performScroll(down: Boolean): Boolean {
        val dm = resources.displayMetrics
        val midX = dm.widthPixels / 2f
        val startY = if (down) dm.heightPixels * 0.75f else dm.heightPixels * 0.25f
        val endY = if (down) dm.heightPixels * 0.25f else dm.heightPixels * 0.75f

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
