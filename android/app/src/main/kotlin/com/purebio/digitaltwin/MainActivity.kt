package com.purebio.digitaltwin

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "purebio/health_connect",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openOrInstallHealthConnect" -> {
                    openOrInstallHealthConnect()
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun openOrInstallHealthConnect() {
        val packageManager = applicationContext.packageManager
        val launchPackages =
            listOf(
                "com.google.android.healthconnect.controller",
                "com.google.android.apps.healthdata",
            )

        for (packageName in launchPackages) {
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent != null) {
                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(launchIntent)
                return
            }
        }

        val playStoreIntent =
            Intent(Intent.ACTION_VIEW).apply {
                setPackage("com.android.vending")
                data =
                    Uri.parse(
                        "market://details?id=com.google.android.apps.healthdata&url=healthconnect%3A%2F%2Fonboarding",
                    )
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                putExtra("overlay", true)
                putExtra("callerId", packageName)
            }

        startActivity(playStoreIntent)
    }
}
