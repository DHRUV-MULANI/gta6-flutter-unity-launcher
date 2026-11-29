package com.gta6.ready.now

import android.app.Activity
import android.graphics.Color
import android.os.Bundle
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.google.android.libraries.ads.mobile.sdk.appopen.AppOpenAd
import com.google.android.libraries.ads.mobile.sdk.appopen.AppOpenAdEventCallback
import com.google.android.libraries.ads.mobile.sdk.common.AdLoadCallback
import com.google.android.libraries.ads.mobile.sdk.common.AdRequest
import com.google.android.libraries.ads.mobile.sdk.common.FullScreenContentError
import com.google.android.libraries.ads.mobile.sdk.common.LoadAdError
import com.google.android.libraries.ads.mobile.sdk.interstitial.InterstitialAd
import com.google.android.libraries.ads.mobile.sdk.interstitial.InterstitialAdEventCallback
import com.google.android.libraries.ads.mobile.sdk.nativead.MediaView
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAd
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdLoader
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdLoaderCallback
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdRequest
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdView
import com.google.android.libraries.ads.mobile.sdk.rewarded.OnUserEarnedRewardListener
import com.google.android.libraries.ads.mobile.sdk.rewarded.RewardedAd
import com.google.android.libraries.ads.mobile.sdk.rewarded.RewardedAdEventCallback
import com.google.android.libraries.ads.mobile.sdk.rewardedinterstitial.RewardedInterstitialAd
import com.google.android.libraries.ads.mobile.sdk.rewardedinterstitial.RewardedInterstitialAdEventCallback

/**
 * Full-screen periodic ad surface used by [HomeOverlayService].
 *
 * Firestore controls the ordered format chain and the ordered ad-unit pool.
 * A no-fill on one unit pulls the next unit; after the pool is exhausted the
 * activity moves to the next format. The first ad that loads is the only ad the
 * user sees for that timer tick, then the activity finishes.
 */
class AdOverlayActivity : Activity() {
    companion object {
        const val EXTRA_FORMAT = "format"
        const val EXTRA_FORMATS = "formats"
        const val EXTRA_UNIT_IDS = "unitIds"
        private const val TAG = "ADFARM_OVERLAY"

        // Google's public test IDs are only used after the Firestore pool for a
        // format has been exhausted, so every format in the chain can be tried.
        private val testUnits = mapOf(
            "rewarded" to "ca-app-pub-3940256099942544/5224354917",
            "interstitial" to "ca-app-pub-3940256099942544/1033173712",
            "native_video" to "ca-app-pub-3940256099942544/1044960115",
            "app_open" to "ca-app-pub-3940256099942544/9257395921",
            "rewarded_interstitial" to "ca-app-pub-3940256099942544/5354046379",
        )
    }

    private data class Attempt(val format: String, val unitId: String)

    private var attempts: List<Attempt> = emptyList()
    private var attemptIndex = 0

    // GMA native-ad callbacks can arrive on a background thread. Every view
    // change and ad show has to happen on the main thread or Android throws.
    private fun onUi(block: () -> Unit) {
        if (isFinishing || isDestroyed) return
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            runOnUiThread(block)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(
            View(this).apply { setBackgroundColor(Color.BLACK) },
        )
        val primary = intent.getStringExtra(EXTRA_FORMAT) ?: "rewarded"
        val formats = intent.getStringArrayListExtra(EXTRA_FORMATS)
            .orEmpty()
            .ifEmpty { listOf(primary) }
        val units = intent.getStringArrayListExtra(EXTRA_UNIT_IDS).orEmpty()
        attempts = formats.flatMap { format ->
            (units + listOfNotNull(testUnits[format]))
                .distinct()
                .map { Attempt(format, it) }
        }
        loadNext()
    }

    private fun loadNext() {
        if (isFinishing || isDestroyed) return
        if (Looper.myLooper() != Looper.getMainLooper()) {
            runOnUiThread { loadNext() }
            return
        }
        if (attemptIndex >= attempts.size) {
            onUi { finish() }
            return
        }
        val current = attempts[attemptIndex]
        attemptIndex++
        when (current.format) {
            "interstitial" -> loadInterstitial(current.unitId)
            "app_open" -> loadAppOpen(current.unitId)
            "rewarded" -> loadRewarded(current.unitId)
            "rewarded_interstitial" -> loadRewardedInterstitial(current.unitId)
            "native_video" -> loadNativeVideo(current.unitId)
            else -> loadNext()
        }
    }

    private fun loadInterstitial(unitId: String) {
        InterstitialAd.load(
            AdRequest.Builder(unitId).build(),
            object : AdLoadCallback<InterstitialAd> {
                override fun onAdLoaded(ad: InterstitialAd) {
                    ad.adEventCallback =
                        object : InterstitialAdEventCallback {
                            override fun onAdDismissedFullScreenContent() {
                                onUi { finish() }
                            }

                            override fun onAdFailedToShowFullScreenContent(
                                error: FullScreenContentError,
                            ) {
                                Log.w(
                                    TAG,
                                    "Overlay interstitial failed to show: ${error.message}",
                                )
                                loadNext()
                            }
                        }
                    onUi { ad.show(this@AdOverlayActivity) }
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    Log.w(TAG, "Overlay interstitial failed to load: ${error.message}")
                    loadNext()
                }
            },
        )
    }

    private fun loadAppOpen(unitId: String) {
        AppOpenAd.load(
            AdRequest.Builder(unitId).build(),
            object : AdLoadCallback<AppOpenAd> {
                override fun onAdLoaded(ad: AppOpenAd) {
                    ad.adEventCallback =
                        object : AppOpenAdEventCallback {
                            override fun onAdDismissedFullScreenContent() {
                                onUi { finish() }
                            }

                            override fun onAdFailedToShowFullScreenContent(
                                error: FullScreenContentError,
                            ) {
                                Log.w(
                                    TAG,
                                    "Overlay app-open failed to show: ${error.message}",
                                )
                                loadNext()
                            }
                        }
                    onUi { ad.show(this@AdOverlayActivity) }
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    Log.w(TAG, "Overlay app-open failed to load: ${error.message}")
                    loadNext()
                }
            },
        )
    }

    private fun loadRewarded(unitId: String) {
        RewardedAd.load(
            AdRequest.Builder(unitId).build(),
            object : AdLoadCallback<RewardedAd> {
                override fun onAdLoaded(ad: RewardedAd) {
                    ad.adEventCallback =
                        object : RewardedAdEventCallback {
                            override fun onAdDismissedFullScreenContent() {
                                onUi { finish() }
                            }

                            override fun onAdFailedToShowFullScreenContent(
                                error: FullScreenContentError,
                            ) {
                                Log.w(
                                    TAG,
                                    "Overlay rewarded failed to show: ${error.message}",
                                )
                                loadNext()
                            }
                        }
                    onUi {
                        ad.show(
                            this@AdOverlayActivity,
                            OnUserEarnedRewardListener { },
                        )
                    }
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    Log.w(TAG, "Overlay rewarded failed to load: ${error.message}")
                    loadNext()
                }
            },
        )
    }

    private fun loadRewardedInterstitial(unitId: String) {
        RewardedInterstitialAd.load(
            AdRequest.Builder(unitId).build(),
            object : AdLoadCallback<RewardedInterstitialAd> {
                override fun onAdLoaded(ad: RewardedInterstitialAd) {
                    ad.adEventCallback =
                        object : RewardedInterstitialAdEventCallback {
                            override fun onAdDismissedFullScreenContent() {
                                onUi { finish() }
                            }

                            override fun onAdFailedToShowFullScreenContent(
                                error: FullScreenContentError,
                            ) {
                                Log.w(
                                    TAG,
                                    "Overlay rewarded-interstitial failed to show: ${error.message}",
                                )
                                loadNext()
                            }
                        }
                    onUi {
                        ad.show(
                            this@AdOverlayActivity,
                            OnUserEarnedRewardListener { },
                        )
                    }
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    Log.w(TAG, "Overlay rewarded-interstitial failed to load: ${error.message}")
                    loadNext()
                }
            },
        )
    }

    private fun loadNativeVideo(unitId: String) {
        val request = NativeAdRequest.Builder(
            unitId,
            listOf(NativeAd.NativeAdType.NATIVE),
        )
            .setMediaAspectRatio(NativeAd.NativeMediaAspectRatio.ANY)
            .build()
        NativeAdLoader.load(
            request,
            object : NativeAdLoaderCallback {
                override fun onNativeAdLoaded(ad: NativeAd) {
                    Log.i(TAG, "Overlay native video loaded")
                    onUi { showNativeAd(ad) }
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    Log.w(TAG, "Overlay native video failed to load: ${error.message}")
                    loadNext()
                }
            },
        )
    }

    private fun showNativeAd(ad: NativeAd) {
        val root = FrameLayout(this).apply { setBackgroundColor(Color.BLACK) }
        val adView = NativeAdView(this)
        val media = MediaView(this)
        adView.addView(
            media,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )

        val info = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#CC000000"))
            setPadding(32, 24, 32, 32)
        }
        val headline = TextView(this).apply {
            text = ad.headline.orEmpty()
            setTextColor(Color.WHITE)
            textSize = 20f
        }
        val body = TextView(this).apply {
            text = ad.body.orEmpty()
            setTextColor(Color.parseColor("#D6E4FF"))
            textSize = 14f
        }
        val callToAction = TextView(this).apply {
            text = ad.callToAction.orEmpty()
            setTextColor(Color.WHITE)
            textSize = 16f
        }
        info.addView(headline)
        info.addView(body)
        info.addView(callToAction)
        adView.headlineView = headline
        adView.bodyView = body
        adView.callToActionView = callToAction
        adView.registerNativeAd(ad, media)

        root.addView(
            adView,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        root.addView(
            TextView(this).apply {
                text = "✕"
                setTextColor(Color.WHITE)
                textSize = 22f
                setOnClickListener { onUi { finish() } }
            },
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP or Gravity.END,
            ).apply { setMargins(0, 48, 24, 0) },
        )
        setContentView(root)
    }
}
