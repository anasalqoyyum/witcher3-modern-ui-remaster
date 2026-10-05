# Reference sources

Sources inspected during the migration. External documentation is linked rather than copied; vanilla game scripts are not included. Accessed October 2026.

- [Remastered modding migration guide](https://mod.io/g/the-witcher-3/r/what-does-the-remaster-mean-for-modding): text encoding, localization format, loose PC scripts and distribution constraints.
- [Lewis Remastered changelog](https://github.com/ElementaryLewis/The-Witcher-3-Remastered-Changelog): game script and resource changes. Reviewed Remastered refs `e026f253c8790ebcfe545188eb0ae77978dc1178` (5.00b), `214904d1349a26ee174a2c2f7721c5d73ba6357c` (5.00c), and tree `1d1fea99145196e3f758009709061f3abef5df3d`.
- [Lewis Next-Gen changelog](https://github.com/ElementaryLewis/Witcher-3-Next-Gen-Changelog/tree/e8a76234533a6a3f5928f55b0e6ea0e32b03539c): baseline comparison, including the original player's loot notification call.
- [Witcher3StringEditor codec](https://github.com/0x7A2C9E5D/Witcher3StringEditor/tree/0fad9ab88705cff2b357c0eca273f6b94c388b5b/Witcher3StringEditor.Serializers/W3Strings): container layout, obfuscation, sorting and count encoding. [Language constants](https://github.com/0x7A2C9E5D/Witcher3StringEditor/blob/0fad9ab88705cff2b357c0eca273f6b94c388b5b/Witcher3StringEditor.Contracts/Language.cs). MIT attribution is retained in `tools/THIRD_PARTY_NOTICES.md`.
- [w3strings-rust](https://github.com/Odashikonbu/w3strings-rust/tree/c785d7ee5d9f1d1b25249b0c5e4ed9aed7ae8e7b): additional format/count-reader comparison; no source is vendored.

The API review covered common map management, journal worlds, Flash imports, HUD/module lifecycle, quest HUD, picked-items HUD, input management, camera heading and game configuration callbacks. Installed game scripts supplied the final hook-signature checks.
