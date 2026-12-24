"""export every integration test edit with the baseline and the AVX2 modules
and compare the images: compare-all.py <darktable-cli> <tests> <shard> <shards>"""
import glob, os, re, subprocess, sys, tempfile
import cv2
import numpy as np

cli, tests, shard, shards = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
work = tempfile.mkdtemp()
bad = []

def export(image, xmp, level):
    out = os.path.join(work, level + ".png")
    if os.path.exists(out):
        os.remove(out)
    cmd = [cli, image, xmp, out, "--width", "2048", "--height", "2048", "--hq", "true",
           "--apply-custom-presets", "false", "--core", "--disable-opencl",
           "--library", ":memory:", "--configdir", os.path.join(work, "config"),
           "--cachedir", os.path.join(work, "cache"), "-d", "control",
           "--conf", "plugins/imageio/format/png/bpp=16",
           "--conf", "resourcelevel=reference"]
    env = dict(os.environ, DARKTABLE_CPU_LEVEL=level)
    try:
        r = subprocess.run(cmd, env=env, capture_output=True, timeout=600)
    except subprocess.TimeoutExpired:
        return None, "timeout"
    log = (r.stdout + r.stderr).decode(errors="replace")
    if ("x86-64-v3" in log) != (level == "avx2"):
        return None, "wrong modules loaded"
    if (" sse2 avx2 " in log) != (level == "avx2"):
        return None, "wrong header"
    if r.returncode or not os.path.exists(out):
        return None, f"exit code {r.returncode:#x}"
    return cv2.imread(out, cv2.IMREAD_UNCHANGED).astype(np.float32) / 257.0, None

edits = sorted(glob.glob(os.path.join(tests, "[0-9]*", "*.xmp")))[shard::shards]
for xmp in edits:
    name = os.path.basename(os.path.dirname(xmp))
    source = re.search(r'DerivedFrom="([^"]+)"', open(xmp, encoding="utf-8").read())
    image = os.path.join(tests, "images", source[1]) if source else ""
    if not os.path.isfile(image):
        print(f"{name:45s} skipped, no image", flush=True)
        continue
    a, error_a = export(image, xmp, "baseline")
    b, error_b = export(image, xmp, "avx2")
    if error_a or error_b:
        print(f"{name:45s} FAILED: baseline {error_a}, avx2 {error_b}", flush=True)
        bad.append(name)
        continue
    d = np.abs(a - b)
    over = 100.0 * np.mean(d.max(axis=2) > 1.0) if d.ndim == 3 else 100.0 * np.mean(d > 1.0)
    if over > 0.1:
        bad.append(name)
    print(f"{name:45s} max {d.max():7.3f} of 255, {over:8.4f}% of the pixels above 1"
          + ("  <-- DIFFERENT" if over > 0.1 else ""), flush=True)
print(f"{len(edits)} edits, {len(bad)} to look at: {' '.join(bad)}")
sys.exit(1 if bad else 0)
