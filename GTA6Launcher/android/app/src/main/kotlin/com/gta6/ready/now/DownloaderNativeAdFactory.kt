package com.gta6.ready.now

import android.view.LayoutInflater
import android.view.View
import android.widget.ImageView
import android.widget.TextView
// v5.0.1: next-gen GMA SDK moved native ad classes out of com.google.android.gms.
import com.google.android.libraries.ads.mobile.sdk.nativead.MediaView
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAd
import com.google.android.libraries.ads.mobile.sdk.nativead.NativeAdView
import io.flutter.plugins.googlemobileads.NativeAdFactory
import com.gta6.ready.now.R

class DownloaderNativeAdFactory(
    private val inflater: LayoutInflater,
) : NativeAdFactory {
    override fun createNativeAd(
        nativeAd: NativeAd,
        customOptions: Map<String, Any>?,
    ): NativeAdView {
        val view = inflater.inflate(R.layout.downloader_native_ad, null) as NativeAdView
        val headline = view.findViewById<TextView>(R.id.ad_headline)
        val body = view.findViewById<TextView>(R.id.ad_body)
        val callToAction = view.findViewById<TextView>(R.id.ad_call_to_action)
        val icon = view.findViewById<ImageView>(R.id.ad_app_icon)
        val media = view.findViewById<MediaView>(R.id.ad_media)

        // Next-gen exposes these as setters on NativeAdView (not public fields).
        view.headlineView = headline
        view.bodyView = body
        view.callToActionView = callToAction
        view.iconView = icon

        headline.text = nativeAd.headline
        body.text = nativeAd.body.orEmpty()
        body.visibility = if (nativeAd.body.isNullOrBlank()) View.GONE else View.VISIBLE
        callToAction.text = nativeAd.callToAction.orEmpty()
        callToAction.visibility =
            if (nativeAd.callToAction.isNullOrBlank()) View.GONE else View.VISIBLE
        val drawable = nativeAd.icon?.drawable
        icon.setImageDrawable(drawable)
        icon.visibility = if (drawable == null) View.GONE else View.VISIBLE
        media.mediaContent = nativeAd.mediaContent
        view.registerNativeAd(nativeAd, media)
        return view
    }
}
