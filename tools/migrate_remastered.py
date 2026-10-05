"""Generate a PC Remastered preview without changing the Next-Gen package.

The localization format implementation references the MIT-licensed
Witcher3StringEditor codec. Attribution is in THIRD_PARTY_NOTICES.md.
"""

import argparse
import hashlib
import json
import re
import shutil
import struct
import zipfile
from dataclasses import dataclass
from pathlib import Path
from xml.etree import ElementTree


LANGUAGE_MAGIC = {
    0: 0,
    0x24987354: 0x21793217,
    0x75886138: 0x42791159,
    0x43975139: 0x79321793,
    0x18796651: 0x42387566,
    0x23863176: 0x75921975,
    0x42378932: 0x67823218,
    0x45931894: 0x12375973,
    0x54834893: 0x59825646,
    0x83496237: 0x73946816,
    0x63481486: 0x42386347,
    0x18632176: 0x16875467,
}


@dataclass(frozen=True)
class StringTable:
    version: int
    language_key: int
    strings: tuple[tuple[int, str], ...]
    keys: tuple[tuple[int, int], ...]


def read_count(data: bytes, offset: int) -> tuple[int, int]:
    first = data[offset]
    offset += 1
    value = first & 0x3F
    shift = 6
    if first & 0xC0:
        while True:
            byte = data[offset]
            offset += 1
            value |= (byte & 0x7F) << shift
            if not byte & 0x80:
                break
            shift += 7
    if value > 0xFFFFFFFF:
        raise ValueError("w3strings section count exceeds uint32")
    return value, offset


def write_count(value: int) -> bytes:
    first = value & 0x3F
    value >>= 6
    result = bytearray([first | (0x40 if value else 0)])
    while value:
        byte = value & 0x7F
        value >>= 7
        result.append(byte | (0x80 if value else 0))
    return bytes(result)


def crypt_text(data: bytes, magic: int, unit: int) -> bytes:
    length = len(data) // unit
    key = (magic >> 8) & 0xFFFF
    result = bytearray(data)
    for index in range(length):
        character_key = (length + 1) * key
        result[index * unit] ^= character_key & 0xFF
        if unit == 2:
            result[index * unit + 1] ^= (character_key >> 8) & 0xFF
        key = ((key << 1) | (key >> 15)) & 0xFFFF
    return bytes(result)


def read_strings(data: bytes) -> StringTable:
    if data[:4] != b"RTSW":
        raise ValueError("Expected a w3strings container")
    version, head_key = struct.unpack_from("<IH", data, 4)
    if version not in (162, 163, 164):
        raise ValueError(f"Unsupported w3strings version {version}")
    language_key = (head_key << 16) | struct.unpack_from("<H", data, len(data) - 2)[0]
    magic = LANGUAGE_MAGIC[language_key]
    unit = 1 if version == 164 else 2
    count, position = read_count(data, 10)
    entries = [struct.unpack_from("<III", data, position + index * 12) for index in range(count)]
    position += count * 12
    key_count, position = read_count(data, position)
    keys = tuple(
        (key_hash, string_id ^ magic)
        for key_hash, string_id in struct.iter_unpack("<II", data[position:position + key_count * 8])
    )
    position += key_count * 8
    buffer_count, position = read_count(data, position)
    if position + buffer_count * unit != len(data) - 2:
        raise ValueError("w3strings buffer length does not match the container")
    strings = []
    for string_id, offset, length in entries:
        if offset + length > buffer_count:
            raise ValueError("w3strings entry extends beyond its text buffer")
        start = position + offset * unit
        raw = crypt_text(data[start:start + length * unit], magic, unit)
        strings.append((string_id ^ magic, raw.decode("utf-8" if unit == 1 else "utf-16-le")))
    return StringTable(version, language_key, tuple(strings), keys)


def write_strings(table: StringTable) -> bytes:
    magic = LANGUAGE_MAGIC[table.language_key]
    buffer = bytearray()
    entries = []
    for string_id, text in sorted(table.strings, key=lambda entry: entry[0] ^ magic):
        raw = text.encode("utf-8")
        entries.append((string_id ^ magic, len(buffer), len(raw)))
        buffer.extend(crypt_text(raw, magic, 1))
        buffer.append(0)
    result = bytearray(b"RTSW" + struct.pack("<IH", 164, table.language_key >> 16))
    result.extend(write_count(len(entries)))
    for entry in entries:
        result.extend(struct.pack("<III", *entry))
    result.extend(write_count(len(table.keys)))
    for key_hash, string_id in sorted(table.keys):
        result.extend(struct.pack("<II", key_hash, string_id ^ magic))
    result.extend(write_count(len(buffer)))
    result.extend(buffer)
    result.extend(struct.pack("<H", table.language_key & 0xFFFF))
    return bytes(result)


def check_hooks(source: Path, game: Path) -> list[dict[str, str]]:
    scripts = game / "content/content0/scripts"
    classes = {
        "CR4HudModuleBase": "game/gui/hud/modules/hudModuleBase.ws",
        "CR4HudModuleQuests": "game/gui/hud/modules/hudModuleQuests.ws",
        "CR4Game": "game/r4Game.ws",
    }
    hooks = (source / "mods/modModernCompassNavigation/content/scripts/local/modCompassHooks.ws").read_text(encoding="utf-16")
    checks = []
    pattern = r"@wrapMethod\(\s*(\w+)\s*\)\s*function\s+(\w+)\s*\(([^)]*)\)\s*(?::\s*(\w+))?"
    for class_name, method, arguments, return_type in re.findall(pattern, hooks):
        relative = classes[class_name]
        base = (scripts / relative).read_text(encoding="utf-8-sig")
        found = re.search(r"\bfunction\s+" + method + r"\s*\(([^)]*)\)\s*(?::\s*(\w+))?", base)
        if not found or re.sub(r"\s", "", arguments) != re.sub(r"\s", "", found[1]) or (return_type or "void") != (found[2] or "void"):
            raise ValueError(f"Remastered hook signature mismatch: {class_name}.{method}")
        checks.append({"method": f"{class_name}.{method}", "game_script": relative, "status": "signature matches"})
    return checks


def hash_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def migrate_shared_script(text: str) -> str:
    replacements = [
        ("var world\t: int;", "var world\t: name;", 1),
        ("world == 0", "( !IsNameValid( world ) || world == 'AN_Undefined' )", 2),
        ("area = manager.GetCurrentArea();", "area = NameToFlashUInt( manager.GetCurrentArea() );", 3),
        ("manager.GetWorldPathFromAreaType( area )", "manager.GetWorldPathFromAreaType( manager.GetCurrentArea() )", 1),
        ('"MCN5_"', '"MCN6_RM_"', 1),
        ("'MCNOffsetY', \"40\", true", "'MCNOffsetY', \"10\", true", 1),
    ]
    for before, after, expected_count in replacements:
        if text.count(before) != expected_count:
            raise ValueError(f"Unexpected Next-Gen script contents for migration: {before}")
        text = text.replace(before, after)
    return text


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-root", required=True, type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--source", type=Path, default=Path(__file__).resolve().parent.parent / "sources/next-gen/Modern Compass Navigation (Next-Gen v4.0.x)")
    args = parser.parse_args()
    source = args.source
    output = args.output or Path(__file__).resolve().parent.parent / "build/Modern Compass Navigation (Remaster)"
    archive = output.with_suffix(".zip")
    if output.exists() or archive.exists():
        raise FileExistsError("Choose a new --output path; existing packages are never overwritten")
    hooks = check_hooks(source, args.game_root)
    inputs = sorted(path for folder in ("mods", "bin") for path in (source / folder).rglob("*") if path.is_file())
    original_hashes = {str(path.relative_to(source)): hash_file(path) for path in inputs}
    conversions = []
    for path in inputs:
        target = output / path.relative_to(source)
        target.parent.mkdir(parents=True, exist_ok=True)
        data = path.read_bytes()
        if path.suffix in (".ws", ".xml"):
            text = data.decode("utf-16")
            if path.name == "modCompassShared.ws":
                text = migrate_shared_script(text)
            if path.suffix == ".xml":
                text = text.replace('encoding="UTF-16"', 'encoding="UTF-8"', 1)
                text = text.replace('<Entry varId="MCNOffsetY" value="40"/>', '<Entry varId="MCNOffsetY" value="10"/>', 1)
                ElementTree.fromstring(text)
            target.write_bytes(text.encode("utf-8"))
            conversions.append({"file": str(path.relative_to(source)), "conversion": "UTF-16 to UTF-8"})
        elif path.suffix == ".w3strings":
            before = read_strings(data)
            encoded = write_strings(before)
            after = read_strings(encoded)
            if before.language_key != after.language_key or sorted(before.strings) != sorted(after.strings) or sorted(before.keys) != sorted(after.keys):
                raise ValueError(f"Localization content changed: {path}")
            target.write_bytes(encoded)
            conversions.append({"file": str(path.relative_to(source)), "conversion": "v162/v163 to v164 UTF-8", "strings": len(before.strings), "keys": len(before.keys), "content_preserved": True})
        elif path.name == "info.json":
            info = json.loads(data)
            info["version"] += "-remastered-preview2"
            info["useLooseScripts"] = True
            target.write_text(json.dumps(info, indent=4) + "\n", encoding="utf-8")
        else:
            shutil.copyfile(path, target)
    for path in inputs:
        if hash_file(path) != original_hashes[str(path.relative_to(source))]:
            raise RuntimeError(f"Source changed during generation: {path}")
    shutil.copyfile(Path(__file__).resolve().parent / "REMASTERED.md", output / "README.md")
    report = {
        "target": "PC Remastered preview, loose scripts",
        "game_root_checked": str(args.game_root),
        "hooks": hooks,
        "conversions": conversions,
        "script_changes": [
            "Use name-typed quest worlds and recognize empty/AN_Undefined worlds",
            "Encode current area names as integer IDs for FactsSet/FactsQuerySum",
            "Pass the current area name to GetWorldPathFromAreaType",
            "Use MCN6_RM_ cache keys to separate name-based area IDs from old numeric areas",
            "Set the default vertical offset to 10 to avoid overlapping the breath UI",
        ],
        "source_sha256": original_hashes,
        "output_sha256": {str(path.relative_to(output)): hash_file(path) for path in sorted(output.rglob("*")) if path.is_file()},
        "runtime_tested": False,
        "remaining_checks": ["Game script compilation", "Compass UI rendering", "Menu loading and translated labels", "Quest scan restores tracking", "Quick tracking", "Fast travel and save/reload"],
    }
    (output / "migration-report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as package:
        for path in sorted(output.rglob("*")):
            if path.is_file():
                package.write(path, path.relative_to(output))
    print(f"Created {archive}")
    print(f"Verified {len(hooks)} hook signatures; converted {len(conversions)} files")


if __name__ == "__main__":
    main()
