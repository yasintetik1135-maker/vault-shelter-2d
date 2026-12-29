#!/usr/bin/env python3
"""Validate Phase 0 JSON data schemas, asset manifest, and SVG well-formedness."""

from pathlib import Path
import json
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent


def validate_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def main() -> int:
    errors: list[str] = []

    rooms = validate_json(ROOT / "data" / "rooms.json")
    if not rooms.get("rooms"):
        errors.append("data/rooms.json must define at least one room.")

    items = validate_json(ROOT / "data" / "items.json")
    if not items.get("items"):
        errors.append("data/items.json must define at least one item.")

    manifest = validate_json(ROOT / "assets_manifest.json")
    manifest_paths = set()
    for entry in manifest.get("assets", []):
        rel = entry["path"]
        manifest_paths.add(rel)
        full = ROOT / rel
        if not full.is_file():
            errors.append(f"Manifest asset missing on disk: {rel}")
            continue
        if full.suffix.lower() == ".svg":
            try:
                ET.parse(full)
            except ET.ParseError as exc:
                errors.append(f"Invalid SVG XML in {rel}: {exc}")

    # Verify every SVG on disk is registered in assets_manifest.json
    for svg_file in sorted((ROOT / "assets" / "svg").glob("*.svg")):
        rel = svg_file.relative_to(ROOT).as_posix()
        if rel not in manifest_paths:
            errors.append(f"Unregistered SVG not in assets_manifest.json: {rel}")

    if errors:
        for err in errors:
            print(f"[ERROR] {err}", file=sys.stderr)
        return 1

    print(
        f"[OK] Validated {len(rooms['rooms'])} rooms, {len(items['items'])} items, "
        f"and {len(manifest_paths)} SVG assets."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
