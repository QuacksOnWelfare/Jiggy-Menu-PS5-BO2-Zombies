<p align="center">
  <img src="assets/banner.png" alt="Jiggy Menu v1.0 – PS5 Remaster by Airxzia, firmware 14.42" width="100%">
</p>

<h1 align="center">Jiggy Menu v1.0 – PS5 Remaster</h1>
<p align="center">Black Ops 2 Zombies mod menu for jailbroken PS5 · By Airxzia</p>

<h2 align="center">Tested on PS5 firmware 14.42</h2>
<p align="center">Other firmware versions have not been tested.</p>

<p align="center"><a href="https://github.com/QuacksOnWelfare/Jiggy-Menu-PS5-BO2-Zombies/releases/tag/v1.0"><b>Download v1.0</b></a> · <a href="https://discord.com/invite/4gRcYtTQ5c"><b>Join the Discord</b></a></p>

## About

Jiggy Menu v1.0 – PS5 Remaster is a pure remake of the classic Xbox 360 Jiggy Menu for **Black Ops 2 Zombies** on jailbroken PS5. Load it from Payload Manager, start Zombies and play. No PC and no game file edits are needed.

<!-- YOUTUBE_LINK: replace with the video URL -->
<p align="center">
  <a href="https://www.youtube.com/@PLACEHOLDER"><img src="assets/youtube-thumbnail.png" alt="Watch the Jiggy Menu v1.0 showcase" width="100%"></a>
</p>
<!-- YOUTUBE_LINK: replace with the video URL -->
<p align="center">
  <b>Watch the Jiggy Menu v1.0 showcase</b><br><br>
  <a href="https://www.youtube.com/@PLACEHOLDER"><img src="https://img.shields.io/badge/Watch%20on%20YouTube-FF0000?style=for-the-badge&amp;logo=youtube&amp;logoColor=white" alt="Watch on YouTube"></a>
</p>

## Screenshots

<table align="center">
  <tr>
    <td align="center" width="50%">
      <a href="assets/screenshots/jiggy-main-mods-god-mode.jpg"><img src="assets/screenshots/jiggy-main-mods-god-mode.jpg" alt="Jiggy Menu Main Mods with God Mode enabled beside the Pack-a-Punch machine" width="100%"></a>
      <br>
      <sub><b>Main Mods — God Mode enabled</b></sub>
    </td>
    <td align="center" width="50%">
      <a href="assets/screenshots/jiggy-main-menu-blue-purple.jpg"><img src="assets/screenshots/jiggy-main-menu-blue-purple.jpg" alt="Jiggy Menu main menu with the blue and purple theme" width="100%"></a>
      <br>
      <sub><b>Main menu — blue and purple theme</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <a href="assets/screenshots/jiggy-main-menu-gold-theme.jpg"><img src="assets/screenshots/jiggy-main-menu-gold-theme.jpg" alt="Jiggy Menu main menu with the gold theme and Menu Settings highlighted" width="100%"></a>
      <br>
      <sub><b>Menu colour themes — gold theme</b></sub>
    </td>
    <td align="center" width="50%">
      <a href="assets/screenshots/jiggy-main-menu-town.jpg"><img src="assets/screenshots/jiggy-main-menu-town.jpg" alt="Jiggy Menu main menu overlooking Town" width="100%"></a>
      <br>
      <sub><b>Main menu — overlooking Town</b></sub>
    </td>
  </tr>
</table>

## Features

- **20 submenus and 200+ options**, including God Mode, UFO/Noclip, Jetpack, Pack-a-Punch, all perks, modded bullets, spawnables, zombie controls and trolling.
- **Works on all Zombies maps.** Tested on Town and Transit.
- **Built for split-screen co-op and LAN parties.** The host can share the menu with other players in game.
- **No PC needed** when using the release ELF.

**Submenus:** Main Mods · Gangsta Mods · Points & Perks · Visions · Weapons · Player Effects · Game Settings · Messages · Aimbots · Bullets · Models · Power-Ups · Spawnables · Zombie Controls · Trolling · Host Only · Menu Settings · Clients Menu · All Clients · Credits

### Access levels

Only the host can give or remove menu access. This applies to split-screen players and LAN players alike. Players without access do not see the welcome banner.

| Level | Tag |
| --- | --- |
| Verified | `[VER]` |
| VIP | `[VIP]` |
| Admin | `[ADM]` |
| Host | `[HOST]` |

## Controls

| Button | Action |
| --- | --- |
| **L2 + R3** | Open the menu |
| **D-pad** | Scroll |
| **Hold L2 / R2** | Auto-scroll |
| **X** | Select |
| **O (Circle)** | Back |

## Requirements

- Jailbroken PS5, tested on **firmware 14.42**
- Black Ops 2 Zombies, **PPSA34502 v01.011** (retail copy)
- [Payload Manager](https://github.com/itsPLK/ps5-payload-manager) or a PS5 ELF loader
- [ps5debug-NG](https://github.com/Pharaoh2k/ps5debug-NG)

## Installation

1. Download **`jiggy-menu.elf`** from the [v1.0 release](https://github.com/QuacksOnWelfare/Jiggy-Menu-PS5-BO2-Zombies/releases/tag/v1.0).
2. Close Black Ops 2 if it is already running.
3. Make sure ps5debug-NG is running.
4. Send or launch `jiggy-menu.elf` through **Payload Manager**, or send it to your PS5's ELF loader.
5. Wait for the notification saying Jiggy Menu is waiting for BO2 Zombies, then **start Zombies**.
6. Once the notification says Jiggy Menu is loaded, enter a Zombies match and press **L2 + R3**.

When you close Zombies, the payload exits, and you can launch it again for your next session. If something goes wrong, the log is saved on the console at `/data/jiggy-menu/log.txt`.

SHA-256 of the v1.0 release `jiggy-menu.elf`:

```text
db5dc8a57f399a00fef1a62bc9000f3505afbcafd62a5d0b774679f6ec958d22
```

## How it was built

- The menu is written in **GSC**, Call of Duty's game script language (the same as the original 360 menus), compiled for the PS5 version of BO2.
- The loader is a **PS5 payload written in C**, built with the open-source [PS5 payload SDK](https://github.com/ps5-payload-dev/sdk) and the [Zig](https://ziglang.org/) compiler.
- You send the payload through Payload Manager. It waits for Zombies to start, finds the game's built-in `_clientids.gsc` script in memory, and swaps in the Jiggy script using kernel debug memory access, so the game loads the menu as its own script.
- No PC and no game file edits needed to use the release.

## Repository layout

| Path | Contents |
| --- | --- |
| `payload/` | C payload source and build script |
| `gsc/jiggy_menu_source.gsc` | Readable menu source |
| `gsc/jiggy_menu_ps5.gsc` | Compiled PS5 menu script embedded in the payload |
| `tools/convert_ps5.py` | Converts compiled T6 PC GSC into the PS5 format |
| `tools/build_sdk_zig.py` | Builds the required PS5 payload SDK components with Zig |

## Build from source

These steps are for Linux. Install Git, Python 3, GNU `ar` (binutils) and **Zig 0.13**, and make sure `zig` is on your PATH.

### 1. Get the source and SDK

```bash
git clone https://github.com/QuacksOnWelfare/Jiggy-Menu-PS5-BO2-Zombies.git
cd Jiggy-Menu-PS5-BO2-Zombies

git clone https://github.com/ps5-payload-dev/sdk.git ../ps5-payload-sdk-src
git -C ../ps5-payload-sdk-src checkout ca939c8d983adfce23df9d58d803695452424e3b
python3 tools/build_sdk_zig.py ../ps5-payload-sdk-src ../ps5-payload-sdk
```

If you already have an installed PS5 payload SDK, you can point `PS5_PAYLOAD_SDK` to it instead.

### 2. Build the payload

```bash
export PS5_PAYLOAD_SDK=../ps5-payload-sdk
./payload/build.sh
```

The output is `build/jiggy-menu.elf`. The build embeds the included `gsc/jiggy_menu_ps5.gsc`, so you don't need a GSC compiler unless you want to change the menu.

| Environment variable | Default | Purpose |
| --- | --- | --- |
| `PS5_PAYLOAD_SDK` | `../ps5-payload-sdk` | Installed PS5 payload SDK |
| `ZIG` | `zig` | Zig executable |
| `OUT_DIR` | `build/` in the repository | Build output directory |
| `GSC_FILE` | `gsc/jiggy_menu_ps5.gsc` | Converted PS5 script to embed |

### 3. Change and recompile the menu (optional)

Edit `gsc/jiggy_menu_source.gsc`. Compile it with [gsc-tool](https://github.com/xensik/gsc-tool), then convert the result:

```bash
mkdir -p build/gsc/maps/mp/gametypes_zm
cp gsc/jiggy_menu_source.gsc build/gsc/maps/mp/gametypes_zm/_clientids.gsc
(cd build/gsc && gsc-tool -m comp -g t6 -s pc maps/mp/gametypes_zm/_clientids.gsc)
python3 tools/convert_ps5.py build/gsc/compiled/t6/_clientids.gsc gsc/jiggy_menu_ps5.gsc gsc/jiggy_menu_source.gsc
./payload/build.sh
```

The converter's standalone self-test uses `gsc-tool` from your PATH, or the executable set in `GSCTOOL`. Keep HUD font scales at 1.0 or higher; the converter rejects smaller values because they render incorrectly on PS5.

## Coming soon

A **Multiplayer version is coming soon!**

## Credits

- **JiggyMods**, creator of the original Xbox 360 Jiggy Menu that this remake is based on ([v4.2 source](https://github.com/Fuwn/jiggy), [source release thread](https://cabconmodding.com/threads/black-ops-2-jiggy-v4-3-pc-version-mod-menu-free-download.2624/)). This PS5 port is an independent fan project and is not affiliated with or endorsed by JiggyMods.
- [ps5-payload-dev](https://github.com/ps5-payload-dev/sdk) for the PS5 payload SDK.
- The [Zig](https://ziglang.org/) project and the developers of gsc-tool.
- PS5 Remaster by **Airxzia**.

## Discord

Join the Discord for updates and support: **https://discord.com/invite/4gRcYtTQ5c**

## Disclaimer

For **offline and LAN use only, on your own console**. Not for online cheating. This project was developed and tested using a **retail copy** of the game under a valid licence. No piracy was used, and this project does not support or condone piracy.

This is an unofficial fan project, not affiliated with or endorsed by Activision, Treyarch or Sony. Call of Duty, Black Ops and PlayStation are trademarks of their respective owners. Use at your own risk.

## License

[GNU General Public License v3.0](LICENSE) or later (`GPL-3.0-or-later`).
