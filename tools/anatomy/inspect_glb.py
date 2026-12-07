"""Print the structure of a GLB file: meshes, materials, node names, sizes."""
import json
import struct
import sys

path = sys.argv[1]
with open(path, "rb") as f:
    magic, version, length = struct.unpack("<4sII", f.read(12))
    chunk_len, chunk_type = struct.unpack("<II", f.read(8))
    gltf = json.loads(f.read(chunk_len))

print("version", version, "bytes", length)
print("asset", gltf.get("asset"))
print("scenes", len(gltf.get("scenes", [])), "nodes", len(gltf.get("nodes", [])),
      "meshes", len(gltf.get("meshes", [])), "materials", len(gltf.get("materials", [])),
      "textures", len(gltf.get("textures", [])), "images", len(gltf.get("images", [])))
print("extensions used", gltf.get("extensionsUsed"))

tris = 0
acc = gltf.get("accessors", [])
for m in gltf.get("meshes", []):
    for p in m["primitives"]:
        if "indices" in p:
            tris += acc[p["indices"]]["count"] // 3
print("triangles", tris)

print("\nMATERIALS:")
for i, mat in enumerate(gltf.get("materials", [])):
    pbr = mat.get("pbrMetallicRoughness", {})
    print(i, mat.get("name"), pbr.get("baseColorFactor"), "tex" if "baseColorTexture" in pbr else "")

print("\nMESHES (name: primitives, material ids):")
for i, m in enumerate(gltf.get("meshes", [])):
    mats = [p.get("material") for p in m["primitives"]]
    print(i, m.get("name"), len(m["primitives"]), mats)

print("\nNODES with mesh:")
for n in gltf.get("nodes", []):
    if "mesh" in n:
        print(" ", n.get("name"), "-> mesh", n["mesh"])
