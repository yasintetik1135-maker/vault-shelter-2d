#!/usr/bin/env python3
"""Validate Phase 1 JSON data schemas, asset manifest, and PNG sprite integrity."""

from pathlib import Path
import json
import sys

ROOT = Path(__file__).resolve().parent.parent
PNG_SIG = b"\x89PNG\r\n\x1a\n"


def validate_json(path: Path) -> dict:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def main() -> int:
    errors: list[str] = []

    rooms = validate_json(ROOT / "data" / "rooms.json")
    if len(rooms.get("rooms", [])) < 7:
        errors.append("data/rooms.json must define vault_entrance + 6 buildable rooms.")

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
        if full.suffix.lower() == ".png":
            header = full.read_bytes()[:8]
            if header != PNG_SIG:
                errors.append(f"Invalid PNG header in {rel}")

    # Verify every PNG in assets/sprites is registered in assets_manifest.json
    sprites_dir = ROOT / "assets" / "sprites"
    for png_file in sorted(sprites_dir.glob("*.png")):
        rel = png_file.relative_to(ROOT).as_posix()
        if rel not in manifest_paths:
            errors.append(f"Unregistered PNG not in assets_manifest.json: {rel}")

    # Verify old SVGs are removed
    svg_dir = ROOT / "assets" / "svg"
    if svg_dir.exists() and list(svg_dir.glob("*.svg")):
        errors.append("Legacy assets/svg/ files must be removed in Phase 1 pixel-art overhaul.")

    if errors:
        for err in errors:
            print(f"[ERROR] {err}", file=sys.stderr)
        return 1

    print(
        f"[OK] Validated {len(rooms['rooms'])} rooms, {len(items['items'])} items, "
        f"and {len(manifest_paths)} pixel-art PNG assets."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
