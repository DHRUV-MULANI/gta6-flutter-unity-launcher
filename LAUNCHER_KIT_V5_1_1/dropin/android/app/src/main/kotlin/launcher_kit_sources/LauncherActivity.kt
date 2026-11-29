package __KOTLIN_PACKAGE__

import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode

class LauncherActivity : MainActivity() {
    override fun getInitialRoute(): String = "/launcher"

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent
}
