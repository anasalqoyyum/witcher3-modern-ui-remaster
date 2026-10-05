# Witcher 3 Modern UI mods for Remastered

Three unpacked PC mod packages, their Next-Gen inputs, and the tools used to migrate them. REDkit is not required for these conversions. ZIP archives are excluded from Git.

| Package | Validation status |
| --- | --- |
| Modern Compass Navigation (Remaster) | Preview 2 confirmed working in-game by the owner |
| Modern Loot Notifications (Remaster) | Hook signatures, localization and package contents checked; in-game testing pending |
| Modern Quest Tracker (Remaster) | Hook signatures, localization and package contents checked; in-game testing pending |

## Installation

Copy `mods` and `bin` from each desired Remaster package into the game directory. Read that package's README for menu registration and checks. Remove the older installed mod folder first, especially Loot Notifications: its obsolete `scripts/game/player/r4Player.ws` must not remain installed. Install Remaster packages only; `sources/next-gen` holds rebuild inputs.

Compass and Loot contain the same combined HUD payload, despite differences in bundle headers. Their localization IDs and lookup keys do not conflict with each other or Quest Tracker.

## Repository contents

- `Modern ... (Remaster)/`: installable directories, bundled UI assets, scripts, settings, translations, installation notes and migration reports.
- `sources/next-gen/`: original `mods` and `bin` inputs for all three mods.
- `tools/`: Python migration scripts, the new loot-feed hook, original documentation templates, and codec attribution.
- `docs/`: migration findings and links to upstream references.

The packages and their reports are preserved as generated. Compass's report and original documentation predate the owner's successful runtime test; the status table above records the later confirmation. Package reports contain local paths from the original migration environment.

## Rebuild

Use Python 3.10 or newer. The tools use only the standard library. With uv, run from the repository root, replacing the game path with your Remastered installation:

```sh
uv run --no-project python tools/migrate_remastered.py --game-root '/path/to/The Witcher 3'
uv run --no-project python tools/migrate_other_mods.py --game-root '/path/to/The Witcher 3'
uv run --no-project python tools/verify_packages.py
```

The generators inspect installed game scripts to verify wrapped method signatures, read the original inputs, and write unpacked packages and ZIPs into ignored `build/`. They do not install files into the game. Existing output is never overwritten: use a fresh `--output` for Compass or `--output-root` for the other two. Compass also accepts `--source` for an alternate Next-Gen input directory.

To verify a rebuild against the tracked packages:

```sh
uv run --no-project python tools/verify_packages.py --rebuilt-root build
```

This checks recorded payload hashes, UTF-8 scripts and XML, v164 localization, translated menu keys, cross-mod localization conflicts, and rebuilt payload equality. It does not compile WitcherScript or test UI behavior. The original templates under `tools/` retain their original working-directory commands; use the commands above for this repository layout.

## References and rights

See [migration notes](docs/MIGRATION.md), [reference sources](docs/REFERENCES.md), and [codec notices](tools/THIRD_PARTY_NOTICES.md). Original mod and game asset rights remain with their respective authors. No blanket license is assigned to these packages. The original Loot input includes its old player-script override. Unrelated installed game scripts and external reference repositories are not vendored.
