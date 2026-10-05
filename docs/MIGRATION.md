# Migration findings

## Common conversion

Scripts and settings XML are converted from UTF-16 to UTF-8. Localization containers move from v162/v163 UTF-16 to v164 UTF-8, preserving strings, language keys, IDs and original lookup hashes. The writer sorts obfuscated IDs and lookup hashes and verifies decoded content after conversion. PC packages enable loose scripts. Existing cooked UI assets are retained.

## Compass

Remastered journal worlds and current map areas use `name` rather than integer area IDs. The migration keeps names when calling map APIs, uses `NameToFlashUInt` for integer facts, handles invalid and `AN_Undefined` worlds, and changes the cache prefix to `MCN6_RM_`. Preview 2 resolved the reported launch-time type errors and was confirmed working by the owner.

## Loot Notifications

The old full Next-Gen `r4Player.ws` override is omitted. A small wrapper around `CR4HudModuleLootFeed.AddItemToQueue` sends notifications to the existing custom HUD, falling back to the native feed when the custom notification function cannot handle them. This preserves Remastered player inventory behavior.

Five missing menu lookup aliases are added in every language: `mln_pos_x`, `mln_pos_y`, `mln_scale`, `mln_max`, and `mln_hold`. Existing localized strings supply the labels. Original strings and keys are retained.

## Quest Tracker

Its area API calls already pass the current area directly. Conversion requires UTF-8 scripts/XML and v164 strings; no equivalent integer-to-name rewrite was needed. Three wrapped method signatures were checked against the installed game.

## Validation evidence

All packages contain 17 language tables. Compass has 5,236 localized strings, Loot has 425, and Quest Tracker has 1,241. Original inputs remained unchanged during generation. Hook declarations match the inspected Remastered installation, whose executable reported version `5.0.0.1044392`.

Compass and Loot bundles each contain `gameplay/gui_new/swf/hud/hud_pickeditemsinfo.redswf`. Decompressing their resources showed identical embedded SWF payloads. Their differing bundle headers do not represent different HUD implementations.

An independent C# readback using the pinned Witcher3StringEditor codec checked localization contents during migration. Its count reader required a correction for these inputs: the first count byte carries six data bits and continuation flag 0x40; subsequent bytes carry seven data bits and continuation flag 0x80. The Python converter implements that layout. The temporary C# audit harness is not needed to build or use the mods; the maintained package verifier is included in `tools/`.

Loot and Quest Tracker still need game launch, menu, rendering and gameplay checks. No REDkit rebuild or WitcherScript compilation was performed by the migration tools.
