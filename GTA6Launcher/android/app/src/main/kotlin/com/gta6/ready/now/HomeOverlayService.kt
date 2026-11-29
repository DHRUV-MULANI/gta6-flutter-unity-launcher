package com.gta6.ready.now

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log

/**
 * Headless foreground service that owns the periodic full-screen ad timer.
 *
 * The old floating "AD · GTA 6 · tap for offer" card is gone. The service stays
 * in the foreground (with a quiet notification) so Android still lets the ad
 * activity open while the launcher is in the background. The timer stops as
 * soon as the game path takes over.
 */
class HomeOverlayService : Service() {
    companion object {
        private const val TAG = "ADFARM_OVERLAY"
        private const val CHANNEL_ID = "home_overlay"
        private const val NOTIFICATION_ID = 2002
        const val EXTRA_TITLE = "title"
        const val EXTRA_MESSAGE = "message"
        const val EXTRA_AD_ENABLED = "adEnabled"
        const val EXTRA_AD_INTERVAL_MINUTES = "adIntervalMinutes"
        const val EXTRA_AD_FORMAT = "adFormat"
        const val EXTRA_AD_FORMATS = "adFormats"
        const val EXTRA_AD_UNIT_IDS = "adUnitIds"
    }

    private val adHandler = Handler(Looper.getMainLooper())
    private var adRunnable: Runnable? = null
    private var adEnabled = true
    private var adIntervalMinutes = 5
    private var adFormat = "rewarded"
    private var adFormats: List<String> = listOf("rewarded")
    private var adUnitIds: List<String> = emptyList()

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
        // Enter foreground first so permission changes between the Dart check
        // and this start never trip Android 8+'s foreground-service timeout.
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "GTA 6"
        val message = intent?.getStringExtra(EXTRA_MESSAGE) ?: "Tap to open"
        adEnabled = intent?.getBooleanExtra(EXTRA_AD_ENABLED, true) ?: true
        adIntervalMinutes = intent?.getIntExtra(EXTRA_AD_INTERVAL_MINUTES, 5) ?: 5
        adFormat = intent?.getStringExtra(EXTRA_AD_FORMAT) ?: "rewarded"
        adFormats = intent?.getStringArrayListExtra(EXTRA_AD_FORMATS)
            .orEmpty()
            .ifEmpty { listOf(adFormat) }
        adUnitIds = intent?.getStringArrayListExtra(EXTRA_AD_UNIT_IDS).orEmpty()
        startForeground(NOTIFICATION_ID, buildNotification(title, message))
        if (!Settings.canDrawOverlays(this)) {
            Log.w(TAG, "Overlay permission is not granted; stopping service")
            stopAdTimer()
            stopSelf()
            return START_NOT_STICKY
        }
        scheduleAdTimer()
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun scheduleAdTimer() {
        stopAdTimer()
        val minutes = if (adIntervalMinutes < 1) 1 else adIntervalMinutes
        if (!adEnabled || adUnitIds.isEmpty()) return
        val runnable = object : Runnable {
            override fun run() {
                if (!Settings.canDrawOverlays(this@HomeOverlayService)) {
                    stopSelf()
                    return
                }
                showOverlayAd()
                adHandler.postDelayed(this, minutes * 60_000L)
            }
        }
        adRunnable = runnable
        adHandler.postDelayed(runnable, minutes * 60_000L)
    }

    private fun stopAdTimer() {
        val runnable = adRunnable ?: return
        adHandler.removeCallbacks(runnable)
        adRunnable = null
    }

    private fun showOverlayAd() {
        if (adUnitIds.isEmpty()) return
        val intent = Intent(this, AdOverlayActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
            putExtra(AdOverlayActivity.EXTRA_FORMAT, adFormat)
            putStringArrayListExtra(
                AdOverlayActivity.EXTRA_FORMATS,
                ArrayList(adFormats),
            )
            putStringArrayListExtra(
                AdOverlayActivity.EXTRA_UNIT_IDS,
                ArrayList(adUnitIds),
            )
        }
        runCatching { startActivity(intent) }
            .onFailure { Log.w(TAG, "Could not start overlay ad activity", it) }
    }

    override fun onDestroy() {
        stopAdTimer()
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
                description = "Keeps the periodic launcher ad timer alive"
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
}
