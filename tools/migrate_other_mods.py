"""Build Remastered PC packages for Loot Notifications and Quest Tracker."""

import argparse
import json
import re
import shutil
import zipfile
from pathlib import Path

from migrate_remastered import StringTable, hash_file, read_strings, write_strings
from xml.etree import ElementTree


TOOLS = Path(__file__).resolve().parent
PROJECTS = TOOLS.parent / "sources/next-gen"
MODS = [
    ("Modern Loot Notifications", "modModernLootNotifications", "LOOT_REMASTERED.md"),
    ("Modern Quest Tracker", "modQuestTracker", "QUEST_REMASTERED.md"),
]
HOOK_CLASSES = {
    "CR4HudModuleBase": "game/gui/hud/modules/hudModuleBase.ws",
    "CR4Game": "game/r4Game.ws",
    "CR4HudModuleLootFeed": "game/gui/hud/modules/hudModuleLootFeed.ws",
}
LOOT_MENU_KEYS = {
    "mln_pos_x": 2115678003,
    "mln_pos_y": 2115678004,
    "mln_scale": 2115678005,
    "mln_max": 2115678006,
    "mln_hold": 2115678007,
}


def read_text(data: bytes) -> str:
    return data.decode("utf-16" if data[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8-sig")


def check_hooks(text: str, game_root: Path) -> list[str]:
    checks = []
    pattern = r"\s*function\s+(\w+)\s*\(([^)]*)\)\s*(?::\s*(\w+))?"
    for annotation in re.finditer(r"@wrapMethod\(\s*(\w+)\s*\)", text):
        class_name = annotation[1]
        signature = re.match(pattern, text[annotation.end():])
        if not signature:
            raise ValueError(f"Invalid wrapper for {class_name}: expected function immediately after @wrapMethod")
        method, arguments, return_type = signature.groups()
        base = read_text((game_root / "content/content0/scripts" / HOOK_CLASSES[class_name]).read_bytes())
        found = re.search(r"\bfunction\s+" + method + r"\s*\(([^)]*)\)\s*(?::\s*(\w+))?", base)
        if not found or re.sub(r"\s", "", arguments) != re.sub(r"\s", "", found[1]) or (return_type or "void") != (found[2] or "void"):
            raise ValueError(f"Hook does not match Remastered: {class_name}.{method}")
        checks.append(f"{class_name}.{method}")
    return checks


def key_hash(key: str) -> int:
    value = 0
    for character in key:
        value = (value * 31 + ord(character)) & 0xFFFFFFFF
    return value


def add_loot_menu_keys(table: StringTable) -> StringTable:
    keys = dict(table.keys)
    string_ids = {string_id for string_id, text in table.strings}
    for key, string_id in LOOT_MENU_KEYS.items():
        if string_id not in string_ids:
            raise ValueError(f"Missing loot menu text: {string_id}")
        hashed = key_hash(key)
        if hashed in keys and keys[hashed] != string_id:
            raise ValueError(f"Conflicting loot menu key: {key}")
        keys[hashed] = string_id
    return StringTable(table.version, table.language_key, table.strings, tuple(keys.items()))


def build(title: str, mod_name: str, readme: str, game_root: Path, output_root: Path | None) -> Path:
    source = PROJECTS / f"{title} (Next-Gen v4.0.x)"
    output = (output_root or source / "artifacts") / f"{title} (Remaster)"
    archive = output.with_suffix(".zip")
    if output.exists() or archive.exists():
        raise FileExistsError(f"Package already exists: {output}")
    inputs = sorted(path for folder in ("mods", "bin") for path in (source / folder).rglob("*") if path.is_file())
    original_hashes = {str(path.relative_to(source)): hash_file(path) for path in inputs}
    conversions = []
    hooks = []
    removed_scripts = []
    for path in inputs:
        relative = path.relative_to(source)
        if mod_name == "modModernLootNotifications" and relative.as_posix().endswith("scripts/game/player/r4Player.ws"):
            removed_scripts.append(str(relative))
            continue
        target = output / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        data = path.read_bytes()
        if path.suffix in (".ws", ".xml"):
            text = read_text(data)
            if mod_name == "modModernLootNotifications":
                text = text.replace('<Entry varId="MLNPosY" value="60"/>', '<Entry varId="MLNPosY" value="50"/>')
                text = text.replace("'MLNPosY', \"60\"", "'MLNPosY', \"50\"")
                text = text.replace("'MLNPosY', 60,", "'MLNPosY', 50,")
            if path.suffix == ".xml":
                text = text.replace('encoding="UTF-16"', 'encoding="UTF-8"', 1)
                ElementTree.fromstring(text)
            else:
                hooks.extend(check_hooks(text, game_root))
            target.write_bytes(text.encode("utf-8"))
            conversions.append({"file": str(relative), "conversion": "UTF-8"})
        elif path.suffix == ".w3strings":
            before = read_strings(data)
            expected = add_loot_menu_keys(before) if mod_name == "modModernLootNotifications" else before
            encoded = write_strings(expected)
            after = read_strings(encoded)
            if before.language_key != after.language_key or sorted(before.strings) != sorted(after.strings) or sorted(expected.keys) != sorted(after.keys):
                raise ValueError(f"Localization content changed: {path}")
            target.write_bytes(encoded)
            conversions.append({"file": str(relative), "conversion": "v164 UTF-8", "strings": len(before.strings), "original_keys": len(before.keys), "output_keys": len(after.keys), "content_preserved": True})
        elif path.name == "info.json":
            info = json.loads(data)
            info["version"] += "-remaster"
            info["useLooseScripts"] = True
            target.write_text(json.dumps(info, indent=4) + "\n", encoding="utf-8")
        else:
            shutil.copyfile(path, target)
    if mod_name == "modModernLootNotifications":
        text = (TOOLS / "modModernLootHooks.ws").read_text()
        hooks.extend(check_hooks(text, game_root))
        target = output / f"mods/{mod_name}/content/scripts/local/modModernLootHooks.ws"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")
    for path in inputs:
        if hash_file(path) != original_hashes[str(path.relative_to(source))]:
            raise RuntimeError(f"Source changed during generation: {path}")
    shutil.copyfile(TOOLS / readme, output / "README.md")
    report = {
        "target": "PC Remastered, loose scripts, manual installation",
        "game_root_checked": str(game_root),
        "hooks_verified": hooks,
        "removed_scripts": removed_scripts,
        "added_localization_keys": LOOT_MENU_KEYS if mod_name == "modModernLootNotifications" else {},
        "conversions": conversions,
        "source_sha256": original_hashes,
        "output_sha256": {str(path.relative_to(output)): hash_file(path) for path in sorted(output.rglob("*")) if path.is_file()},
        "runtime_tested": False,
    }
    (output / "migration-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as package:
        for path in sorted(output.rglob("*")):
            if path.is_file():
                package.write(path, path.relative_to(output))
    return archive


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-root", required=True, type=Path)
    parser.add_argument("--output-root", type=Path, default=TOOLS.parent / "build", help="Use a new output folder when rebuilding packages")
    args = parser.parse_args()
    for title, mod_name, readme in MODS:
        print(f"Created {build(title, mod_name, readme, args.game_root, args.output_root)}")


if __name__ == "__main__":
    main()
