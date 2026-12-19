"""Checks that the Firebase file belongs to this app (package com.zetrasystems.connect).
Writes enabled=true/false to GITHUB_OUTPUT. Never fails the build."""
import json
import os

PACKAGE = "com.zetrasystems.connect"


def out(enabled):
    path = os.environ.get("GITHUB_OUTPUT")
    if path:
        with open(path, "a") as f:
            f.write("enabled=%s\n" % ("true" if enabled else "false"))


def main():
    raw = os.environ.get("GOOGLE_SERVICES_JSON", "")
    if not raw.strip():
        print("No GOOGLE_SERVICES_JSON secret: building without push notifications.")
        out(False)
        return
    try:
        data = json.loads(raw)
    except Exception:
        print("::warning::GOOGLE_SERVICES_JSON is not valid JSON. Building WITHOUT push notifications.")
        out(False)
        return
    pkgs = []
    for c in data.get("client", []):
        try:
            pkgs.append(c["client_info"]["android_client_info"]["package_name"])
        except Exception:
            pass
    if PACKAGE in pkgs:
        with open("android/app/google-services.json", "w") as f:
            f.write(raw)
        print("Firebase file matches this app. Push notifications enabled.")
        out(True)
    else:
        print("::warning::The Firebase file is for these Android packages: %s" % ", ".join(pkgs or ["(none)"]))
        print("::warning::This app is %s. In Firebase, add an Android app with exactly that package name, "
              "download its google-services.json and update the GOOGLE_SERVICES_JSON secret. "
              "Building WITHOUT push notifications for now." % PACKAGE)
        out(False)


if __name__ == "__main__":
    main()
