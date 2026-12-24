import glob, os, re, shutil, subprocess, sys
import cv2, numpy as np
shard, shards = int(sys.argv[1]), int(sys.argv[2])
P = "package/lib/darktable/plugins/x86-64-v3"
xmp = glob.glob("tests/0103*/*.xmp")[0]
def run(x, level, tag):
    out = f"{tag}.png"
    if os.path.exists(out): os.remove(out)
    r = subprocess.run(["package/bin/darktable-cli.exe", "tests/images/mire1.cr2", x, out, "--width", "2048", "--height", "2048", "--hq", "true",
        "--apply-custom-presets", "false", "--core", "--disable-opencl", "--library", ":memory:", "--configdir", "cfg", "--cachedir", "cache",
        "--conf", "plugins/imageio/format/png/bpp=16", "--conf", "resourcelevel=reference"], env=dict(os.environ, DARKTABLE_CPU_LEVEL=level), capture_output=True)
    if not os.path.exists(out): print(tag, "FAILED", hex(r.returncode)); return None
    return cv2.imread(out, -1).astype(np.float32) / 257
def cmp(n, a, b):
    if a is None or b is None: return
    d = np.abs(a - b).max(2); print(f"RES {n:40s} max {d.max():7.2f} mean {d.mean():7.3f} over1 {100*(d>1).mean():6.2f}%", flush=True)
e = cv2.imread(glob.glob("tests/0103*/expected.png")[0], -1).astype(np.float32)
if e.max() > 255: e /= 257
b1 = run(xmp, "baseline", "b1"); a1 = run(xmp, "avx2", "a1")
if shard == 0:
    b2 = run(xmp, "baseline", "b2"); a2 = run(xmp, "avx2", "a2")
    cmp("baseline twice", b1, b2); cmp("avx2 twice", a1, a2)
    cmp("baseline vs expected", b1, e[:, :, :3]); cmp("avx2 vs expected", a1, e[:, :, :3])
    X = "tools/cpu-test/aa-both.xmp"
    cmp("no haze removal, no color mapping", run(X, "baseline", "c1"), run(X, "avx2", "c2"))
cmp("baseline vs avx2", b1, a1)
mods = sorted(set(re.findall(r'darktable:operation="([a-z0-9]+)"', open(xmp, encoding="utf-8").read())))[shard::shards]
shutil.move(P, "avx2-all"); os.mkdir(P)
for m in mods:
    f = f"lib{m}.dll"
    if not os.path.exists("avx2-all/" + f): continue
    shutil.copy("avx2-all/" + f, P); cmp("only " + m + " with avx2", b1, run(xmp, "avx2", "m")); os.remove(P + "/" + f)
