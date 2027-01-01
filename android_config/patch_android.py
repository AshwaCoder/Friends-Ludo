import os
import shutil

MANIFEST = "android/app/src/main/AndroidManifest.xml"
MAIN_ACTIVITY = "android/app/src/main/kotlin/com/friendsludo/app/MainActivity.kt"
PLUGIN_SRC = "android_config/VoiceChatPlugin.kt"
PLUGIN_DST = "android/app/src/main/kotlin/com/friendsludo/app/VoiceChatPlugin.kt"

# 1. Copy VoiceChatPlugin.kt
os.makedirs(os.path.dirname(PLUGIN_DST), exist_ok=True)
shutil.copy2(PLUGIN_SRC, PLUGIN_DST)

# 2. Patch AndroidManifest.xml with network + mic permissions + cleartext LAN WS
with open(MANIFEST, "r", encoding="utf-8") as f:
    text = f.read()

perms = (
    '    <uses-permission android:name="android.permission.INTERNET"/>\n'
    '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>\n'
    '    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>\n'
    '    <uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE"/>\n'
    '    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n'
    '    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>\n'
)
if "android.permission.RECORD_AUDIO" not in text:
    text = text.replace("<application", perms + "    <application", 1)

if 'android:usesCleartextTraffic="true"' not in text:
    text = text.replace(
        "<application",
        '<application\n        android:usesCleartextTraffic="true"',
        1,
    )

text = text.replace('android:label="friends_ludo"', 'android:label="Friends Ludo"')
with open(MANIFEST, "w", encoding="utf-8") as f:
    f.write(text)

# 3. Replace MainActivity.kt to register VoiceChatPlugin channels
main_activity_kt = """package com.friendsludo.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voicePlugin: VoiceChatPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val plugin = VoiceChatPlugin(this)
        voicePlugin = plugin

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VoiceChatPlugin.METHOD_CHANNEL
        ).setMethodCallHandler(plugin)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VoiceChatPlugin.EVENT_CHANNEL
        ).setStreamHandler(plugin)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (voicePlugin?.onRequestPermissionsResult(requestCode, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        voicePlugin?.stopVoice()
        super.onDestroy()
    }
}
"""
with open(MAIN_ACTIVITY, "w", encoding="utf-8") as f:
    f.write(main_activity_kt)

print("Android configuration patched successfully.")
