#!/usr/bin/env python3
"""CPU-only local cache for normalized Quickshell workspace app icons.

Input: --batch-json '[{"key":"...", "className":"...",
                      "candidates":["desktop-id"], "sources":["file:///..."]}]'
Output: {"icons":{"app-class":{"url":"file:///.../normalized.png"}}}
No network requests, privileged operations, or writes outside XDG_CACHE_HOME.
"""
from __future__ import annotations

import argparse
import configparser
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.parse import unquote, urlsplit

from PIL import Image, ImageOps

VERSION = "workspace-normalized-v1"
SIZE, OPTICAL = 96, 78
MAX_BYTES = 12_000_000
VALID_EXT = {".svg", ".png", ".webp", ".jpg", ".jpeg", ".ico", ".svgz"}
VALID_NAME = re.compile(r"^[a-zA-Z0-9_+.-]{1,120}$")
Image.MAX_IMAGE_PIXELS = 12_000_000


def cache_directory() -> Path:
    base = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
    return base / "tensor-quickshell" / "workspace-icons"


def local_path(value: str) -> Path | None:
    if not isinstance(value, str) or not value or len(value) > 4096:
        return None
    if value.startswith("file://"):
        url = urlsplit(value)
        if url.netloc not in ("", "localhost"):
            return None
        value = unquote(url.path)
    if not value.startswith("/"):
        return None
    path = Path(value)
    try:
        if path.is_file() and path.suffix.lower() in VALID_EXT:
            return path
    except OSError:
        return None
    return None


def icon_search_roots() -> list[Path]:
    home = Path.home()
    xdg = [Path(x) for x in os.environ.get(
        "XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if x]
    bases = [home / ".icons", home / ".local/share/icons"]
    bases += [x / "icons" for x in xdg]
    bases += [home / ".local/share/flatpak/exports/share/icons",
              Path("/var/lib/flatpak/exports/share/icons")]
    bases += [x / "pixmaps" for x in xdg]
    found = []
    for base in bases:
        if base not in found and base.is_dir():
            found.append(base)
    return found


def desktop_search_roots() -> list[Path]:
    home = Path.home()
    roots = [home / ".local/share/applications",
             Path("/var/lib/snapd/desktop/applications")]
    roots += [Path(x) / "applications" for x in os.environ.get(
        "XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if x]
    return list(dict.fromkeys(p for p in roots if p.is_dir()))


def desktop_icon(candidate: str) -> str:
    if not VALID_NAME.fullmatch(candidate):
        return ""
    filename = candidate if candidate.endswith(".desktop") else candidate + ".desktop"
    for root in desktop_search_roots():
        entry = root / filename
        if not entry.is_file():
            continue
        try:
            parser = configparser.ConfigParser(interpolation=None, strict=False)
            parser.read(entry, encoding="utf-8")
            return parser.get("Desktop Entry", "Icon", fallback="").strip()
        except (OSError, configparser.Error):
            continue
    return ""


def icon_name_from_url(value: str) -> str:
    if not isinstance(value, str) or not value:
        return ""
    if value.startswith("image://icon/"):
        return unquote(value[len("image://icon/"):].split("?", 1)[0])
    if VALID_NAME.fullmatch(value):
        return value
    return ""


def lookup_theme_icon(name: str, roots: list[Path]) -> Path | None:
    if not VALID_NAME.fullmatch(name):
        return None
    canonical = name[:-8] if name.lower().endswith(".desktop") else name
    variants = [canonical]
    if canonical.endswith("-symbolic"):
        variants.append(canonical[:-9])
    for root in roots:
        for variant in variants:
            for sub in (
                "hicolor/scalable/apps", "hicolor/symbolic/apps",
                "Papirus/symbolic/apps", "Adwaita/symbolic/apps",
                "hicolor/512x512/apps", "hicolor/256x256/apps",
                "hicolor/128x128/apps", "hicolor/64x64/apps",
                "hicolor/48x48/apps", "hicolor/32x32/apps", "",
            ):
                for ext in (".svg", ".png", ".webp", ".jpg"):
                    path = root / sub / (variant + ext)
                    if path.is_file():
                        return path
    # Other installed themes: search only once per distinct class batch.
    for root in roots:
        for variant in variants:
            for ext in (".svg", ".png", ".webp"):
                try:
                    matches = list(root.rglob(variant + ext))
                except OSError:
                    continue
                if matches:
                    matches.sort(key=lambda p: (p.suffix != ".svg",
                                               "16x16" in str(p), -len(str(p))))
                    return matches[0]
    return None


def resolve_source(item: dict) -> Path | None:
    roots = icon_search_roots()
    game = str(item.get("className", "")).lower().startswith("steam_app_")
    values = item.get("sources") or []
    candidates = item.get("candidates") or []
    if not isinstance(values, list) or not isinstance(candidates, list):
        return None
    for candidate in candidates[:20]:
        if not isinstance(candidate, str):
            continue
        meta = desktop_icon(candidate)
        if meta:
            p = local_path(meta)
            if not p:
                p = lookup_theme_icon(meta + "-symbolic", roots)
            if not p:
                p = lookup_theme_icon(meta, roots)
            if p:
                return p
        p = lookup_theme_icon(candidate + "-symbolic", roots)
        if not p:
            p = lookup_theme_icon(candidate, roots)
        if p:
            return p
    for source in values[:30]:
        if not isinstance(source, str):
            continue
        p = local_path(source)
        if p:
            return p
        name = icon_name_from_url(source)
        if name and not (game and name == "steam"):
            p = lookup_theme_icon(name, roots)
            if p:
                return p
    return None


def load_source(source: Path) -> Image.Image:
    if source.stat().st_size > MAX_BYTES:
        raise ValueError("icon file too large")
    if source.suffix.lower() in (".svg", ".svgz"):
        png = subprocess.run(
            ["rsvg-convert", "--width", "256", "--height", "256",
             "--keep-aspect-ratio", str(source)],
            check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            timeout=6,
        ).stdout
        with Image.open(io.BytesIO(png)) as im:
            return im.convert("RGBA")
    with Image.open(source) as im:
        im.seek(0)
        return ImageOps.exif_transpose(im).convert("RGBA")


def extract_background_mask(im: Image.Image) -> Image.Image | None:
    """Remove only a nearly uniform opaque outer background plate.

    Arbitrary nonuniform backgrounds are NOT erased; that could destroy
    foreground features or negative-space details.
    """
    im = im.resize((256, 256), Image.Resampling.LANCZOS)
    corners = [im.getpixel((x, y)) for x, y in
               ((3, 3), (252, 3), (3, 252), (252, 252))]
    if min(px[3] for px in corners) < 245:
        return None
    bg = tuple(sorted(px[ch] for px in corners)[1] for ch in range(3))
    if any(max(abs(px[ch] - bg[ch]) for ch in range(3)) > 18
           for px in corners):
        return None
    edges = [im.getpixel((x, y)) for x, y in
             ((128, 3), (128, 252), (3, 128), (252, 128))]
    if any(px[3] < 235 or max(abs(px[ch] - bg[ch])
                              for ch in range(3)) > 28 for px in edges):
        return None
    src = im.load()
    alpha = Image.new("L", im.size, 0)
    dest = alpha.load()
    total = 0
    for y in range(im.height):
        for x in range(im.width):
            rgba = src[x, y]
            dist = max(abs(rgba[ch] - bg[ch]) for ch in range(3))
            ink = min(255, max(0, round((dist - 14) * 255 / 55)))
            ink = ink * rgba[3] // 255
            dest[x, y] = ink
            if ink > 60:
                total += 1
    ratio = total / (im.width * im.height)
    return alpha if 0.012 <= ratio <= 0.72 else None


def normalize(im: Image.Image, class_name: str) -> tuple[Image.Image, str]:
    im = im.convert("RGBA")
    mask = extract_background_mask(im)
    if mask is not None:
        bbox = mask.getbbox()
        if bbox is None:
            raise ValueError("empty foreground mask")
        cropped = mask.crop(bbox)
        cropped.thumbnail((OPTICAL, OPTICAL), Image.Resampling.LANCZOS)
        out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        foreground = Image.new("RGBA", cropped.size, (245, 248, 252, 255))
        foreground.putalpha(cropped)
        out.alpha_composite(foreground,
                            ((SIZE - cropped.width) // 2,
                             (SIZE - cropped.height) // 2))
        return out, "mask"

    original_alpha = im.getchannel("A")
    bbox = original_alpha.getbbox()
    if not bbox:
        raise ValueError("image is entirely transparent")
    cropped_alpha = original_alpha.crop(bbox)
    # A transparent stroke-only logo may safely be normalized as white ink.
    # A solid round/square icon plate is not a logo mask: preserve its details.
    has_exterior_transparency = original_alpha.getextrema()[0] < 32
    coverage = sum(count for level, count in enumerate(cropped_alpha.histogram())
                   if level >= 128) / (cropped_alpha.width * cropped_alpha.height)
    if has_exterior_transparency and 0.015 <= coverage < 0.58:
        cropped_alpha.thumbnail((OPTICAL, OPTICAL), Image.Resampling.LANCZOS)
        foreground = Image.new("RGBA", cropped_alpha.size, (245, 248, 252, 255))
        foreground.putalpha(cropped_alpha)
        out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        out.alpha_composite(foreground,
                            ((SIZE - cropped_alpha.width) // 2,
                             (SIZE - cropped_alpha.height) // 2))
        return out, "mask"
    trimmed = im.crop(bbox)
    gray = ImageOps.grayscale(trimmed.convert("RGB"))
    enhanced = ImageOps.autocontrast(gray, cutoff=1)
    enhanced = Image.blend(gray, enhanced, 0.60)
    detailed = Image.merge("RGBA", (enhanced, enhanced, enhanced,
                                   trimmed.getchannel("A")))
    detailed.thumbnail((OPTICAL, OPTICAL), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.alpha_composite(detailed,
                        ((SIZE - detailed.width) // 2,
                         (SIZE - detailed.height) // 2))
    return out, "grayscale"


def normalize_one(item: dict, cache: Path) -> dict:
    source = resolve_source(item)
    if not source:
        return {}
    content = source.read_bytes()
    if len(content) > MAX_BYTES:
        return {}
    key = hashlib.sha256(
        VERSION.encode() + b"\0" +
        str(item.get("className", "")).encode() + b"\0" + content
    ).hexdigest()[:32]
    target = cache / (key + ".png")
    if not target.is_file():
        rendered, _ = normalize(load_source(source),
                                str(item.get("className", "")))
        cache.mkdir(parents=True, exist_ok=True, mode=0o700)
        fd, tempname = tempfile.mkstemp(prefix=".icon-", suffix=".png",
                                        dir=cache)
        try:
            with os.fdopen(fd, "wb") as stream:
                rendered.save(stream, format="PNG", optimize=True)
                stream.flush()
                os.fsync(stream.fileno())
            os.replace(tempname, target)
        finally:
            if os.path.exists(tempname):
                os.unlink(tempname)
    return {"url": target.as_uri()}


def normalize_batch(data: list) -> dict:
    out = {}
    for item in data[:100]:
        if not isinstance(item, dict):
            continue
        key = str(item.get("key", ""))
        if not key or len(key) > 160:
            continue
        try:
            out[key] = normalize_one(item, cache_directory())
        except (OSError, ValueError, subprocess.SubprocessError,
                Image.DecompressionBombError) as exc:
            print(f"workspace icon {key}: {type(exc).__name__}",
                  file=sys.stderr)
            out[key] = {}
    return {"icons": out}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--batch-json", required=True)
    args = parser.parse_args()
    try:
        data = json.loads(args.batch_json)
        if not isinstance(data, list):
            raise ValueError("batch must be an array")
        print(json.dumps(normalize_batch(data), separators=(",", ":")))
    except (json.JSONDecodeError, ValueError):
        print('{"icons":{}}')
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
