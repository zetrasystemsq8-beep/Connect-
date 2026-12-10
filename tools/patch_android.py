"""Adds the Google Services (Firebase) Gradle plugin to the generated Android project.
Safe to run twice. Prints what it did and never fails the build."""
import os
import re

PLUGIN = "com.google.gms.google-services"
VERSION = "4.4.2"


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def add_after(text, pattern, new_line_fn):
    out, done = [], False
    for line in text.splitlines(keepends=True):
        out.append(line)
        if not done and re.search(pattern, line):
            indent = re.match(r"\s*", line).group(0)
            out.append(indent + new_line_fn() + "\n")
            done = True
    return "".join(out), done


def patch_settings():
    for name, kts in (("android/settings.gradle.kts", True), ("android/settings.gradle", False)):
        if not os.path.exists(name):
            continue
        s = read(name)
        if PLUGIN in s:
            print(name, "already patched")
            return
        if kts:
            s2, ok = add_after(s, r'id\("com\.android\.application"\)',
                               lambda: f'id("{PLUGIN}") version "{VERSION}" apply false')
        else:
            s2, ok = add_after(s, r'id\s+"com\.android\.application"',
                               lambda: f'id "{PLUGIN}" version "{VERSION}" apply false')
        if ok:
            write(name, s2)
            print("patched", name)
        else:
            print("could not patch", name)
        return
    print("no settings.gradle found")


def patch_app():
    for name, kts in (("android/app/build.gradle.kts", True), ("android/app/build.gradle", False)):
        if not os.path.exists(name):
            continue
        s = read(name)
        if PLUGIN in s:
            print(name, "already patched")
            return
        if kts:
            s2, ok = add_after(s, r'id\("com\.android\.application"\)', lambda: f'id("{PLUGIN}")')
        else:
            s2, ok = add_after(s, r'id\s+"com\.android\.application"', lambda: f'id "{PLUGIN}"')
        if ok:
            write(name, s2)
            print("patched", name)
        else:
            print("could not patch", name)
        return
    print("no app build.gradle found")


if __name__ == "__main__":
    patch_settings()
    patch_app()
