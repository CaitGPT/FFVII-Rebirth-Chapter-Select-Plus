"""Make the steps page's pictures: each step's own Story picture in Chapter Select's faded circle (owner, 2026-11-30:
"use the exact same layout that the vanilla game uses to display the chapter images - with the fading out circle").

    python -I tools/make_billboards.py --legacy <retoc to-legacy dir of the step pictures>
        --mask <legacy U_Com_Billboard_ChapterSelect_06.uexp> --steps <step<TAB>picture list> --out <dir> [--size 512]

Vanilla Chapter Select draws each chapter's painting (1024x1024 BC7) whose alpha is the faded circle; a step's Story
picture (600x600 BC7, the image in its top 600x338, black below) has no alpha, so it filled the panel square. For each
step this takes the picture's image rows, crops the middle square, scales it to --size, and gives it the circle alpha of
Chapter 6's painting (scaled to --size). Writes <out>/png/U_Com_Billboard_CSP_<step>.png and <out>/texture-spec.json for
the editor import (import_texture.py: BC7, UI group, no mipmaps, as the game's billboards). Nothing goes into the repo.
"""
import argparse
import json
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import billboard_dds  # noqa: E402

TEXCONV = r"D:\FF7RebirthModding\Tools\DirectXTex\texconv.exe"
PREFIX = "U_Com_Billboard_CSP_"
GAME_DIR = "/Game/Menu/Billboard/Common"


def rgba_dds(img: np.ndarray) -> bytes:
    h, w = img.shape[:2]
    flags = 0x1 | 0x2 | 0x4 | 0x1000 | 0x8  # caps, height, width, pixelformat, pitch
    head = struct.pack("<4sI", b"DDS ", 124) + struct.pack("<IIIIII", flags, h, w, w * 4, 0, 1) + b"\0" * 44
    head += struct.pack("<II4sIIIII", 32, 0x41, b"\0\0\0\0", 32, 0xFF, 0xFF00, 0xFF0000, 0xFF000000)
    head += struct.pack("<IIIII", 0x1000, 0, 0, 0, 0)
    return head + np.ascontiguousarray(img, dtype=np.uint8).tobytes()


def texconv(args, cwd):
    r = subprocess.run([TEXCONV, "-nologo", "-y", *args], cwd=cwd, capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(f"texconv failed: {r.stdout[-400:]} {r.stderr[-400:]}")


def decode(uexp: Path, work: Path, name: str) -> np.ndarray:
    data = uexp.read_bytes()
    w, h, start, size = billboard_dds.bc7_data(data)
    (work / f"{name}.bc7.dds").write_bytes(billboard_dds.dds_bc7(w, h, data[start:start + size]))
    texconv(["-m", "1", "-ft", "dds", "-f", "R8G8B8A8_UNORM", "-o", str(work / "rgba"), f"{name}.bc7.dds"], work)
    raw = (work / "rgba" / f"{name}.bc7.dds").read_bytes()
    return np.frombuffer(raw[-(w * h * 4):], dtype=np.uint8).reshape(h, w, 4).copy()


def resize(img: np.ndarray, size: int, work: Path, name: str, height: int | None = None) -> np.ndarray:
    height = height or size
    (work / f"{name}.crop.dds").write_bytes(rgba_dds(img))
    texconv(["-m", "1", "-w", str(size), "-h", str(height), "-if", "CUBIC", "-ft", "dds", "-f", "R8G8B8A8_UNORM",
             "-o", str(work / "sized"), f"{name}.crop.dds"], work)
    raw = (work / "sized" / f"{name}.crop.dds").read_bytes()
    return np.frombuffer(raw[-(size * height * 4):], dtype=np.uint8).reshape(height, size, 4).copy()


def box_blur(img: np.ndarray, r: int, passes: int = 3) -> np.ndarray:
    out = img.astype(np.float32)
    for _ in range(passes):
        for axis in (0, 1):
            pad = [(0, 0)] * out.ndim
            pad[axis] = (r + 1, r)
            c = np.cumsum(np.pad(out, pad, mode="edge"), axis=axis)
            n = out.shape[axis]
            hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
            lo = np.take(c, np.arange(0, n), axis=axis)
            out = (hi - lo) / (2 * r + 1)
    return out


def fit_band(band: np.ndarray, size: int, work: Path, name: str) -> np.ndarray:
    """The whole wide picture across the circle (owner, 2026-11-30: the middle-square crop left some pictures showing
    nothing), on a soft blurred copy of its middle that fills the circle above and below it."""
    h, w = band.shape[:2]
    fh = max(1, round(size * h / w))
    fg = resize(band, size, work, name + ".fg", fh).astype(np.float32)
    x0 = max(0, (w - h) // 2)
    bg = box_blur(resize(band[:, x0:x0 + h], size, work, name + ".bg"), max(4, size // 24)) * 0.85
    y0 = (size - fh) // 2
    feather = max(4, size // 32)
    ramp = np.ones(fh, dtype=np.float32)
    k = np.arange(feather, dtype=np.float32) / feather
    ramp[:feather] = k
    ramp[-feather:] = k[::-1]
    a = ramp[:, None, None]
    bg[y0:y0 + fh] = bg[y0:y0 + fh] * (1 - a) + fg * a
    return np.clip(bg, 0, 255).astype(np.uint8)


def image_rows(img: np.ndarray):
    """The first and last row that isn't black (the Story picture sits in the top rows of its square)."""
    lit = np.where(img[:, :, :3].astype(int).sum(axis=2).mean(axis=1) > 6)[0]
    return int(lit[0]), int(lit[-1]) + 1


def read_framing(path: Path) -> dict:
    """step -> ("crop", cx, cy, zoom) or ("band",), from data/picture_framing.tsv (comments and the header skipped)."""
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        cols = line.split("\t")
        if not line.strip() or line.startswith("#") or cols[0] == "step":
            continue
        if cols[1] == "crop":
            cx, cy, zoom = (float(c) for c in cols[2:5])
            if not (0 <= cx <= 1 and 0 <= cy <= 1 and 0 < zoom <= 1):
                raise SystemExit(f"{cols[0]}: framing out of range: {line}")
            out[cols[0]] = ("crop", cx, cy, zoom)
        elif cols[1] == "band":
            out[cols[0]] = ("band",)
        else:
            raise SystemExit(f"{cols[0]}: unknown fit {cols[1]!r}")
    return out


def crop_square(width: int, height: int, cx: float, cy: float, zoom: float):
    """The square (side, x0, y0) of a width x height picture centred at (cx, cy) with side zoom x height, kept inside."""
    side = max(1, min(width, round(zoom * height)))
    x0 = min(max(0, round(cx * width - side / 2)), width - side)
    y0 = min(max(0, round(cy * height - side / 2)), height - side)
    return side, x0, y0


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--legacy", type=Path, required=True)
    p.add_argument("--mask", type=Path, required=True)
    p.add_argument("--steps", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--size", type=int, default=512)
    p.add_argument("--fit", choices=("band", "crop"), default="band",
                   help="band: the whole picture across the circle (default); crop: the middle square")
    p.add_argument("--framing", type=Path,
                   help="data/picture_framing.tsv: each step's hand-picked framing; overrides --fit for listed steps")
    a = p.parse_args()
    framing = read_framing(a.framing) if a.framing else {}
    a.out = a.out.resolve()
    work = a.out / "work"
    png = a.out / "png"
    for d in (work, work / "rgba", work / "sized", png):
        d.mkdir(parents=True, exist_ok=True)
    mask_img = decode(a.mask, work, "mask")
    mask = resize(np.dstack([mask_img[:, :, 3]] * 4), a.size, work, "mask")[:, :, 0]
    files = {f.stem.lower(): f for f in a.legacy.rglob("*.uexp")}
    spec, report = [], []
    for line in a.steps.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        step, picture = line.strip().split("\t")
        src = files.get(picture.lower())
        if not src:
            raise SystemExit(f"{step}: {picture} not extracted")
        img = decode(src, work, step)
        top, bottom = image_rows(img)
        h = bottom - top
        x0 = max(0, (img.shape[1] - h) // 2)
        frame = framing.get(step)
        if frame and frame[0] == "crop":
            side, x0, y0 = crop_square(img.shape[1], h, *frame[1:])
            out = resize(img[top + y0:top + y0 + side, x0:x0 + side], a.size, work, step)
            how = f"crop {side} at x {x0} y {y0} (framing)"
        elif frame or a.fit == "band":
            out = fit_band(img[top:bottom], a.size, work, step)
            how = "band" + (" (framing)" if frame else "")
        else:
            out = resize(img[top:bottom, x0:x0 + h], a.size, work, step)
            how = f"square {h} from x {x0}"
        out[:, :, 3] = mask
        name = PREFIX + step
        (work / f"{name}.dds").write_bytes(rgba_dds(out))
        texconv(["-m", "1", "-ft", "png", "-f", "R8G8B8A8_UNORM", "-o", str(png), f"{name}.dds"], work)
        spec.append({"source": str(png / f"{name}.png"), "gamePath": f"{GAME_DIR}/{name}", "srgb": True,
                     "compression": "TC_BC7", "lodGroup": "TEXTUREGROUP_UI", "noAlpha": False, "mipGen": "TMGS_NO_MIPMAPS"})
        report.append(f"{step}\t{picture}\timage rows {top}-{bottom}\t{how}")
    (a.out / "texture-spec.json").write_text(json.dumps({"textures": spec}, indent=1), encoding="utf-8")
    (a.out / "report.tsv").write_text("\n".join(report) + "\n", encoding="utf-8")
    print(f"{len(spec)} pictures -> {png}")


if __name__ == "__main__":
    main()
