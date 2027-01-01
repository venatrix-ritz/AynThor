# Bottom screens for Android ports

Second-screen companions on stock Android. Built files, keys and game files stay out of this repo.

## Fallout: New Vegas
[FNVDS](https://github.com/EdJones01/FNVDS) (GPL-3.0) by EdJones01, a Pip-Boy for the lower display, made to work with [Fallout Android](https://github.com/ttom795/Fallout_Android) 0.10.9, which loads xNVSE 6.4.9 plugins. Original FNVDS needs the Windows game in GameNative.

`fallout-new-vegas/android-port.patch` applies to FNVDS `129df1f` and stays under GPL-3.0.

| Change | Why |
|---|---|
| Plugin and app talk over two files in `<game>/FNVDS` when TCP fails | The port's public source answers every socket call as if the network is down |
| Plugin is linked statically | kNVSE 47 is built that way and is known to work in the port |
| Memory checks work without `ReadProcessMemory` | The port's public source has no such function |
| Slow lists take turns, and the plugin works only while the app is connected | The port interprets plugin code, and all of this runs on the game's main thread |
| The app finds the game folder and moves itself to the second display | One tap is enough |

`FNVDS.log` in `Data/NVSE/Plugins` shows which link is in use and, once a minute, what the plugin costs ("FNVDS pace").

Build: `build-plugin.bat FNVDS_DIR NVSE_DIR OUT` ([xNVSE](https://github.com/xNVSE/NVSE) 6.4.9, Visual Studio 2022) and `build-app.sh FNVDS_DIR KEYSTORE OUT`. Install: `setup.sh SERIAL FILES`.

Tests: `tests/host.cpp` loads the plugin outside the game, `tests/LinkTest.java` is the other end. Together they check the handshake, 4 MB map transfers by SHA-256, 3,000 commands in a row, and reconnecting. `tests/FakeGame.java` plays the game's end inside Android.

## Skyrim (2011)
`skyrim/` is an SKSE plugin for 1.9.32 plus an app, for [Skyrim Android](https://github.com/ttom795/Skyrim_Android) 0.70.2. The app shows [SkyrimWebMonitor](https://github.com/andreyvelsk/SkyrimWebMonitor) (MIT, by andreyvelsk) with `web/webmonitor.patch` for commit `5f0d641`. Its own plugin is 64-bit and only fits Special Edition, so this one is new, written against the public SKSE 1.7.3 headers.

Shows name, level, place, health, magicka, stamina, gold, carry weight and the whole inventory. A tap equips weapons, armour and arrows. No quests, map or magic, and potions can't be used from it: the headers give no proven way.

The app and the plugin use the same two-file link as Fallout, in `<game>/SkyrimDS`.

## Oxygen Not Included
[ONI Companion](https://github.com/project-barry/oni-companion) (MIT) by project-barry, made to work with [OxyDroid](https://github.com/udarmolota/OxyDroid) 0.1.2. It shows the colony, resources, buildings and the game's tools.

`oxygen-not-included/oxydroid.patch` applies to `0b7336c`. The mod now also looks for `/storage/emulated/0/ONICompanion`, because a native port has no Wine drives, and the app leaves the focus on the game's screen. `Patch.cs` makes the same mod change in the released 0.5.0 DLL, so no game files are needed to build it. The app builds with Gradle.

## Eden Duo
`eden-duo/setup.sh` installs [Eden Duo](https://github.com/igawa6/eden-duo) beside Eden, copies Eden's keys, firmware, settings and saves, and adds the companions. It copies the saves to the PC first, because the Tears of the Kingdom and Legends: Z-A companions change the running game.

## On the Thor
- Android gives the buttons to a whole screen. A companion that opens takes them, even with `FLAG_NOT_FOCUSABLE`, and the presses go nowhere. So the Skyrim, Fallout and Oxygen Not Included apps start an empty activity on the top screen each time they get them (`GiveFocusBackActivity`).
- The ports' clock ticks every millisecond, Windows' about every 15. Code that is fine on a PC can fail there: the link once took a time before reading the other side's sign of life, the unsigned difference wrapped, and it dropped every few seconds.
- Wayfinder's Controller > "Which screen the controller works on" must not be "Always Bottom": it then pulls the buttons down 0.4 s after every touch on the top screen.
- xNVSE and SKSE start switched off. Turn them on in the port's own Mods page, then tick the plugin; writing `launcher_ini.txt` alone doesn't do it.
- Skyrim's `Data` must be a real folder. If it is one link to another copy of the game, replace it with a folder of links first, or the plugin lands in that copy. `setup.sh` stops in that case.
- `adb push` can't write to a drive mounted from Linux or into another app's folder. The scripts go through `/data/local/tmp`.
- Eden Duo has to make its own folder before Eden's files are copied in, so `setup.sh` opens it once first.

## State on 2026-12-28
Everything here is installed on the Thor. The Fallout and Skyrim launchers say "Ready" with the plugins on, the companion apps open on the lower screen by themselves, and Eden Duo shows 3 of 4 games as supported. Oxygen Not Included still needs a Steam sign-in in OxyDroid and the mod added there.

No bottom screen has been checked with a real game running yet. The reworked setup scripts are syntax-checked only; the install itself was done step by step. Checked before that: the Fallout and Skyrim links between plugin and app on a PC, both apps in an Android 14 emulator with a second display against a stand-in game, and the Oxygen Not Included app the same way.
