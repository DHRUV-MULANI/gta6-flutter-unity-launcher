package com.gta6.ready.now

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Small always-on overlay shown after the user grants SYSTEM_ALERT_WINDOW.
 * It is a foreground service so the bubble survives leaving the launcher, and
 * its notification is the persistent "home shortcut" reminder.
 */
class HomeOverlayService : Service() {
    companion object {
        private const val TAG = "ADFARM_OVERLAY"
        private const val CHANNEL_ID = "home_overlay"
        private const val NOTIFICATION_ID = 2002
        const val EXTRA_TITLE = "title"
        const val EXTRA_MESSAGE = "message"
    }

    private var overlayView: View? = null
    private var titleView: TextView? = null
    private var messageView: TextView? = null

    private fun launcherIntent(): Intent =
        Intent(this, LauncherActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
        }

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Always enter the foreground state first. If permission was revoked
        // between the Dart check and this service start, stopping after
        // startForeground avoids Android 8+ ForegroundServiceDidNotStartInTime.
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "GTA 6"
        val message = intent?.getStringExtra(EXTRA_MESSAGE) ?: "Tap to open"
        startForeground(NOTIFICATION_ID, buildNotification(title, message))
        if (!Settings.canDrawOverlays(this)) {
            Log.w(TAG, "Overlay permission is not granted; stopping service")
            stopSelf()
            return START_NOT_STICKY
        }
        addOverlay(title, message)
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        removeOverlay()
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                "Home shortcut",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Persistent shortcut to the launcher"
                setShowBadge(false)
            },
        )
    }

    private fun buildNotification(title: String, message: String): Notification {
        val open = launcherIntent()
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        val pending = PendingIntent.getActivity(this, 0, open, flags)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title)
            .setContentText(message)
            .setContentIntent(pending)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()
    }

    private fun addOverlay(title: String, message: String) {
        if (overlayView != null) {
            // Remote config can change the ad copy while the service is up.
            titleView?.text = "AD · $title"
            messageView?.text = message
            return
        }
        val manager = getSystemService(WINDOW_SERVICE) as? WindowManager ?: return

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E6141F35"))
                cornerRadius = 18f
            }
            setPadding(28, 18, 28, 18)
            alpha = 0.94f
        }
        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, 0, 0, 0)
        }
        header.addView(
            TextView(this).apply {
                text = "AD · $title"
                setTextColor(Color.WHITE)
                textSize = 15f
                typeface = Typeface.DEFAULT_BOLD
                layoutParams = LinearLayout.LayoutParams(
                    0,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    1f,
                )
                titleView = this
            },
        )
        header.addView(
            TextView(this).apply {
                text = "✕"
                setTextColor(Color.parseColor("#FF8A80"))
                textSize = 16f
                typeface = Typeface.DEFAULT_BOLD
                setPadding(24, 0, 0, 0)
                setOnClickListener { stopSelf() }
            },
        )
        card.addView(header)
        card.addView(
            TextView(this).apply {
                text = message
                setTextColor(Color.parseColor("#D6E4FF"))
                textSize = 12f
                setPadding(0, 4, 0, 0)
                messageView = this
            },
        )
        card.setOnClickListener {
            runCatching { startActivity(launcherIntent()) }
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 24
            y = 180
        }
        runCatching {
            manager.addView(card, params)
            overlayView = card
        }.onFailure { Log.e(TAG, "Could not add overlay", it) }
    }

    private fun removeOverlay() {
        val view = overlayView ?: return
        overlayView = null
        titleView = null
        messageView = null
        val manager = getSystemService(WINDOW_SERVICE) as? WindowManager ?: return
        runCatching { manager.removeView(view) }
            .onFailure { Log.w(TAG, "Could not remove overlay", it) }
    }
}
