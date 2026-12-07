"""Make every texture in a GLB a neutral clay grey and shrink it.

Keeps the fibre detail (luminance), drops the colour, lifts it to a light
clay tone, resizes to 1024 px and stores it as JPEG. The binary buffer is
repacked with the new image bytes; geometry is copied unchanged.

Usage: python -I retexture.py in.glb out.glb
"""
import io
import json
import struct
import sys

from PIL import Image, ImageOps

SIZE = 1024
# Per-image (by name fragment) target tone: (dark, light) grey for autocontrast mapping.
TONES = {
    "muscle": ((172, 168, 161), (212, 208, 200)),
    "tendon": ((196, 192, 184), (228, 225, 218)),
    "fascia": ((128, 124, 118), (170, 166, 159)),
}

src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    magic, version, _ = struct.unpack("<4sII", f.read(12))
    jl, jt = struct.unpack("<II", f.read(8))
    gltf = json.loads(f.read(jl))
    bl, bt = struct.unpack("<II", f.read(8))
    binary = f.read(bl)

views = gltf["bufferViews"]
blobs = [binary[v.get("byteOffset", 0): v.get("byteOffset", 0) + v["byteLength"]] for v in views]

for img in gltf["images"]:
    name = img.get("name", "")
    tone = next((t for k, t in TONES.items() if k in name), TONES["muscle"])
    pic = Image.open(io.BytesIO(blobs[img["bufferView"]])).convert("L")
    pic = pic.resize((SIZE, SIZE), Image.LANCZOS)
    pic = ImageOps.autocontrast(pic, cutoff=1)
    pic = ImageOps.colorize(pic, black=tone[0], white=tone[1])
    out = io.BytesIO()
    pic.save(out, "JPEG", quality=88, optimize=True)
    blobs[img["bufferView"]] = out.getvalue()
    img["mimeType"] = "image/jpeg"
    print(f"{name}: -> {len(out.getvalue()) // 1024} KB")

# Repack the buffer, keeping each view 4-byte aligned.
packed = bytearray()
for v, blob in zip(views, blobs):
    packed += b"\0" * ((4 - len(packed) % 4) % 4)
    v["byteOffset"] = len(packed)
    v["byteLength"] = len(blob)
    packed += blob
packed += b"\0" * ((4 - len(packed) % 4) % 4)
gltf["buffers"][0]["byteLength"] = len(packed)

text = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
text += b" " * ((4 - len(text) % 4) % 4)
total = 12 + 8 + len(text) + 8 + len(packed)
with open(dst, "wb") as f:
    f.write(struct.pack("<4sII", magic, version, total))
    f.write(struct.pack("<II", len(text), jt))
    f.write(text)
    f.write(struct.pack("<II", len(packed), bt))
    f.write(packed)
print("wrote", dst, round(total / 1024 / 1024, 1), "MB")
