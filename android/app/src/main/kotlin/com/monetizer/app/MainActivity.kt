package com.monetizer.app

import android.content.pm.ApplicationInfo
import com.monetizer.app.sitewatch.SiteWatchPlugin
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    /** HR's site watch: the leave-the-punch-site alert, from punch-in to punch-out. */
    private var siteWatch: SiteWatchPlugin? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        // Store builds block screenshots and the recent-apps preview of financial
        // data. Debug builds allow them, so the store screenshots can be taken.
        val debuggable = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (!debuggable) {
            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        siteWatch = SiteWatchPlugin(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        siteWatch?.let { it.onPermissionResult(requestCode) || it.onBackgroundResult(requestCode) }
    }
}
