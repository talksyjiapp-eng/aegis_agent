package com.example.aegis_agent

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs

class AegisAccessibilityService : AccessibilityService() {

    companion object {
        var instance: AegisAccessibilityService? = null
        var lastScreenText: String = "Screen abhi read nahi hui hai."
        var currentState: String = "IDLE"
        var activeAgentLabel: String = "AEGIS LIVE"
        var stopRequested: Boolean = false
        var quickScanRequested: Boolean = false
    }

    private var windowManager: WindowManager? = null
    private var orbRoot: LinearLayout? = null
    private var faceCircle: LinearLayout? = null
    private var leftEye: View? = null
    private var rightEye: View? = null
    private var mouthBar: View? = null
    private var statusBadge: TextView? = null

    private val handler = Handler(Looper.getMainLooper())
    private var animTick = 0
    private var isRunningAnim = false

    private val animRunnable = object : Runnable {
        override fun run() {
            if (!isRunningAnim || orbRoot == null) return
            animTick++
            updateFaceAnimation()
            handler.postDelayed(this, 180)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        showFloatingCornerFace()
        isRunningAnim = true
        handler.post(animRunnable)
    }

    fun setOrbState(newState: String, agentName: String = "") {
        currentState = newState
        if (agentName.isNotEmpty()) {
            activeAgentLabel = agentName.uppercase()
        }
        handler.post {
            updateFaceColorsAndBadge()
        }
    }

    private fun updateFaceColorsAndBadge() {
        val (borderColor, badgeText, badgeBg) = when (currentState) {
            "LISTENING" -> Triple("#FF2A85", "SUN RAHI HUN", "#DD4A0420")
            "SEEING" -> Triple("#38BDF8", "SCREEN DEKH RAHI", "#DD0C2D48")
            "SPEAKING" -> Triple("#10B981", "BOL RAHI HUN", "#DD063729")
            "CYBER" -> Triple("#EF4444", "CYBER AUDIT (STOP)", "#DD450A0A")
            "CODE" -> Triple("#F59E0B", "CODE SURGEON", "#DD451A03")
            "SHIZUKU" -> Triple("#EC4899", "SHIZUKU KERNEL", "#DD500724")
            "WORKING" -> Triple("#A855F7", "$activeAgentLabel (STOP)", "#DD2E1065")
            else -> Triple("#00F0FF", activeAgentLabel, "#CC0B1222")
        }

        val c = Color.parseColor(borderColor)
        val circleBg = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor("#E6090E1A"))
            setStroke(5, c)
        }
        faceCircle?.background = circleBg
        leftEye?.setBackgroundColor(c)
        rightEye?.setBackgroundColor(c)
        mouthBar?.setBackgroundColor(c)

        statusBadge?.text = badgeText
        statusBadge?.setTextColor(c)
        val pillBg = GradientDrawable().apply {
            cornerRadius = 24f
            setColor(Color.parseColor(badgeBg))
            setStroke(2, c)
        }
        statusBadge?.background = pillBg
    }

    private fun updateFaceAnimation() {
        val blink = (animTick % 22 == 0)
        leftEye?.layoutParams = leftEye?.layoutParams?.apply {
            height = if (blink) 3 else 12
        }
        rightEye?.layoutParams = rightEye?.layoutParams?.apply {
            height = if (blink) 3 else 12
        }
        leftEye?.requestLayout()
        rightEye?.requestLayout()

        val activeWorking = currentState in listOf("WORKING", "CYBER", "CODE", "SHIZUKU")
        val mouthH = when {
            currentState == "SPEAKING" -> if (animTick % 2 == 0) 18 else 6
            currentState == "LISTENING" -> if (animTick % 2 == 0) 12 else 8
            activeWorking -> if (animTick % 2 == 0) 10 else 4
            else -> 5
        }
        val mouthW = when (currentState) {
            "SPEAKING" -> if (animTick % 2 == 0) 34 else 22
            else -> 26
        }
        mouthBar?.layoutParams = mouthBar?.layoutParams?.apply {
            height = mouthH
            width = mouthW
        }
        mouthBar?.requestLayout()
    }

    private fun showFloatingCornerFace() {
        if (orbRoot != null) return
        try {
            windowManager = getSystemService(WINDOW_SERVICE) as? WindowManager

            val container = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_HORIZONTAL
            }

            val circle = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                elevation = 16f
            }

            val eyesRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }

            val lEye = View(this).apply {
                layoutParams = LinearLayout.LayoutParams(16, 12).apply {
                    setMargins(0, 0, 18, 0)
                }
            }
            val rEye = View(this).apply {
                layoutParams = LinearLayout.LayoutParams(16, 12)
            }
            eyesRow.addView(lEye)
            eyesRow.addView(rEye)

            val mouth = View(this).apply {
                layoutParams = LinearLayout.LayoutParams(26, 6).apply {
                    setMargins(0, 14, 0, 0)
                }
            }

            circle.addView(eyesRow)
            circle.addView(mouth)

            val badge = TextView(this).apply {
                text = "AEGIS LIVE"
                textSize = 9.5f
                setPadding(14, 4, 14, 4)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    setMargins(0, 6, 0, 0)
                }
            }

            container.addView(circle, LinearLayout.LayoutParams(126, 126))
            container.addView(badge)

            faceCircle = circle
            leftEye = lEye
            rightEye = rEye
            mouthBar = mouth
            statusBadge = badge
            orbRoot = container
            updateFaceColorsAndBadge()

            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.END
                x = 18
                y = 320
            }

            var initialX = 0
            var initialY = 0
            var initialTouchX = 0f
            var initialTouchY = 0f
            var downTime = 0L

            container.setOnTouchListener { v, event ->
                when (event.action) {
                    MotionEvent.ACTION_DOWN -> {
                        initialX = params.x
                        initialY = params.y
                        initialTouchX = event.rawX
                        initialTouchY = event.rawY
                        downTime = System.currentTimeMillis()
                        true
                    }
                    MotionEvent.ACTION_MOVE -> {
                        params.x = initialX - (event.rawX - initialTouchX).toInt()
                        params.y = initialY + (event.rawY - initialTouchY).toInt()
                        windowManager?.updateViewLayout(container, params)
                        true
                    }
                    MotionEvent.ACTION_UP -> {
                        val moved = abs(event.rawX - initialTouchX) + abs(event.rawY - initialTouchY)
                        val heldMs = System.currentTimeMillis() - downTime
                        if (moved < 15) {
                            v.performClick()
                            val isBusyState = currentState in listOf("WORKING", "CYBER", "CODE", "SHIZUKU")
                            if (isBusyState) {
                                stopRequested = true
                                setOrbState("IDLE", "AEGIS LIVE")
                            } else {
                                captureCurrentScreen()
                                if (heldMs > 650) {
                                    quickScanRequested = true
                                }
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

            windowManager?.addView(container, params)
        } catch (_: Exception) {}
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        captureCurrentScreen()
    }

    fun captureCurrentScreen(): String {
        val root = rootInActiveWindow ?: return lastScreenText
        val sb = StringBuilder()
        val pkg = root.packageName?.toString() ?: "unknown"
        val dm = resources.displayMetrics
        val w = dm.widthPixels.coerceAtLeast(1)
        val h = dm.heightPixels.coerceAtLeast(1)
        sb.append("[App: ").append(pkg).append("] ")
        traverseNodes(root, sb, w, h)
        val result = sb.toString().trim()
        if (result.isNotEmpty() && !pkg.contains("aegis_agent")) {
            lastScreenText = if (result.length > 2200) result.substring(0, 2200) else result
        }
        return lastScreenText
    }

    private fun traverseNodes(node: AccessibilityNodeInfo?, sb: StringBuilder, screenW: Int, screenH: Int) {
        if (node == null) return
        val txt = node.text?.toString()?.trim()
        val desc = node.contentDescription?.toString()?.trim()
        val editable = if (node.isEditable) "(Input)" else ""
        val clickable = node.isClickable

        val rect = Rect()
        node.getBoundsInScreen(rect)
        val xPct = ((rect.centerX() * 100f) / screenW).toInt().coerceIn(1, 99)
        val yPct = ((rect.centerY() * 100f) / screenH).toInt().coerceIn(1, 99)
        val coordTag = if (clickable || node.isEditable) "@($xPct,$yPct)" else ""

        if (!txt.isNullOrEmpty()) {
            sb.append(txt).append(editable).append(coordTag).append(" | ")
        } else if (!desc.isNullOrEmpty()) {
            sb.append(desc).append(editable).append(coordTag).append(" | ")
        } else if (node.isEditable) {
            sb.append("InputBox").append(coordTag).append(" | ")
        }
        for (i in 0 until node.childCount) {
            traverseNodes(node.getChild(i), sb, screenW, screenH)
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
        }
        if (targetNode == null) {
            val hints = listOf("Search", "Type", "Message", "Comment", "Ask", "Write", "Add a comment")
            for (h in hints) {
                if (clickNodeByText(h)) {
                    val refreshed = rootInActiveWindow
                    targetNode = refreshed?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: findFirstEditableNode(refreshed)
                    if (targetNode != null) break
                }
            }
        }

        val activeInput = targetNode ?: return false

        activeInput.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        activeInput.performAction(AccessibilityNodeInfo.ACTION_FOCUS)

        val args = Bundle()
        args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, textToType)
        var typed = activeInput.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)

        if (!typed) {
            try {
                val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                clipboard?.setPrimaryClip(ClipData.newPlainText("aegis_input", textToType))
                typed = activeInput.performAction(AccessibilityNodeInfo.ACTION_PASTE)
            } catch (_: Exception) {}
        }

        if (typed && submitEnter) {
            handler.postDelayed({
                val submitLabels = listOf("Send", "Search", "Post", "Go", "Done", "Submit", "Next")
                for (lbl in submitLabels) {
                    if (clickNodeByText(lbl)) break
                }
            }, 350)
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
        isRunningAnim = false
        handler.removeCallbacks(animRunnable)
        try {
            if (orbRoot != null) {
                windowManager?.removeView(orbRoot)
                orbRoot = null
            }
        } catch (_: Exception) {}
        instance = null
    }
}
