"""CONNECT repository quality check. Run from the repo root:  python3 tools/qa_check.py
Prints PASS / WARN / FAIL lines. Exit code 1 only when there is a FAIL."""
import os
import re
import subprocess
import sys

res = {"PASS": [], "WARN": [], "FAIL": []}


def add(level, msg):
    res[level].append(msg)


def tracked():
    try:
        out = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout
        return [f for f in out.splitlines() if os.path.isfile(f)]
    except Exception:
        return [os.path.relpath(os.path.join(d, f), ".") for d, _, fs in os.walk(".") for f in fs if not (d == "./.git" or d.startswith("./.git/"))]


files = tracked()

# 1. secrets must never be in the repo
bad_names = [f for f in files if re.search(r"(google-services\.json|\.p12$|\.jks$|\.keystore$|key\.properties$|\.pem$|(^|/)\.env)", f)]
if bad_names:
    add("FAIL", "Secret-looking files are tracked by git: " + ", ".join(bad_names))
else:
    add("PASS", "No keystores, Firebase files or .env files are tracked")

leaks = []
for f in files:
    if not re.search(r"\.(dart|ts|py|sql|yml|yaml|md|json|txt|gradle|kts|xml)$", f) or f.startswith("branding/") or f == "tools/qa_check.py":
        continue
    try:
        t = open(f, encoding="utf-8", errors="ignore").read()
    except Exception:
        continue
    if "BEGIN PRIVATE KEY" in t or "BEGIN RSA PRIVATE KEY" in t:
        leaks.append(f + " (private key)")
    if re.search(r"eyJ[A-Za-z0-9_-]{30,}\.[A-Za-z0-9_-]{30,}\.[A-Za-z0-9_-]{20,}", t) and not f.endswith(".md"):
        leaks.append(f + " (looks like a JWT / API key)")
    if "service_role" in t and f.startswith("lib/"):
        leaks.append(f + " (service_role mentioned in app code)")
add("FAIL" if leaks else "PASS", "Hard-coded keys: " + (", ".join(leaks) if leaks else "none found"))

# 2. gitignore protects keys
gi = open(".gitignore").read() if os.path.exists(".gitignore") else ""
missing = [p for p in ["*.p12", "key.properties", "google-services.json", ".env"] if p not in gi]
add("WARN" if missing else "PASS", ".gitignore " + ("is missing: " + ", ".join(missing) if missing else "protects key files"))

# 3. version
pub = open("pubspec.yaml").read() if os.path.exists("pubspec.yaml") else ""
m = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)", pub, re.M)
add("PASS" if m else "FAIL", "pubspec version " + (m.group(1) + "+" + m.group(2) if m else "is missing or malformed (need x.y.z+n)"))

# 4. migrations: unique, ordered timestamps
mig = sorted(f for f in files if f.startswith("supabase/migrations/") and f.endswith(".sql"))
stamps = [os.path.basename(f).split("_")[0] for f in mig]
dups = {s for s in stamps if stamps.count(s) > 1}
add("FAIL" if dups else "PASS", f"{len(mig)} migration files" + (", duplicate timestamps: " + ", ".join(sorted(dups)) if dups else ", timestamps are unique"))
expected = ["20260101", "20260102", "20260103", "20260104", "20260105", "20260106", "20260107", "20260108", "20260109", "20260110", "20260111", "20260112", "20260113"]
gaps = [e for e in expected if not any(s.startswith(e) for s in stamps)]
if gaps:
    add("WARN", "No migration file in the repo for: " + ", ".join(gaps) + " (Batch 8 SQL was run by hand; save it to supabase/migrations)")

# 5. code hygiene
prints = todo = http = 0
for f in files:
    if f.startswith("lib/") and f.endswith(".dart"):
        t = open(f, encoding="utf-8", errors="ignore").read()
        prints += len(re.findall(r"^\s*(print|debugPrint)\(", t, re.M))
        todo += len(re.findall(r"//\s*(TODO|FIXME)", t))
        http += len(re.findall(r"['\"]http://(?!localhost)[A-Za-z0-9]", t))
add("WARN" if prints else "PASS", f"{prints} print/debugPrint calls in lib/")
add("WARN" if todo else "PASS", f"{todo} TODO/FIXME comments in lib/")
add("FAIL" if http else "PASS", f"{http} insecure http:// links in lib/")

# 6. required files
for need in ["docs/DESIGN_SYSTEM.md", "docs/RELEASE.md", ".github/workflows/build-apk.yml", "branding/play-store-icon-512.png",
             "tools/apply_branding.py", "tools/patch_signing.py", "supabase/functions/connect-send-push/index.ts"]:
    add("PASS" if need in files else "FAIL", f"{need} " + ("present" if need in files else "is missing"))

# 7. workflow sanity
wf = open(".github/workflows/build-apk.yml").read() if os.path.exists(".github/workflows/build-apk.yml") else ""
for token, label in [("patch_signing.py", "release signing"), ("check_google_services.py", "Firebase file check"), ("apply_branding.py", "branding"),
                     ("apply_notification_channel.py", "pop-up notification channel"), ("--build-number", "build numbers"), ("gh release", "release publishing")]:
    add("PASS" if token in wf else "FAIL", f"workflow includes {label}")

# 8. creator module present and wired
if os.path.isdir("lib/features/creator"):
    r = open("lib/core/router/app_router.dart").read() if os.path.exists("lib/core/router/app_router.dart") else ""
    add("PASS" if "creatorRoutes" in r else "FAIL", "Creator routes are wired into the router")

for level in ("FAIL", "WARN", "PASS"):
    for line in res[level]:
        print(f"{level}  {line}")
print(f"\n{len(res['PASS'])} passed, {len(res['WARN'])} warnings, {len(res['FAIL'])} failed")
sys.exit(1 if res["FAIL"] else 0)
