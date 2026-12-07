"""Give each muscle group in the anatomy GLB its own material.

The source model (Innerscene, CC0) uses one shared "muscle" material for all
157 muscle meshes, so they can't be tinted separately. This copies that
material once per app muscle group (named "group:<id>") and points each
muscle's muscle-material primitives at its group's copy. Geometry, textures
and everything else are unchanged.

Usage: python split_materials.py in.glb out.glb
"""
import copy
import json
import struct
import sys

# Keyword (lower-case, matched against the mesh name) -> app muscle group id.
# Checked in order; first match wins.
GROUPS = [
    ("pectoralis", "chest"),
    ("deltoid", "shoulders"),
    ("trapezius", "traps"),
    ("latissimus", "lats"),
    ("erector", "lowerBack"),
    ("biceps femoris", "hamstrings"),
    ("semimembranosus", "hamstrings"),
    ("semitendinosus", "hamstrings"),
    ("biceps brachii", "biceps"),
    ("brachialis", "biceps"),
    ("triceps", "triceps"),
    ("brachioradialis", "forearms"),
    ("carpi", "forearms"),
    ("extensor digitorum", "forearms"),
    ("palmaris", "forearms"),
    ("pronator", "forearms"),
    ("thenar", "forearms"),
    ("rectus abdominis", "abs"),
    ("external oblique", "obliques"),
    ("serratus", "obliques"),
    ("gluteus", "glutes"),
    ("tensor fasciae", "glutes"),
    ("rectus femoris", "quads"),
    ("vastus", "quads"),
    ("sartorius", "quads"),
    ("adductor", "quads"),
    ("gracilis", "quads"),
    ("gastrocnemius", "calves"),
    ("soleus", "calves"),
    ("tibialis anterior", "calves"),
    ("fibularis", "calves"),
]

src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    magic, version, _ = struct.unpack("<4sII", f.read(12))
    json_len, json_type = struct.unpack("<II", f.read(8))
    gltf = json.loads(f.read(json_len))
    rest = f.read()  # the BIN chunk header + data, untouched

materials = gltf["materials"]
muscle_index = next(i for i, m in enumerate(materials) if m.get("name", "").endswith("muscle"))

group_material = {}
assigned = {}
for mesh in gltf["meshes"]:
    name = mesh.get("name", "").lower()
    if "tendon" in name:
        continue
    group = next((g for key, g in GROUPS if key in name), None)
    if group is None:
        continue
    if group not in group_material:
        m = copy.deepcopy(materials[muscle_index])
        m["name"] = f"group:{group}"
        materials.append(m)
        group_material[group] = len(materials) - 1
    for prim in mesh["primitives"]:
        if prim.get("material") == muscle_index:
            prim["material"] = group_material[group]
    assigned.setdefault(group, []).append(mesh["name"])

text = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
text += b" " * ((4 - len(text) % 4) % 4)  # JSON chunk must be 4-byte aligned
total = 12 + 8 + len(text) + len(rest)
with open(dst, "wb") as f:
    f.write(struct.pack("<4sII", magic, version, total))
    f.write(struct.pack("<II", len(text), json_type))
    f.write(text)
    f.write(rest)

for g, names in sorted(assigned.items()):
    print(f"{g:11s} {len(names):3d}  e.g. {names[0]}")
unassigned = [m["name"] for m in gltf["meshes"]
              if all(p.get("material") in (muscle_index, None) for p in m["primitives"])
              and "tendon" not in m["name"].lower()]
print("left as plain muscle:", ", ".join(sorted({n.replace('Left ', '').replace('Right ', '') for n in unassigned})))
print("wrote", dst, total, "bytes")
