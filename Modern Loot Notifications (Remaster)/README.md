# Modern Loot Notifications, Remaster PC

Scripts, settings XML, and all localization containers have been converted for Remastered. In-game compilation and rendering still need testing.

The original mod changed one notification call inside a full Next-Gen `r4Player.ws`. This package removes that outdated player script and wraps Remastered's `CR4HudModuleLootFeed.AddItemToQueue` instead. Item notifications go to the existing modern loot UI when its host is available. The original loot-feed method handles them when the modern host cannot be acquired. Remastered's player inventory, key, and alchemy behavior remains in its original player script.

The cooked UI bundle is unchanged. Its embedded UI payload matches the Compass Navigation bundle and contains both the compass and modern loot handlers.

Five missing menu lookup keys were added for position, size, maximum notifications, and display time. They point to the existing translated strings in every language. All original strings, IDs, and lookup keys are preserved.

## Install and test

1. Close the game and remove the older installed `modModernLootNotifications` folder. This step removes the obsolete `scripts/game/player/r4Player.ws`; copying over the old folder would leave it behind.
2. Copy the package's `mods` and `bin` folders into the game directory. Use manual PC installation.
3. If your game has a renderer menu file list, add `modModernLootNotifications.xml;` once. Otherwise check whether the settings menu appears before creating legacy file lists.
4. Launch and check for script errors. Test picking up items, stacks of items, quest rewards, and loot during dialogue. Confirm notifications do not appear twice and the layout settings apply. Check keys still unlock nearby containers and alchemy upgrades still work.
5. Test together with Compass Navigation and Quest Tracker. The compass and loot mods share the same embedded UI payload; their scripts must both load.

The Next-Gen source package and installed game files were not modified. `migration-report.json` records file hashes, conversions, the removed player script, and the hook checked against the installed game.

Rebuild from the Compass project's tools with Python 3.10+ and uv:

```sh
uv run --no-project python tools/migrate_other_mods.py \
  --game-root '/mnt/e/Games/Steam/steamapps/common/The Witcher 3'
```

The generator uses the existing standalone localization converter and refuses to overwrite generated packages. Use `--output-root` with a new directory when rebuilding. No REDkit installation is required for this build.
