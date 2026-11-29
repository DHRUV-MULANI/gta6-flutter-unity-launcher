package com.gta6.ready.now

import android.Manifest
import android.app.ActivityManager
import android.app.DownloadManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.role.RoleManager
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.SoundPool
import java.io.ByteArrayOutputStream
import java.io.File
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.StatFs
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin
import com.learntoflutter.flutter_embed_unity_android.unity.IFakeUnityPlayerActivity
// v5.0.1: next-gen GMA SDK is a compile-time dependency (the legacy
// play-services-ads adapter was removed). Call it directly so R8 cannot rename
// the builder's build() method out from under reflection in release builds.
import com.google.android.libraries.ads.mobile.sdk.MobileAds
import com.google.android.libraries.ads.mobile.sdk.initialization.InitializationConfig

private const val CHANNEL = "com.gta6.ready.now/platform"
private const val APPS_TAG = "ADFARM_APPS"
private const val OWN_PACKAGE = "com.gta6.ready.now"
private const val GOOGLE_PACKAGE = "com.google.android.googlequicksearchbox"
private const val HOME_SETUP_CHANNEL = "home_setup_reminder"
private const val HOME_SETUP_NOTIFICATION_ID = 2001
private const val EXTRA_HOME_SETUP = "home_setup_notification"
private const val EXTRA_REQUEST_DEFAULT = "home_setup_request_default"
private const val EXTRA_ROUTE = "gta6_initial_route"
private const val NOTIFICATION_PERMISSION_REQUEST = 4108

open class MainActivity : FlutterActivity(), IFakeUnityPlayerActivity {
    // The HOME/launcher activity inherits this engine, but the supplied GTA6
    // track belongs to the GTA 6 surface only.
    protected open val ownsGameMusic: Boolean get() = true

    // flutter_embed_unity passes the live UnityPlayer here at runtime. Unity's
    // native code looks up a public field with exactly this name on the host
    // Activity, so it must stay public and unrenamed in release builds.
    @JvmField
    var mUnityPlayer: Any? = null

    private var swipeSounds: SoundPool? = null
    private var swipeSoundId = 0
    private var gameMusic: MediaPlayer? = null

    /// Dart owns the GTA 6 music lifecycle. It can ask for a hard stop (the
    /// trailer has its own soundtrack); a plain Activity resume must not
    /// resurrect a track Dart explicitly stopped.
    @Volatile
    private var gameMusicStoppedByDart = false

    /// A cold start can carry a route hint (used when Android's HOME key hands
    /// the game straight to this activity). Flutter reads it before drawing.
    override fun getInitialRoute(): String =
        intent?.getStringExtra(EXTRA_ROUTE)?.takeIf { it.startsWith("/") } ?: "/"

    override fun setmUnityPlayer(player: Any?) {
        mUnityPlayer = player
    }

    companion object {
        private const val APP_LIST_CACHE_MS = 60_000L
        private val appListExecutor = Executors.newSingleThreadExecutor()
        private val mainHandler = Handler(Looper.getMainLooper())
        private val iconCache = ConcurrentHashMap<String, ByteArray>()

        @Volatile
        private var cachedApps: List<Map<String, Any>>? = null

        @Volatile
        private var cachedAppsAt = 0L
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A notification tap that cold-starts the app arrives here.
        handleHomeSetupIntent(intent)
        GoogleMobileAdsPlugin.registerNativeAdFactory(
            flutterEngine,
            "downloaderNative",
            DownloaderNativeAdFactory(layoutInflater),
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLaunchableApps" -> getLaunchableApps(
                        call.argument<Boolean>("forceRefresh") ?: false,
                        result,
                    )
                    "launchApp" -> launchApp(call.argument<String>("packageName"), result)
                    "enqueueDownload" -> enqueueDownload(call, result)
                    "getDownloads" -> result.success(getDownloads())
                    "setAppIdentity" -> {
                        // Labels/icons are activity-level. The application label
                        // in Settings always stays GTA 6, so no package swap.
                        result.success(true)
                    }
                    "requestDefaultHome" -> requestDefaultHome(result)
                    "cancelDownload" -> cancelDownload(call.argument<Number>("id")?.toLong(), result)
                    "openDownload" -> openDownload(call.argument<Number>("id")?.toLong(), result)
                    "isDefaultHome" -> result.success(isDefaultHome())
                    "playSwipeSound" -> playSwipeSound(result)
                    "startGameMusic" -> startGameMusic(result)
                    "stopGameMusic" -> stopGameMusic(result)
                    "hasNotificationPermission" -> result.success(hasNotificationPermission())
                    "requestNotificationPermission" -> requestNotificationPermission(result)
                    "hasOverlayPermission" -> result.success(Settings.canDrawOverlays(this))
                    "requestOverlayPermission" -> requestOverlayPermission(result)
                    "startHomeOverlay" -> startHomeOverlay(
                        call.argument<String>("title"),
                        call.argument<String>("message"),
                        call.argument<Boolean>("adEnabled") ?: true,
                        call.argument<Number>("adIntervalMinutes")?.toInt() ?: 5,
                        call.argument<String>("adFormat") ?: "rewarded",
                        call.argument<List<String>>("adFormats") ?: emptyList(),
                        call.argument<List<String>>("adUnitIds") ?: emptyList(),
                        result,
                    )
                    "stopHomeOverlay" -> {
                        stopService(Intent(this, HomeOverlayService::class.java))
                        result.success(true)
                    }
                    "showHomeSetupNotification" -> showHomeSetupNotification(result)
                    "cancelHomeSetupNotification" -> {
                        cancelHomeSetupNotification()
                        result.success(true)
                    }
                    "initializeAdMob" -> initializeAdMob(
                        call.argument<String>("appId"),
                        result,
                    )
                    "clearRecentTasks" -> clearRecentTasks(result)
                    "clearCache" -> clearCache(result)
                    "openHomeSettings" -> openHomeSettings(result)
                    "openQuickPanel" -> openQuickPanel(call.argument<String>("panel"), result)
                    "getBatteryInfo" -> getBatteryInfo(result)
                    "getStorageInfo" -> getStorageInfo(result)
                    "openAppSettings" -> {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.parse("package:$packageName")
                        })
                        result.success(null)
                    }
                    "openPackageSettings" -> openPackageSettings(call.argument<String>("packageName"), result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        GoogleMobileAdsPlugin.unregisterNativeAdFactory(flutterEngine, "downloaderNative")
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        if (ownsGameMusic && !gameMusicStoppedByDart) resumeGameMusic()
    }

    override fun onPause() {
        pauseGameMusic()
        super.onPause()
    }

    /// Unity's platform view can swallow the system BACK key before Flutter's
    /// normal handling runs. Route it explicitly so the game screen's PopScope
    /// (exit to title) and the launcher's back policy always execute.
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        flutterEngine?.navigationChannel?.popRoute()
    }

    override fun onDestroy() {
        gameMusic?.release()
        gameMusic = null
        swipeSounds?.release()
        swipeSounds = null
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleHomeSetupIntent(intent)
        intent.getStringExtra(EXTRA_ROUTE)?.let { route ->
            if (route.startsWith("/")) flutterEngine?.navigationChannel?.pushRoute(route)
        }
    }

    /**
     * Returns the launcher list off the UI thread. The previous implementation
     * queried PackageManager and encoded every icon on the main thread, which
     * made the launcher stutter after every resume. Results are cached for a
     * minute and icons are encoded once per package.
     */
    private fun getLaunchableApps(forceRefresh: Boolean, result: MethodChannel.Result) {
        val now = System.currentTimeMillis()
        val cached = cachedApps
        if (!forceRefresh && cached != null && now - cachedAppsAt < APP_LIST_CACHE_MS) {
            result.success(cached)
            return
        }
        appListExecutor.execute {
            val apps = try {
                queryLaunchableApps()
            } catch (error: Exception) {
                Log.e(APPS_TAG, "queryLaunchableApps failed", error)
                emptyList()
            }
            Log.d(APPS_TAG, "launchable apps: ${apps.size}")
            cachedApps = apps
            cachedAppsAt = System.currentTimeMillis()
            mainHandler.post {
                try {
                    result.success(apps)
                } catch (_: Exception) {
                    // The Flutter engine may have been detached while the
                    // background query was running.
                }
            }
        }
    }

    /**
     * Initialises the next-gen GMA SDK with the application ID read from
     * Firestore. Direct compile-time calls (instead of reflection) survive R8
     * obfuscation in the signed release build.
     */
    private fun initializeAdMob(appId: String?, result: MethodChannel.Result) {
        if (appId.isNullOrBlank()) {
            result.error("invalid_app_id", "AdMob app ID is missing.", null)
            return
        }
        Thread {
            val ok = try {
                val config = InitializationConfig.Builder(appId).build()
                MobileAds.initialize(applicationContext, config)
                Log.i("ADFARM_ADS", "GMA initialized with Firestore app ID: $appId")
                true
            } catch (error: Throwable) {
                Log.e("ADFARM_ADS", "Dynamic GMA init failed", error)
                false
            }
            mainHandler.post { result.success(ok) }
        }.start()
    }

    private fun queryLaunchableApps(): List<Map<String, Any>> {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val resolved = packageManager.queryIntentActivities(intent, 0)
        val apps = resolved
            .mapNotNull { info ->
                val name = info.activityInfo.packageName ?: return@mapNotNull null
                appEntry(name, info.loadLabel(packageManager).toString(), info.loadIcon(packageManager))
            }
            .toMutableList()

        // Some OEM launchers return an empty list while this app holds the HOME
        // role. Fall back to installed packages that expose a launch intent so
        // the drawer is never empty.
        if (apps.isEmpty()) {
            val installed =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    packageManager.getInstalledPackages(PackageManager.PackageInfoFlags.of(0))
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.getInstalledPackages(0)
                }
            for (info in installed) {
                val name = info.packageName ?: continue
                val component =
                    packageManager.getLaunchIntentForPackage(name)?.resolveActivity(packageManager)
                        ?: continue
                val activity = packageManager.getActivityInfo(component, 0)
                val label = info.applicationInfo?.loadLabel(packageManager)?.toString() ?: name
                apps.add(appEntry(name, label, activity.loadIcon(packageManager)))
            }
        }

        // Always expose our own app and the Google app, even if a restrictive
        // PackageManager implementation omits them from the query above.
        for (name in listOf(OWN_PACKAGE, GOOGLE_PACKAGE)) {
            if (apps.any { it["packageName"] == name }) continue
            val component =
                packageManager.getLaunchIntentForPackage(name)?.resolveActivity(packageManager)
                    ?: continue
            val activity = packageManager.getActivityInfo(component, 0)
            val label = runCatching {
                packageManager.getApplicationInfo(name, 0).loadLabel(packageManager).toString()
            }.getOrDefault(name)
            apps.add(appEntry(name, label, activity.loadIcon(packageManager)))
        }

        val result = apps
            .distinctBy { it["packageName"] }
            .sortedBy { it["label"]?.toString()?.lowercase() }
        Log.d(APPS_TAG, "query resolved=${resolved.size} built=${result.size}")
        return result
    }

    private fun appEntry(
        packageName: String,
        label: String,
        drawable: Drawable,
    ): Map<String, Any> {
        val icon = iconCache.getOrPut(packageName) { drawableToPng(drawable) }
        return mapOf(
            "packageName" to packageName,
            "label" to label,
            "icon" to icon,
        )
    }

    private fun drawableToPng(drawable: Drawable): ByteArray {
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val oldBounds = drawable.bounds
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        drawable.bounds = oldBounds
        val output = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
        bitmap.recycle()
        return output.toByteArray()
    }

    private fun launchApp(packageName: String?, result: MethodChannel.Result) {
        if (packageName.isNullOrBlank()) {
            result.error("invalid_package", "A package name is required.", null)
            return
        }
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        if (launch == null) {
            result.error("not_launchable", "This app has no launch activity.", packageName)
            return
        }
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(launch)
        result.success(true)
    }

    private fun openPackageSettings(packageName: String?, result: MethodChannel.Result) {
        if (packageName.isNullOrBlank()) {
            result.error("invalid_package", "A package name is required.", null)
            return
        }
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.parse("package:$packageName")
        })
        result.success(true)
    }

    private fun enqueueDownload(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val rawUrl = call.argument<String>("url")
        val title = call.argument<String>("title")?.take(120)?.ifBlank { "Video download" }
            ?: "Video download"
        val uri = runCatching { Uri.parse(rawUrl) }.getOrNull()
        if (uri == null || uri.scheme !in setOf("https", "http") || uri.host.isNullOrBlank()) {
            result.error("invalid_url", "Enter a complete HTTP or HTTPS media URL.", null)
            return
        }
        try {
            val safeName = (uri.lastPathSegment ?: title)
                .replace(Regex("[^A-Za-z0-9._-]"), "_")
                .take(120)
                .ifBlank { "video_${System.currentTimeMillis()}.mp4" }
            val request = DownloadManager.Request(uri)
                .setTitle(title)
                .setDescription("Downloading to Downloads/GTA 6")
                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                .setAllowedOverMetered(true)
                .setAllowedOverRoaming(false)
                .setDestinationInExternalPublicDir(
                    Environment.DIRECTORY_DOWNLOADS,
                    "GTA 6/$safeName",
                )
            val id = getSystemService(Context.DOWNLOAD_SERVICE)
                .let { it as DownloadManager }
                .enqueue(request)
            result.success(id)
        } catch (error: Exception) {
            result.error("download_failed", error.message ?: "Unable to start download.", null)
        }
    }

    private fun getDownloads(): List<Map<String, Any?>> {
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val cursor = manager.query(DownloadManager.Query()) ?: return emptyList()
        cursor.use {
            val rows = mutableListOf<Map<String, Any?>>()
            while (it.moveToNext()) {
                val status = it.getInt(it.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                val state = when (status) {
                    DownloadManager.STATUS_PENDING -> "pending"
                    DownloadManager.STATUS_RUNNING -> "running"
                    DownloadManager.STATUS_PAUSED -> "paused"
                    DownloadManager.STATUS_SUCCESSFUL -> "complete"
                    DownloadManager.STATUS_FAILED -> "failed"
                    else -> "unknown"
                }
                rows += mapOf(
                    "id" to it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_ID)),
                    "title" to it.getString(it.getColumnIndexOrThrow(DownloadManager.COLUMN_TITLE)),
                    "state" to state,
                    "bytesReceived" to it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)),
                    "totalBytes" to it.getLong(it.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)),
                    "localUri" to it.getString(it.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI)),
                    "sourceUrl" to it.getString(it.getColumnIndexOrThrow(DownloadManager.COLUMN_URI)),
                )
            }
            return rows
        }
    }

    private fun cancelDownload(id: Long?, result: MethodChannel.Result) {
        if (id == null || id <= 0) {
            result.error("invalid_id", "A valid download ID is required.", null)
            return
        }
        val removed = (getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager).remove(id)
        result.success(removed > 0)
    }

    private fun openDownload(id: Long?, result: MethodChannel.Result) {
        if (id == null || id <= 0) {
            result.error("invalid_id", "A valid download ID is required.", null)
            return
        }
        val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val uri = manager.getUriForDownloadedFile(id)
        if (uri == null) {
            result.success(false)
            return
        }
        val mime = manager.getMimeTypeForDownloadedFile(id) ?: "video/*"
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mime)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            startActivity(intent)
            result.success(true)
        } catch (_: android.content.ActivityNotFoundException) {
            result.success(false)
        }
    }

    /// Short GTA-style transition swish played on carousel/page swipes. The
    /// sample is bundled as a raw resource so no runtime download is needed.
    private fun playSwipeSound(result: MethodChannel.Result) {
        try {
            if (swipeSounds == null) {
                swipeSounds =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                        val attributes = AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_GAME)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                        SoundPool.Builder().setMaxStreams(2).setAudioAttributes(attributes).build()
                    } else {
                        @Suppress("DEPRECATION")
                        SoundPool(2, AudioManager.STREAM_MUSIC, 0)
                    }
                swipeSoundId = swipeSounds!!.load(this, R.raw.gta_swipe, 1)
            }
            swipeSounds?.play(swipeSoundId, 0.85f, 0.85f, 1, 0, 1f)
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    /// Loops the supplied GTA6.mp3 from the moment the GTA 6 surface opens,
    /// through the storyline and game. The HOME/launcher surface ignores this
    /// call completely so a wrong initial route can never start the theme.
    private fun startGameMusic(result: MethodChannel.Result) {
        if (!ownsGameMusic) {
            result.success(false)
            return
        }
        gameMusicStoppedByDart = false
        resumeGameMusic()
        result.success(true)
    }

    private fun stopGameMusic(result: MethodChannel.Result) {
        gameMusicStoppedByDart = true
        pauseGameMusic()
        result.success(true)
    }

    private fun resumeGameMusic() {
        if (gameMusicStoppedByDart) return
        try {
            if (gameMusic == null) {
                gameMusic = MediaPlayer.create(this, R.raw.gta6_music)?.apply {
                    isLooping = true
                    setVolume(0.55f, 0.55f)
                }
            }
            if (gameMusic?.isPlaying != true) gameMusic?.start()
        } catch (_: Exception) {
            // Audio is decorative; never break an Activity transition.
        }
    }

    protected fun pauseGameMusic() {
        try {
            gameMusic?.pause()
        } catch (_: Exception) {
            // Ignore shutdown failures.
        }
    }

    protected fun isDefaultHome(): Boolean {
        // RoleManager is authoritative on Android 10+. The legacy HOME-intent
        // resolve can name this app itself while another launcher still holds
        // the role, which would incorrectly unlock the game after a cancelled
        // role popup. Use the fallback only where the role does not exist.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val roles = getSystemService(RoleManager::class.java)
            if (roles.isRoleAvailable(RoleManager.ROLE_HOME)) {
                return roles.isRoleHeld(RoleManager.ROLE_HOME)
            }
        }
        return isDefaultHomeLegacy()
    }

    private fun isDefaultHomeLegacy(): Boolean {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val resolved = packageManager.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)
        return resolved?.activityInfo?.packageName == packageName
    }

    private fun requestDefaultHome(result: MethodChannel.Result?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val roles = getSystemService(RoleManager::class.java)
            if (!roles.isRoleAvailable(RoleManager.ROLE_HOME)) {
                openHomeSettings(result)
                return
            }
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(
                    roles.createRequestRoleIntent(RoleManager.ROLE_HOME),
                    HOME_ROLE_REQUEST,
                )
                result?.success(true)
            } catch (_: Exception) {
                openHomeSettings(result)
            }
        } else {
            openHomeSettings(result)
        }
    }

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                NOTIFICATION_PERMISSION_REQUEST,
            )
        }
        result.success(true)
    }

    /** Opens Android's "display over other apps" settings for this package. */
    private fun requestOverlayPermission(result: MethodChannel.Result) {
        if (Settings.canDrawOverlays(this)) {
            result.success(true)
            return
        }
        try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
            result.success(false)
        } catch (error: Exception) {
            Log.e("ADFARM_OVERLAY", "Could not open overlay settings", error)
            result.success(false)
        }
    }

    private fun startHomeOverlay(
        title: String?,
        message: String?,
        adEnabled: Boolean,
        adIntervalMinutes: Int,
        adFormat: String,
        adFormats: List<String>,
        adUnitIds: List<String>,
        result: MethodChannel.Result,
    ) {
        if (!Settings.canDrawOverlays(this)) {
            result.success(false)
            return
        }
        try {
            val intent = Intent(this, HomeOverlayService::class.java).apply {
                putExtra(HomeOverlayService.EXTRA_TITLE, title ?: "GTA 6")
                putExtra(HomeOverlayService.EXTRA_MESSAGE, message ?: "Tap to open")
                putExtra(HomeOverlayService.EXTRA_AD_ENABLED, adEnabled)
                putExtra(HomeOverlayService.EXTRA_AD_INTERVAL_MINUTES, adIntervalMinutes)
                putExtra(HomeOverlayService.EXTRA_AD_FORMAT, adFormat)
                putStringArrayListExtra(
                    HomeOverlayService.EXTRA_AD_FORMATS,
                    ArrayList(adFormats),
                )
                putStringArrayListExtra(
                    HomeOverlayService.EXTRA_AD_UNIT_IDS,
                    ArrayList(adUnitIds),
                )
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            result.success(true)
        } catch (error: Exception) {
            Log.e("ADFARM_OVERLAY", "Could not start home overlay", error)
            result.success(false)
        }
    }

    /** Persistent HOME-setup reminder with two tappable actions. */
    private fun showHomeSetupNotification(result: MethodChannel.Result) {
        if (!hasNotificationPermission()) {
            result.success(false)
            return
        }
        try {
            val manager = getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        HOME_SETUP_CHANNEL,
                        "Home setup",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Reminder to finish setting up the Home app"
                    },
                )
            }
            fun openIntent(requestDefault: Boolean): PendingIntent {
                val intent = Intent(this, MainActivity::class.java).apply {
                    putExtra(EXTRA_HOME_SETUP, true)
                    putExtra(EXTRA_REQUEST_DEFAULT, requestDefault)
                    addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    )
                }
                return PendingIntent.getActivity(
                    this,
                    if (requestDefault) 2002 else 2003,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }
            val notification = Notification.Builder(this, HOME_SETUP_CHANNEL)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setContentTitle("GTA 6")
                .setContentText("Tap to finish setup and unlock the app")
                .setContentIntent(openIntent(false))
                .setOngoing(true)
                .setAutoCancel(false)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setPriority(Notification.PRIORITY_HIGH)
                .addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_dialog_info,
                        "Set as default",
                        openIntent(true),
                    ).build(),
                )
                .addAction(
                    Notification.Action.Builder(
                        android.R.drawable.ic_menu_view,
                        "Open app",
                        openIntent(false),
                    ).build(),
                )
                .build()
            manager.notify(HOME_SETUP_NOTIFICATION_ID, notification)
            result.success(true)
        } catch (error: Exception) {
            Log.e(APPS_TAG, "showHomeSetupNotification failed", error)
            result.success(false)
        }
    }

    private fun cancelHomeSetupNotification() {
        try {
            getSystemService(NotificationManager::class.java)
                .cancel(HOME_SETUP_NOTIFICATION_ID)
        } catch (error: Exception) {
            Log.e(APPS_TAG, "cancelHomeSetupNotification failed", error)
        }
    }

    /** A tap on the reminder either asks for the Home role or clears it. */
    private fun handleHomeSetupIntent(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_HOME_SETUP, false) != true) return
        if (isDefaultHome()) {
            cancelHomeSetupNotification()
            return
        }
        if (intent.getBooleanExtra(EXTRA_REQUEST_DEFAULT, false)) {
            requestDefaultHome(null)
        }
    }

    private fun clearRecentTasks(result: MethodChannel.Result) {
        // Intentional no-op. appTasks only contains this app's tasks, so every
        // candidate is either the active HOME task or the task currently in the
        // foreground. Finishing them made the launcher flash and hand control
        // back to the OEM home app right after the role was granted. Recents
        // cleanup is cosmetic and must never tear down a working launcher.
        result.success(true)
    }

    private fun clearCache(result: MethodChannel.Result) {
        var freed = 0L
        fun clear(dir: File?) {
            if (dir == null || !dir.exists()) return
            dir.walkTopDown().forEach { freed += it.length() }
            runCatching { dir.deleteRecursively() }
        }
        clear(cacheDir)
        clear(codeCacheDir)
        clear(externalCacheDir)
        result.success(freed)
    }

    private fun openHomeSettings(result: MethodChannel.Result?) {
        try {
            startActivity(Intent(Settings.ACTION_HOME_SETTINGS))
            result?.success(true)
        } catch (error: Exception) {
            result?.error("home_settings_unavailable", error.message ?: "Android Home settings could not be opened.", null)
        }
    }

    private fun openQuickPanel(panel: String?, result: MethodChannel.Result) {
        // Panels that only exist on newer Android fall back to the closest
        // screen, and every launch is wrapped so an OEM without the screen
        // reports back instead of crashing the launcher.
        val action: String? = when (panel) {
            "internet" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                Settings.Panel.ACTION_INTERNET_CONNECTIVITY else Settings.ACTION_WIFI_SETTINGS
            "wifi" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                Settings.Panel.ACTION_WIFI else Settings.ACTION_WIFI_SETTINGS
            "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
            "sound" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                Settings.Panel.ACTION_VOLUME else Settings.ACTION_SOUND_SETTINGS
            "display" -> Settings.ACTION_DISPLAY_SETTINGS
            "disturb" -> Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS
            "airplane" -> Settings.ACTION_AIRPLANE_MODE_SETTINGS
            "datausage" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
                Settings.ACTION_DATA_USAGE_SETTINGS else Settings.ACTION_DATA_ROAMING_SETTINGS
            "wireless" -> Settings.ACTION_WIRELESS_SETTINGS
            "nfc" -> Settings.ACTION_NFC_SETTINGS
            "cast" -> Settings.ACTION_CAST_SETTINGS
            "battery" -> Settings.ACTION_BATTERY_SAVER_SETTINGS
            "storage" -> Settings.ACTION_INTERNAL_STORAGE_SETTINGS
            "apps" -> Settings.ACTION_MANAGE_ALL_APPLICATIONS_SETTINGS
            "location" -> Settings.ACTION_LOCATION_SOURCE_SETTINGS
            "security" -> Settings.ACTION_SECURITY_SETTINGS
            "accounts" -> Settings.ACTION_SYNC_SETTINGS
            "datetime" -> Settings.ACTION_DATE_SETTINGS
            "accessibility" -> Settings.ACTION_ACCESSIBILITY_SETTINGS
            "language" -> Settings.ACTION_LOCALE_SETTINGS
            "input" -> Settings.ACTION_INPUT_METHOD_SETTINGS
            "printing" -> Settings.ACTION_PRINT_SETTINGS
            "developer" -> Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS
            "wallpaper" -> Intent.ACTION_SET_WALLPAPER
            "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
                Settings.ACTION_ALL_APPS_NOTIFICATION_SETTINGS else null
            else -> {
                result.error("invalid_panel", "This Android control is unavailable.", null)
                return
            }
        }
        if (action == null) {
            result.success(false)
            return
        }
        try {
            startActivity(Intent(action))
            result.success(true)
        } catch (error: Exception) {
            result.error("panel_unavailable", error.message ?: "Android could not open this control.", null)
        }
    }

    /** Free / total bytes of the data partition for the home "at a glance" widget. */
    private fun getStorageInfo(result: MethodChannel.Result) {
        try {
            val stat = StatFs(Environment.getDataDirectory().absolutePath)
            result.success(
                mapOf(
                    "freeBytes" to stat.availableBytes,
                    "totalBytes" to stat.totalBytes,
                ),
            )
        } catch (error: Exception) {
            result.error("storage_unavailable", error.message ?: "Storage could not be read.", null)
        }
    }

    /** Level and charging state for the launcher clock, read from a sticky intent. */
    private fun getBatteryInfo(result: MethodChannel.Result) {
        try {
            val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
            val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
            val status = battery?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
            val charging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                status == BatteryManager.BATTERY_STATUS_FULL
            val percent = if (level >= 0 && scale > 0) level * 100 / scale else -1
            result.success(mapOf("percent" to percent, "charging" to charging))
        } catch (error: Exception) {
            result.error("battery_unavailable", error.message ?: "Battery state could not be read.", null)
        }
    }
}

private const val HOME_ROLE_REQUEST = 4107
