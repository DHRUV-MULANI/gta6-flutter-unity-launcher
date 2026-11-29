package com.gta6.ready.now

import android.content.Intent
import android.content.pm.ActivityInfo
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode

class LauncherActivity : MainActivity() {
    override val ownsGameMusic: Boolean get() = false

    /// A HOME button press always shows the real launcher surface with the
    /// device wallpaper. The game path is reached from the title/cinematic
    /// hand-off, not by hijacking the Home key.
    override fun getInitialRoute(): String = "/launcher"

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent

    /// Lock the launcher to portrait. Some OEM home tasks inherit the last
    /// game rotation; enforcing it here keeps the home surface stable.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT)
        // Never inherit a running GTA 6 theme from the game task.
        pauseGameMusic()
    }

    override fun onResume() {
        super.onResume()
        setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT)
        // The launcher surface is silent even if it is brought back from an
        // existing translucent task.
        pauseGameMusic()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT)
        if (isHomePress(intent)) flutterEngine?.navigationChannel?.pushRoute("/launcher")
    }

    private fun isHomePress(source: Intent?): Boolean =
        source?.hasCategory(Intent.CATEGORY_HOME) == true && isDefaultHome()
}
