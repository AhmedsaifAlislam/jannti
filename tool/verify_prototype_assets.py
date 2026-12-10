#!/usr/bin/env python3
"""Validate the bundled floating-island GLBs before the Flutter build."""
import json
import pathlib
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
PUBSPEC = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
EXPECTED = (
    "assets/3d/floating_moss_1.glb",
    "assets/3d/floating_moss_2.glb",
    "assets/3d/floating_meadow_1.glb",
)

errors = []
for relative in EXPECTED:
    path = ROOT / relative
    if relative not in PUBSPEC:
        errors.append(f"{relative}: missing from pubspec.yaml")
        continue
    if not path.is_file():
        errors.append(f"{relative}: file is missing")
        continue
    data = path.read_bytes()
    if len(data) < 20:
        errors.append(f"{relative}: GLB is shorter than its header")
        continue
    magic, version, declared_length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2:
        errors.append(f"{relative}: invalid GLB header ({magic!r}, v{version})")
        continue
    if declared_length != len(data):
        errors.append(f"{relative}: declared length {declared_length} != actual {len(data)}")
        continue
    json_length, json_type = struct.unpack_from("<II", data, 12)
    if json_type != 0x4E4F534A or 20 + json_length > len(data):
        errors.append(f"{relative}: invalid JSON chunk")
        continue
    try:
        document = json.loads(data[20 : 20 + json_length].decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        errors.append(f"{relative}: invalid glTF JSON: {exc}")
        continue
    if not document.get("scenes") or not document.get("nodes"):
        errors.append(f"{relative}: missing scene or node graph")
    if not document.get("meshes"):
        errors.append(f"{relative}: contains no meshes")
    print(f"OK {relative}: {len(data)} bytes, {len(document.get('meshes', []))} meshes, {len(document.get('nodes', []))} nodes")

if errors:
    print("\n".join(f"ERROR {item}" for item in errors), file=sys.stderr)
    raise SystemExit(1)
print(f"Prototype asset integrity: {len(EXPECTED)}/{len(EXPECTED)} passed")
