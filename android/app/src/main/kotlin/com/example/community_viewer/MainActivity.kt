package com.example.community_viewer

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val prefs = getSharedPreferences("community_viewer", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "community_viewer/platform").setMethodCallHandler { call, result ->
            when (call.method) {
                "readBoards" -> {
                    if (!prefs.contains("boards") && prefs.getBoolean("dc", false)) {
                        val legacy = "[{\"title\":\"블루 아카이브 갤러리\",\"url\":\"https://gall.dcinside.com/mgallery/board/lists/?id=projectmx\"}]"
                        if (!prefs.edit().putString("boards", legacy).commit()) {
                            result.error("storage", "Migration failed", null)
                            return@setMethodCallHandler
                        }
                    }
                    result.success(prefs.getString("boards", "[]"))
                }
                "writeBoards" -> {
                    val value = call.arguments as? String
                    if (value == null || value.length > 200000) result.error("invalid", "Invalid data", null)
                    else if (prefs.edit().putString("boards", value).commit()) result.success(null)
                    else result.error("storage", "Save failed", null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
