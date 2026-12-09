#!/usr/bin/env python3
"""Build grey copies of the Garuda Mokka themes in $HOME and switch to them.

Mokka (package garuda-mokka) hard-codes Catppuccin mauve in its Plasma theme, Kvantum
style, colour scheme, window decoration and GTK theme. Those live in /usr/share and are
replaced on every update, so instead of editing them we copy each one into the user's
theme folders under a new name, recolour every purple to a Mocha grey, and select the
copies. Package updates never touch these copies.

Re-run any time (e.g. after a Mokka update you want to pick up):
    python3 ~/Documents/projects/theme/greyify.py          # rebuild + apply
    python3 ~/Documents/projects/theme/greyify.py --build  # rebuild only
"""
import colorsys
import gzip
import json
import os
import re
import shutil
import subprocess
import sys

HOME = os.path.expanduser("~")

# Catppuccin mauves (Mocha / Macchiato / Frappé / Latte) -> Mocha greys.
EXACT = {
    "cba6f7": "a6adc8", "c6a0f6": "a6adc8", "ca9ee6": "a6adc8",  # mauve   -> subtext0
    "8839ef": "7f849c",                                          # latte   -> overlay1
}
TINT = (166, 173, 200)       # subtext0: hue/saturation every other purple is moved to
TINT_L = (max(TINT) + min(TINT)) / 2 / 255
KEEP = {"ff00ff"}            # magenta = invisible layout markers in Plasma SVGs


def is_purple(r, g, b):
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    return 0.68 < h < 0.86 and s > 0.25 and 0.12 < l < 0.97


def grey_for(r, g, b):
    """Same lightness, but Mocha blue-grey instead of purple (slightly darker, like mauve->subtext0)."""
    l = (max(r, g, b) + min(r, g, b)) / 2 / 255 * 0.89
    if l <= TINT_L:
        return tuple(round(c * l / TINT_L) for c in TINT)
    t = (l - TINT_L) / (1 - TINT_L)
    return tuple(round(c + (255 - c) * t) for c in TINT)


def map_hex(h):
    h = h.lower()
    if h in KEEP:
        return None
    if h in EXACT:
        return EXACT[h]
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    if not is_purple(r, g, b):
        return None
    return "%02x%02x%02x" % grey_for(r, g, b)


def map_rgb(r, g, b):
    h = map_hex("%02x%02x%02x" % (r, g, b))
    return None if h is None else tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


HEX = re.compile(r"#([0-9a-fA-F]{6})(?![0-9a-fA-F])")
CSS_RGB = re.compile(r"(rgba?\(\s*)(\d{1,3})(\s*,\s*)(\d{1,3})(\s*,\s*)(\d{1,3})")
INI_RGB = re.compile(r"^([^=\n]+=)(\d{1,3}), ?(\d{1,3}), ?(\d{1,3})(?=$|,)", re.M)


def recolour_text(s):
    s = HEX.sub(lambda m: "#" + (map_hex(m.group(1)) or m.group(1)), s)

    def css(m):
        new = map_rgb(int(m.group(2)), int(m.group(4)), int(m.group(6)))
        if not new:
            return m.group(0)
        return f"{m.group(1)}{new[0]}{m.group(3)}{new[1]}{m.group(5)}{new[2]}"
    s = CSS_RGB.sub(css, s)

    def ini(m):
        new = map_rgb(int(m.group(2)), int(m.group(3)), int(m.group(4)))
        return m.group(0) if not new else f"{m.group(1)}{new[0]},{new[1]},{new[2]}"
    return INI_RGB.sub(ini, s)


def recolour_png(path):
    import numpy as np
    from PIL import Image
    try:
        im = Image.open(path)
    except Exception:      # a few ".png" files are really SVGs: recolour them as text
        try:
            txt = open(path, encoding="utf-8").read()
            open(path, "w", encoding="utf-8").write(recolour_text(txt))
        except (UnicodeDecodeError, OSError):
            pass
        return
    mode = im.mode
    a = np.asarray(im.convert("RGBA")).astype(np.float32)
    rgb = a[..., :3] / 255
    mx, mn = rgb.max(-1), rgb.min(-1)
    l = (mx + mn) / 2
    d = mx - mn
    with np.errstate(divide="ignore", invalid="ignore"):
        s = np.where(d == 0, 0, d / np.where(l > 0.5, 2 - mx - mn + 1e-9, mx + mn + 1e-9))
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h = np.select([d == 0, mx == r, mx == g], [0, ((g - b) / (d + 1e-9)) % 6, (b - r) / (d + 1e-9) + 2],
                  (r - g) / (d + 1e-9) + 4) / 6
    mask = (h > 0.68) & (h < 0.86) & (s > 0.25) & (l > 0.12) & (l < 0.97)
    if not mask.any():
        return
    l2 = l * 0.89
    tint = np.array(TINT, np.float32)
    dark = tint * (l2 / TINT_L)[..., None]
    light = tint + (255 - tint) * ((l2 - TINT_L) / (1 - TINT_L))[..., None]
    new = np.where((l2 <= TINT_L)[..., None], dark, light)
    a[..., :3] = np.where(mask[..., None], new, a[..., :3])
    out = Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")
    out.convert(mode).save(path) if mode in ("RGB", "RGBA", "P", "LA", "L") else out.save(path)


TEXT_EXT = (".svg", ".css", ".kvconfig", ".colors", ".json", ".desktop", ".theme", ".xml",
            "rc", ".ini", ".xpm", "gtkrc", "themerc")


def recolour_tree(root):
    for dp, _, files in os.walk(root):
        for f in files:
            p = os.path.join(dp, f)
            if os.path.islink(p):
                continue
            if f.endswith(".svgz"):
                with gzip.open(p, "rt") as fh:
                    s = fh.read()
                new = recolour_text(s)
                if new != s:
                    with gzip.open(p, "wt") as fh:
                        fh.write(new)
            elif f.endswith(".png"):
                recolour_png(p)
            elif f.endswith(TEXT_EXT) or "." not in f:
                try:
                    s = open(p, encoding="utf-8").read()
                except (UnicodeDecodeError, OSError):
                    continue
                new = recolour_text(s)
                if new != s:
                    open(p, "w", encoding="utf-8").write(new)


def fresh_copy(src, dst, only=None):
    if not os.path.exists(src):
        sys.exit(f"Missing source theme: {src} (is garuda-mokka still installed?)")
    shutil.rmtree(dst, ignore_errors=True)
    if only:
        os.makedirs(dst)
        for name in only:
            s = os.path.join(src, name)
            if os.path.isdir(s):
                shutil.copytree(s, os.path.join(dst, name), symlinks=True)
            elif os.path.exists(s):
                shutil.copy2(s, dst)
    else:
        shutil.copytree(src, dst, symlinks=True)
    for dp, dirs, files in os.walk(dst):       # /usr/share copies are read-only
        for n in dirs + files:
            p = os.path.join(dp, n)
            if not os.path.islink(p):
                os.chmod(p, 0o755 if os.path.isdir(p) else 0o644)
    os.chmod(dst, 0o755)


def sub_file(path, pairs):
    s = open(path, encoding="utf-8").read()
    for a, b in pairs:
        s = re.sub(a, b, s, flags=re.M)
    open(path, "w", encoding="utf-8").write(s)


# ── Builders ────────────────────────────────────────────────────────────────
PLASMA = "Mokka-Grey"
KVANTUM = "MokkaGrey"
SCHEME = "MokkaGrey"
AURORAE = "CatppuccinMocha-Grey"
GTK = "Catppuccin-Grey-Dark"


def build():
    # Plasma theme (panels, dock task highlight, popups)
    dst = f"{HOME}/.local/share/plasma/desktoptheme/{PLASMA}"
    fresh_copy("/usr/share/plasma/desktoptheme/Mokka", dst)
    recolour_tree(dst)
    sub_file(f"{dst}/metadata.json", [(r'"Id": "Mokka"', f'"Id": "{PLASMA}"'),
                                      (r'"Name": "Mokka"', '"Name": "Mokka Grey"'),
                                      (r'"X-KDE-PluginInfo-Id": "Mokka"', f'"X-KDE-PluginInfo-Id": "{PLASMA}"')])

    # Kvantum (Qt widget style: buttons, checkboxes, selections in apps)
    dst = f"{HOME}/.config/Kvantum/{KVANTUM}"
    fresh_copy("/usr/share/Kvantum/Mokka", dst)
    os.rename(f"{dst}/Mokka.kvconfig", f"{dst}/{KVANTUM}.kvconfig")
    os.rename(f"{dst}/Mokka.svg", f"{dst}/{KVANTUM}.svg")
    recolour_tree(dst)

    # Colour scheme
    os.makedirs(f"{HOME}/.local/share/color-schemes", exist_ok=True)
    dst = f"{HOME}/.local/share/color-schemes/{SCHEME}.colors"
    shutil.copy("/usr/share/color-schemes/Mokka.colors", dst)
    os.chmod(dst, 0o644)
    s = recolour_text(open(dst).read())
    s = re.sub(r"^Name=.*$", "Name=Mokka Grey", s, flags=re.M)
    open(dst, "w").write(s)

    # Window decoration (Aurorae)
    dst = f"{HOME}/.local/share/aurorae/themes/{AURORAE}"
    fresh_copy("/usr/share/aurorae/themes/CatppuccinMocha-Classic", dst)
    os.rename(f"{dst}/CatppuccinMocha-Classicrc", f"{dst}/{AURORAE}rc")
    recolour_tree(dst)
    sub_file(f"{dst}/metadata.desktop", [(r"^Name=.*$", "Name=Catppuccin Mocha Grey"),
                                         (r"^X-KDE-PluginInfo-Name=.*$", f"X-KDE-PluginInfo-Name={AURORAE}")])
    sub_file(f"{dst}/metadata.json", [(r'"Id": "[^"]*"', f'"Id": "{AURORAE}"'),
                                      (r'"Name": "Catppuccin Mocha Classic"', '"Name": "Catppuccin Mocha Grey"')])

    # GTK (Firefox dialogs, GNOME/GTK apps)
    dst = f"{HOME}/.themes/{GTK}"
    fresh_copy("/usr/share/themes/Catppuccin-Purple-Dark-Catppuccin", dst,
               only=["index.theme", "gtk-2.0", "gtk-3.0", "gtk-4.0"])
    recolour_tree(dst)
    sub_file(f"{dst}/index.theme", [(r"Catppuccin-Purple-Dark-Catppuccin", GTK)])
    print("Built grey themes.")


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    out = (r.stdout + r.stderr).strip()
    print(f"$ {' '.join(cmd)}" + (f"\n  {out}" if out else ""))


def apply():
    run("plasma-apply-desktoptheme", PLASMA)
    run("kwriteconfig6", "--file", f"{HOME}/.config/Kvantum/kvantum.kvconfig", "--group", "General",
        "--key", "theme", KVANTUM)
    run("plasma-apply-colorscheme", SCHEME)
    run("kwriteconfig6", "--file", "kwinrc", "--group", "org.kde.kdecoration2", "--key", "theme",
        f"__aurorae__svg__{AURORAE}")
    run("qdbus6", "org.kde.KWin", "/KWin", "reconfigure")
    run("qdbus6", "org.kde.GtkConfig", "/GtkConfig", "org.kde.GtkConfig.setGtkTheme", GTK)
    run("plasma-apply-cursortheme", "catppuccin-mocha-light-cursors")
    if os.path.isdir("/usr/share/icons/Tela-circle-grey-dark"):
        run("/usr/lib/plasma-changeicons", "Tela-circle-grey-dark")
    else:
        print("! Grey icons not installed yet: sudo pacman -S tela-circle-icon-theme-grey, then re-run.")


if __name__ == "__main__":
    build()
    if "--build" not in sys.argv:
        apply()
