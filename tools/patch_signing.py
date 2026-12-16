"""Makes the release build use the permanent CONNECT keystore (android/key.properties).
Exits with an error if it cannot, so we never ship a debug-signed APK by accident."""
import re
import sys

PATH = "android/app/build.gradle.kts"

HEADER = "import java.util.Properties\nimport java.io.FileInputStream\n\n"
PROPS = '''
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
'''
SIGNING = '''    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
            storeType = "pkcs12"
        }
    }

'''


def fail(msg):
    print("SIGNING PATCH FAILED:", msg)
    sys.exit(1)


def main():
    try:
        s = open(PATH, encoding="utf-8").read()
    except FileNotFoundError:
        fail(PATH + " not found")
    if "keystoreProperties" in s:
        print("already patched")
        return
    m = re.search(r"plugins\s*\{.*?\n\}\n", s, re.S)
    if not m:
        fail("plugins block not found")
    s = s[: m.end()] + PROPS + s[m.end():]
    idx = s.find("    buildTypes {")
    if idx < 0:
        fail("buildTypes block not found")
    s = s[:idx] + SIGNING + s[idx:]
    s2 = s.replace('signingConfig = signingConfigs.getByName("debug")',
                   'signingConfig = signingConfigs.getByName("release")')
    if s2 == s:
        fail("debug signing line not found in the release build type")
    open(PATH, "w", encoding="utf-8").write(HEADER + s2)
    print("release signing configured")


if __name__ == "__main__":
    main()
