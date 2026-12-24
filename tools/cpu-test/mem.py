import glob, os, re, subprocess, sys
import cv2, numpy as np
def run(test, level, tag):
    xmp = glob.glob(f"tests/{test}*/*.xmp")[0]
    img = "tests/images/" + re.search(r'DerivedFrom="([^"]+)"', open(xmp, encoding="utf-8").read())[1]
    out = tag + ".png"
    if os.path.exists(out): os.remove(out)
    r = subprocess.run(["package/bin/darktable-cli.exe", img, xmp, out, "--width", "2048", "--height", "2048", "--hq", "true",
        "--apply-custom-presets", "false", "--core", "--disable-opencl", "--library", ":memory:", "--configdir", "cfg", "--cachedir", "cache",
        "-d", "pipe", "-d", "tiling", "-d", "verbose", "--conf", "plugins/imageio/format/png/bpp=16", "--conf", "resourcelevel=" + level],
        env=dict(os.environ, DARKTABLE_CPU_LEVEL="baseline"), capture_output=True)
    log = (r.stdout + r.stderr).decode(errors="replace").splitlines()
    print("RES", test, level, tag, hex(r.returncode & 0xffffffff), flush=True)
    for l in [l for l in log if "requirements" in l or "tile=" in l][:3]: print("RES    ", l.strip()[:200], flush=True)
    return cv2.imread(out, -1).astype(np.float32) / 257 if os.path.exists(out) else None
for level in ("reference", "default"): run("0164", level, "x")
for level in ("reference", "default"):
    a = [run("0103", level, f"r{i}") for i in range(5)]
    for i in range(1, 5):
        d = np.abs(a[0] - a[i]).max(2)
        print(f"RES 0103 {level} run 0 vs {i}: max {d.max():.2f}, over 1: {100*(d>1).mean():.2f}%", flush=True)
