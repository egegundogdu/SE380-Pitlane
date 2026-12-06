package com.garaj.app.garaj

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "garaj/device_storage").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "privateDirectory" -> result.success(noBackupFilesDir.absolutePath)
                    "excludeFromBackup" -> result.success(null)
                    else -> result.notImplemented()
                }
            } catch (error: Exception) { result.error("STORAGE_ERROR", error.message, null) }
        }
    }
}
