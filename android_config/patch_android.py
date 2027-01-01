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

# 4. Install custom Ludo board launcher icons (legacy mipmaps + adaptive icon XML)
ICON_DIR = "android_config/icons"
RES_DIR = "android/app/src/main/res"

for density in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
    src = os.path.join(ICON_DIR, f"ic_launcher_{density}.png")
    dst_dir = os.path.join(RES_DIR, f"mipmap-{density}")
    if os.path.exists(src):
        os.makedirs(dst_dir, exist_ok=True)
        shutil.copy2(src, os.path.join(dst_dir, "ic_launcher.png"))
        shutil.copy2(src, os.path.join(dst_dir, "ic_launcher_round.png"))

fg_src = os.path.join(ICON_DIR, "ic_launcher_foreground.png")
if os.path.exists(fg_src):
    drawable_dir = os.path.join(RES_DIR, "drawable")
    os.makedirs(drawable_dir, exist_ok=True)
    shutil.copy2(fg_src, os.path.join(drawable_dir, "ic_launcher_foreground.png"))

    anydpi_dir = os.path.join(RES_DIR, "mipmap-anydpi-v26")
    os.makedirs(anydpi_dir, exist_ok=True)
    adaptive_xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
</adaptive-icon>
"""
    with open(os.path.join(anydpi_dir, "ic_launcher.xml"), "w", encoding="utf-8") as f:
        f.write(adaptive_xml)
    with open(os.path.join(anydpi_dir, "ic_launcher_round.xml"), "w", encoding="utf-8") as f:
        f.write(adaptive_xml)

    values_dir = os.path.join(RES_DIR, "values")
    os.makedirs(values_dir, exist_ok=True)
    with open(os.path.join(values_dir, "ic_launcher_background.xml"), "w", encoding="utf-8") as f:
        f.write("""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#201814</color>
</resources>
""")

print("Android configuration and launcher icons patched successfully.")
