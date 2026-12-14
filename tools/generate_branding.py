"""Generates every CONNECT brand asset from one geometry definition.
Run:  python3 tools/generate_branding.py   (needs Pillow)
Outputs go to branding/ (committed to the repo)."""
import math
import os
from PIL import Image, ImageDraw, ImageFont

OUT = "branding"
RES = os.path.join(OUT, "android-res")
GREEN = (0, 135, 81)
DARK = (0, 98, 59)
LIGHT = (0, 166, 98)
GOLD = (255, 200, 61)
WHITE = (255, 255, 255)

CX, CY, R, STROKE = 50.0, 50.0, 24.0, 13.0
NODE_R, DOT_R, LINK_W = 9.5, 6.0, 4.0
START, END = 40.0, 320.0
BBOX_CX = 48.7


def gradient_bg(size):
    small = 256
    g = Image.new("RGB", (small, small))
    px = g.load()
    for y in range(small):
        for x in range(small):
            t = (x + y) / (2.0 * (small - 1))
            px[x, y] = tuple(int(LIGHT[i] + (DARK[i] - LIGHT[i]) * t) for i in range(3))
    return g.resize((size, size), Image.LANCZOS).convert("RGBA")


def draw_mark(img, mark_scale, mono=False, color=WHITE):
    s = img.size[0]
    k = s / 100.0 * mark_scale

    def tx(lx):
        return s / 2.0 + (lx - BBOX_CX) * k

    def ty(ly):
        return s / 2.0 + (ly - 50.0) * k

    d = ImageDraw.Draw(img)
    rr = STROKE / 2.0 * k
    a = START
    while a <= END:
        lx = CX + R * math.cos(math.radians(a))
        ly = CY + R * math.sin(math.radians(a))
        d.ellipse([tx(lx) - rr, ty(ly) - rr, tx(lx) + rr, ty(ly) + rr], fill=color + (255,))
        a += 0.15
    top = (CX + R * math.cos(math.radians(END)), CY + R * math.sin(math.radians(END)))
    bot = (CX + R * math.cos(math.radians(START)), CY + R * math.sin(math.radians(START)))
    for (lx, ly) in (top, bot):
        nr = NODE_R * k
        d.ellipse([tx(lx) - nr, ty(ly) - nr, tx(lx) + nr, ty(ly) + nr], fill=color + (255,))
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    lw = LINK_W * k / 2.0
    alpha = 255 if mono else 150
    od.rounded_rectangle([tx(top[0]) - lw, ty(top[1]), tx(top[0]) + lw, ty(bot[1])],
                         radius=lw, fill=color + (alpha,))
    img.alpha_composite(overlay)
    dot = DOT_R * k
    d = ImageDraw.Draw(img)
    c = color if mono else GOLD
    d.ellipse([tx(top[0]) - dot, ty(50) - dot, tx(top[0]) + dot, ty(50) + dot], fill=c + (255,))


def render(size, mark_scale=1.0, bg="gradient", shape="square", mono=False, color=WHITE):
    ss = 4
    S = size * ss
    if bg == "gradient":
        img = gradient_bg(S)
    elif bg == "flat":
        img = Image.new("RGBA", (S, S), GREEN + (255,))
    else:
        img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw_mark(img, mark_scale, mono=mono, color=color)
    if shape != "square":
        mask = Image.new("L", (S, S), 0)
        md = ImageDraw.Draw(mask)
        if shape == "round":
            md.ellipse([0, 0, S - 1, S - 1], fill=255)
        else:
            md.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.22), fill=255)
        img.putalpha(Image.composite(img.getchannel("A"), Image.new("L", (S, S), 0), mask))
    return img.resize((size, size), Image.LANCZOS)


def save(img, *path):
    p = os.path.join(*path)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    img.save(p, optimize=True)


def main():
    dens = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}
    for name, f in dens.items():
        save(render(int(48 * f), 0.86, "gradient", "rounded"), RES, f"mipmap-{name}", "ic_launcher.png")
        save(render(int(48 * f), 0.86, "gradient", "round"), RES, f"mipmap-{name}", "ic_launcher_round.png")
        save(render(int(108 * f), 0.95, "none"), RES, f"mipmap-{name}", "ic_launcher_foreground.png")
        save(render(int(108 * f), 0.95, "none", mono=True), RES, f"mipmap-{name}", "ic_launcher_monochrome.png")
        save(render(int(24 * f), 1.05, "none", mono=True), RES, f"drawable-{name}", "ic_stat_connect.png")
        save(render(int(96 * f), 0.62, "none"), RES, f"drawable-{name}", "splash_logo.png")

    os.makedirs(os.path.join(RES, "mipmap-anydpi-v26"), exist_ok=True)
    adaptive = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
"""
    for n in ("ic_launcher.xml", "ic_launcher_round.xml"):
        with open(os.path.join(RES, "mipmap-anydpi-v26", n), "w") as f:
            f.write(adaptive)

    os.makedirs(os.path.join(RES, "values"), exist_ok=True)
    with open(os.path.join(RES, "values", "connect_colors.xml"), "w") as f:
        f.write("""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#008751</color>
    <color name="connect_green">#008751</color>
    <color name="connect_splash_bg">#00623B</color>
</resources>
""")
    launch = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/connect_splash_bg"/>
    <item>
        <bitmap android:gravity="center" android:src="@drawable/splash_logo"/>
    </item>
</layer-list>
"""
    for d in ("drawable", "drawable-v21"):
        os.makedirs(os.path.join(RES, d), exist_ok=True)
        with open(os.path.join(RES, d, "launch_background.xml"), "w") as f:
            f.write(launch)
    os.makedirs(os.path.join(RES, "values-v31"), exist_ok=True)
    with open(os.path.join(RES, "values-v31", "styles.xml"), "w") as f:
        f.write("""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/connect_splash_bg</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_logo</item>
    </style>
    <style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
""")

    save(render(512, 0.86, "gradient", "square"), OUT, "play-store-icon-512.png")
    save(render(1024, 0.86, "gradient", "rounded"), OUT, "website-icon-1024.png")
    save(render(1024, 1.0, "none"), OUT, "logo-white-transparent-1024.png")
    save(render(1024, 1.0, "none", color=GREEN), OUT, "logo-green-transparent-1024.png")

    W, H = 1024, 500
    bg = gradient_bg(1024).resize((W, 1024)).crop((0, 262, W, 262 + H))
    try:
        photo = Image.open("assets/images/campus.jpg").convert("RGBA")
        ph = H
        pw = int(photo.size[0] * ph / photo.size[1])
        photo = photo.resize((pw, ph), Image.LANCZOS)
        fade = Image.new("L", (pw, ph))
        fp = fade.load()
        for x in range(pw):
            a = max(0, min(255, int(255 * (x / (pw * 0.55)))))
            for y in range(ph):
                fp[x, y] = a
        photo.putalpha(fade)
        bg.alpha_composite(photo, (W - pw, 0))
    except Exception:
        pass
    tile = render(190, 0.86, "gradient", "rounded")
    bg.alpha_composite(tile, (70, 95))
    d = ImageDraw.Draw(bg)
    try:
        f1 = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 78)
        f2 = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 30)
    except Exception:
        f1 = f2 = ImageFont.load_default()
    d.text((290, 120), "CONNECT", font=f1, fill=WHITE)
    d.text((294, 225), "Your university life, connected.", font=f2, fill=(232, 245, 238))
    d.text((294, 300), "OAUSTECH  |  by Zetra Systems", font=f2, fill=(180, 225, 200))
    save(bg.convert("RGB"), OUT, "feature-graphic-1024x500.png")
    print("brand assets written to", OUT)


if __name__ == "__main__":
    main()
