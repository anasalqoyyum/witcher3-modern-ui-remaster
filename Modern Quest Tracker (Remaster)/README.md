# Modern Quest Tracker, Remaster PC

Scripts, settings XML, and all localization containers have been converted for Remastered. In-game compilation and rendering still need testing. The cooked quest UI bundle is unchanged.

The three wrapped HUD/configuration methods match the installed game's declarations. Quest distance already passes the current area directly into `GetWorldPathFromAreaType`, so it supports Remastered's name-based area API without the integer conversions needed by Compass Navigation.

## Install and test

1. Close the game and replace the older installed `modQuestTracker` folder with this package's copy.
2. Copy the package's `bin` folder into the game directory. Use manual PC installation.
3. If your game has a renderer menu file list, add `modQuestTracker.xml;` once. Otherwise check whether the settings menu appears before creating legacy file lists.
4. Launch and check for script errors. Check the tracked quest title, objectives, highlighted objective, counters, and distance. Test changes of quest, completion, combat visibility, Witcher senses, riding, layout settings, fast travel, and save/reload.
5. If the developer console is already enabled, `questtrackerinfo` reports the host module and storage status.
6. Test together with Compass Navigation and Loot Notifications, especially whether the tracked quest display returns to the selected quest after compass scanning.

The Next-Gen source package and installed game files were not modified. `migration-report.json` records file hashes, conversions, and hooks checked against the installed game.

Rebuild from the Compass project's tools with Python 3.10+ and uv:

```sh
uv run --no-project python tools/migrate_other_mods.py \
  --game-root '/mnt/e/Games/Steam/steamapps/common/The Witcher 3'
```

The generator uses the existing standalone localization converter and refuses to overwrite generated packages. Use `--output-root` with a new directory when rebuilding. No REDkit installation is required for this build.
