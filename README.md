# ChooChoo

[![Tests](https://github.com/sebastian-x86/choochoo/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/sebastian-x86/choochoo/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-GPL--3.0--only-blue)](LICENSE)
[![CurseForge version](https://img.shields.io/curseforge/v/1921776)](https://www.curseforge.com/wow/addons/choochoo-follow)
[![CurseForge downloads](https://img.shields.io/curseforge/dt/1921776)](https://www.curseforge.com/wow/addons/choochoo-follow)

Follow train addon for **WoW Forever** (Interface 16001).

- **Follow me!** – ask your group to follow you (train button, key binding or `/choo req`).
- **Accept** – a WoW-style dialog appears for allowed senders (any combination of group members, guild members and friends – default: friends – or nobody). `FollowUnit` is protected in the Forever client, so following runs through a secure `/follow` button: click **Follow** in the dialog, use the key binding, or a macro with `/click ChooChooFollowButton`.
- **Chain mode** – new followers attach to the last wagon instead of the locomotive.
- **Break alerts** – sound and on-screen warning when somebody in your train stops following, plus a distance warning before WoW drops the follow (~28 yd). The wagon that falls behind or loses the train is warned too (can be switched off).
- **Train display** – small movable frame in three styles: stylised locomotive and wagons, boxes with names, or a minimal row with initials only (maximum length adjustable). It can grow right, left or from the centre. Optionally shown outside a group; disabling the display does not disable following or alerts. Wagons in class colours (default) or state colours. Border/background, train length and header buttons can be switched off; optionally hidden in combat. Couplings grow longer with distance, turn orange past the warning distance and red (with a gap) when broken. Trains longer than 10 wagons are shown as an excerpt (locomotive, last wagon, you and your neighbours, every break) with "+N" boxes for the rest. Its header has **Decouple**, **Follow me!**, **Follow target** and **Follow again** buttons. Mouse buttons and modifiers for following a wagon, requesting followers and decoupling are individually configurable. By default: left-click a wagon to follow, right-click a wagon behind you to decouple it, right-click the locomotive to decouple all wagons behind you, and left-click your own wagon or the frame for **Follow me!**. In combat only colours and couplings update; wagons move after combat (secure buttons).
- **Decouple** – WoW does not let anyone stop someone else's follow, so the wagons behind you (or one wagon, by clicking it) get an alert with a **Stop** button (secure `/follow player`; also available as key binding or `/click ChooChooStopButton`). The intended stop does not raise a break alert and the coupling turns grey.
- **Key bindings** (*Key Bindings → AddOns → ChooChoo*): Follow me!, accept / follow again, follow target, stop following, decouple all.
- **Train emote** – your character does the `/train` emote when somebody couples on behind you (max. every 10 s, can be switched off).
- **Confirmation sounds** – distinct short sounds when a follow request or decoupling request is sent; controlled by the sound option.
- Options in *ESC → Options → AddOns → ChooChoo* (tabs: General, Train display, Alerts); minimap and addon compartment clicks open the options. All options can be reset to defaults; positions are retained.

Only players using ChooChoo are part of the train (the addons talk to each other via addon messages).

## License

ChooChoo's own source and generated media are licensed under GPL-3.0-only; see
`LICENSE`. Embedded third-party libraries have their own licensing terms.

ChooChoo uses an unmodified copy of
[LibDataBroker-1.1](https://github.com/tekkub/libdatabroker-1-1) for its
minimap integration. Its repository has no license file, and its
[CurseForge listing](https://www.curseforge.com/wow/addons/libdatabroker-1-1)
states "All Rights Reserved". Permission to redistribute it remains unconfirmed.

## Commands

| Command | Action |
|---|---|
| `/choo req [name]` | Request follow (whole group or one player) |
| `/click ChooChooFollowButton` | Accept request / follow again (macro; slash commands cannot start following) |
| `/choo decouple [name]` | Ask all wagons behind you (or one wagon) to stop following |
| `/choo debug` | Toggle debug output in chat (also in the options) |
| `/choo train` | Show/hide train display |
| `/choo options` | Open options |
| `/choo status` | Print known follow states |

## Issues

Roadmap, bugs and outstanding verification are tracked in
[GitHub Issues](https://github.com/sebastian-x86/choochoo/issues).
Hiding the train display in combat has been verified in game.

## Beta release preparation

The planned first version is `0.1.0-beta`; see `CHANGELOG.md`. Release
verification is tracked in [issue #9](https://github.com/sebastian-x86/choochoo/issues/9).

GitHub Actions runs the Lua mock tests and luacheck on pushes and pull requests.
The release workflow runs the same checks before packaging. A manual run of
**Package and release** saves a test package as a workflow artifact without
uploading; pushing an annotated version tag such as `0.1.0-beta` triggers an
upload to CurseForge.
Add the CurseForge API token as the repository Actions secret `CF_API_KEY` before
releasing; never commit the token. The BigWigsMods packager replaces
`@project-version@` from the tag.

## Development

- Libraries are fetched by the CurseForge packager (`.pkgmeta`). For local testing they are placed in `Libs/` (git-ignored).
- Lint: `luacheck .`; mock tests: `lua5.1 tests/options.lua` and `lua5.1 tests/behavior.lua`.
- Train textures (`Media/*.tga`) are generated by `python3 scripts/make_media.py` (no dependencies).
- Deploy to the local client: `scripts/deploy.sh` (override target with `WOW_ADDONS=...`).
- `tools/FollowTest` is a small probe addon used to check the client API; it is not packaged.
