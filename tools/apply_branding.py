"""Copies the CONNECT brand resources into the generated Android project and
registers the notification icon. Safe to run twice."""
import os
import re
import shutil

SRC = "branding/android-res"
DST = "android/app/src/main/res"
MANIFEST = "android/app/src/main/AndroidManifest.xml"

META = """
        <meta-data
            android:name="com.google.firebase.messaging.default_notification_icon"
            android:resource="@drawable/ic_stat_connect" />
        <meta-data
            android:name="com.google.firebase.messaging.default_notification_color"
            android:resource="@color/connect_green" />"""


def main():
    if not os.path.isdir(DST):
        print("android res folder not found, skipping branding")
        return
    count = 0
    for root, _, files in os.walk(SRC):
        for f in files:
            rel = os.path.relpath(os.path.join(root, f), SRC)
            target = os.path.join(DST, rel)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copyfile(os.path.join(root, f), target)
            count += 1
    print("copied", count, "brand resources")
    with open(MANIFEST, encoding="utf-8") as fh:
        m = fh.read()
    if "default_notification_icon" not in m:
        m2 = re.sub(r"(<application[^>]*>)", lambda x: x.group(1) + META, m, count=1)
        if m2 != m:
            with open(MANIFEST, "w", encoding="utf-8") as fh:
                fh.write(m2)
            print("registered notification icon in the manifest")
        else:
            print("could not edit the manifest")
    else:
        print("manifest already has the notification icon")


if __name__ == "__main__":
    main()
