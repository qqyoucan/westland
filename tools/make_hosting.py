#!/usr/bin/env python3
"""Build hosting pack from a web export: copy previous hosting dir
(wasm shards/loader), replace pck base64 shards + loader constants,
verify shard decode round-trip against the pck sha256."""
import base64, hashlib, os, re, shutil, sys

src_web, prev_hosting, out = sys.argv[1], sys.argv[2], sys.argv[3]
pck = open(os.path.join(src_web, "index.pck"), "rb").read()
if os.path.exists(out):
    shutil.rmtree(out)
shutil.copytree(prev_hosting, out)
assets = os.path.join(out, "assets")
for f in os.listdir(assets):
    if f.startswith("pck-b64-"):
        os.remove(os.path.join(assets, f))
# refresh engine js/worklets from the new export (same engine, safe)
for f in ["index.js", "index.audio.worklet.js",
          "index.audio.position.worklet.js", "index.icon.png",
          "index.apple-touch-icon.png", "index.png"]:
    p = os.path.join(src_web, f)
    if os.path.exists(p):
        shutil.copy(p, os.path.join(assets, f))
CHUNK = 3226512  # raw bytes per shard (multiple of 3)
chunk_bytes = []
parts = []
for i in range(0, len(pck), CHUNK):
    seg = pck[i:i + CHUNK]
    b64 = base64.b64encode(seg).decode()
    parts.append(b64)
    js = ('window.__PCK_B64_PARTS=window.__PCK_B64_PARTS||[];'
          f'window.__PCK_B64_PARTS[{len(parts)-1}]="{b64}";\n')
    name = f"pck-b64-{len(parts)-1}.js"
    open(os.path.join(assets, name), "w").write(js)
    chunk_bytes.append(len(js.encode()))
# verify round-trip
back = b"".join(base64.b64decode(p) for p in parts)
assert back == pck, "pck shard round-trip mismatch"
sha = hashlib.sha256(pck).hexdigest()
html_path = os.path.join(out, "index.html")
html = open(html_path).read()
html = re.sub(r"var PCK_BYTES = \d+;", f"var PCK_BYTES = {len(pck)};", html)
html = re.sub(r"var PCK_CHUNK_BYTES = \[[0-9, ]+\];",
              "var PCK_CHUNK_BYTES = [" + ", ".join(map(str, chunk_bytes)) + "];",
              html)
open(html_path, "w").write(html)
total = sum(os.path.getsize(os.path.join(dp, f))
            for dp, _, fs in os.walk(out) for f in fs)
print(f"pck_bytes={len(pck)} sha256={sha} shards={len(parts)} "
      f"hosting_total={total} download_mb={total/1e6:.1f}")
