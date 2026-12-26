# Releasing CONNECT

## One-time setup
1. Permanent signing key: secrets CONNECT_KEYSTORE_BASE64, CONNECT_KEYSTORE_PASSWORD, CONNECT_KEY_ALIAS (see Batch 5). Back the key up. Never lose it.
2. The repository must be PUBLIC for the download link to work for everyone.
   If the code must stay private, create a separate PUBLIC repo only for downloads (for example connect-releases),
   add the repository variable CONNECT_RELEASE_REPO = owner/connect-releases and a secret CONNECT_RELEASE_TOKEN
   (a fine-grained token with Contents: read and write on that repo only).
3. Firebase (push): secret GOOGLE_SERVICES_JSON must match package com.zetrasystems.connect.

## Publish a release
Option A (phone, Termux):
    gh workflow run build-apk.yml -R OWNER/REPO -f publish_release=true -f release_notes="What is new"
Option B (tag):
    git tag v1.0.0 && git push origin v1.0.0
The build refuses to publish unless the APK is signed with the permanent key. When it succeeds, the run summary
prints the real links. Nothing is announced before the upload has worked.

## Stable links (use these on the website and in the app update screen)
    https://github.com/OWNER/REPO/releases/latest/download/connect.apk          (all phones)
    https://github.com/OWNER/REPO/releases/latest/download/connect-arm64.apk    (smaller, most modern phones)
    https://github.com/OWNER/REPO/releases/latest                               (release page)

## Tell the app about it
Profile > Admin dashboard > App versions and updates > publish a release: version, the build number shown in the
release title, the stable link above, notes, grace hours. Students on older versions then see the update card.

## Version numbers
Version name comes from pubspec.yaml (the part before +). Build number = the GitHub Actions run number, always rising.
Raise the version in pubspec.yaml when you want a new version name (1.0.0 -> 1.1.0).
