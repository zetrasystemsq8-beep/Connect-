"""Creates the high-importance 'connect_alerts' notification channel so pushes pop up on screen
(heads-up) with sound and vibration. Run after `flutter create` in CI. Safe to run twice."""
import glob
import os
import re

CHANNEL = "connect_alerts"
MANIFEST = "android/app/src/main/AndroidManifest.xml"

KOTLIN = '''package com.zetrasystems.connect

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "connect_alerts",
                "CONNECT alerts",
                NotificationManager.IMPORTANCE_HIGH
            )
            channel.description = "Messages, announcements, reminders and results"
            channel.enableVibration(true)
            channel.setShowBadge(true)
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }
}
'''


def main():
    found = glob.glob("android/app/src/main/kotlin/**/MainActivity.kt", recursive=True)
    if not found:
        print("MainActivity.kt not found; channel not created (pushes still arrive, without pop-up)")
    else:
        path = found[0]
        old = open(path, encoding="utf-8").read()
        if CHANNEL in old:
            print("channel already created")
        else:
            pkg = re.search(r"^package\s+([\w.]+)", old, re.M)
            code = KOTLIN.replace("com.zetrasystems.connect", pkg.group(1)) if pkg else KOTLIN
            open(path, "w", encoding="utf-8").write(code)
            print("high-importance notification channel added to", path)

    if os.path.exists(MANIFEST):
        m = open(MANIFEST, encoding="utf-8").read()
        if "default_notification_channel_id" not in m:
            meta = ('\n        <meta-data\n            android:name="com.google.firebase.messaging.default_notification_channel_id"\n'
                    '            android:value="%s" />' % CHANNEL)
            m2 = re.sub(r"(<application[^>]*>)", lambda x: x.group(1) + meta, m, count=1)
            open(MANIFEST, "w", encoding="utf-8").write(m2)
            print("default channel registered in the manifest")


if __name__ == "__main__":
    main()
