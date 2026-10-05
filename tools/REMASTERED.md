# Modern Compass Navigation, Remastered PC preview

This package converts the Next-Gen 1.1.5 scripts, settings XML, and localization containers for Remastered. It has not been tested in the game. The cooked compass UI bundle and metadata store are copied unchanged.

Preview 2 also fixes the world/area type errors reported when launching preview 1. Quest worlds now use `name`, matching Remastered's journal API. Areas remain names when passed to map APIs, and use `NameToFlashUInt` when stored or compared as integer facts. New `MCN6_RM_` cache keys prevent the old numeric area values from being reused. The quest marker cache will rebuild.

The seven wrapped method signatures match the installed Remastered scripts. This checks their declarations, not compilation or runtime behavior. The host module, Flash imports, map-pin API, camera heading API, journal tracking methods, and `TrackQuest` input action are still present.

## Install and test

1. Close the game. Remove any older installed copy of `modModernCompassNavigation` before installing this preview. Keep the older copy elsewhere if you need to return to Next-Gen.
2. Copy this package's `mods` and `bin` folders into the game directory. Do not install both versions together.
3. Use the manual PC installation route. This package uses loose scripts and a settings menu; it is not a console or Mod Hub package.
4. If your installation has `dx11filelist.txt` or `dx12filelist.txt`, add `modCompassNavigation.xml;` once to the list for the renderer you use. If those files are absent, test whether the menu appears before adding legacy files. The inspected Remastered installation has neither list.
5. Launch the game and check for script compilation errors. Load a separate test save and check the compass and Options > Mods menu. Do not replace your only save during testing.
6. If the developer console is already enabled, run `compassinfo`. Look for `hostModule=yes` and `flash=yes`. `compassstart` retries host creation; `compassquests` reports the quest cache.
7. Check marker positions, camera rotation, menu changes, translated labels, weather/time, combat visibility, riding, and quick tracking. Test quest completion, a manual tracking change during scanning, fast travel, and save/reload. Quest scanning temporarily changes the tracked quest and must restore the player's selection.

The package retains the original mod identity and localization IDs. `info.json` enables loose scripts and marks the mod version as a preview. Its existing empty `gameVersion` field is preserved because a format conversion does not establish runtime compatibility.

`migration-report.json` records conversions, matched hooks, and source/output hashes. It explicitly records that runtime testing remains outstanding.

## Rebuild without REDkit

Run from the Next-Gen project using Python 3.10 or newer and uv:

```sh
uv run --no-project python tools/migrate_remastered.py \
  --game-root '/mnt/e/Games/Steam/steamapps/common/The Witcher 3'
```

The default output is `artifacts/ModernCompassNavigation-Remastered-PC-preview2`, plus a ZIP beside it. Use `--output` with a new directory to generate another preview. The generator refuses to overwrite existing packages and does not install anything into the game.

The converter uses Python's standard library. It writes v164 UTF-8 localization containers, preserves every string, ID, language key, and lookup hash, sorts stored IDs and lookup hashes for game lookup, and verifies decoded content after encoding. It leaves the Next-Gen package files unchanged.

Format references:

- [Remastered migration guide](https://mod.io/g/the-witcher-3/r/what-does-the-remaster-mean-for-modding)
- [Witcher3StringEditor codec source](https://github.com/0x7A2C9E5D/Witcher3StringEditor/tree/0fad9ab88705cff2b357c0eca273f6b94c388b5b/Witcher3StringEditor.Serializers/W3Strings)

## Remaining validation

No game launch or WitcherScript compilation was performed during conversion. The bundled `gameplay/gui_new/swf/hud/hud_pickeditemsinfo.redswf` asset still needs a rendering test on Remastered. If the compass does not render despite successful script compilation, inspect the asset and host module before changing script behavior.
