# ChooChoo

[![Tests](https://github.com/sebastian-x86/choochoo/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/sebastian-x86/choochoo/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-GPL--3.0--only-blue)](LICENSE)
[![CurseForge version](https://img.shields.io/curseforge/v/1921776)](https://www.curseforge.com/wow/addons/choochoo-follow)
[![CurseForge downloads](https://img.shields.io/curseforge/dt/1921776)](https://www.curseforge.com/wow/addons/choochoo-follow)

ChooChoo helps your group travel together as a follow train in **WoW Forever
1.60.1**. Players need ChooChoo installed to send and receive requests and
appear in the train.

## Installation

When a package is available, install [ChooChoo Follow on CurseForge](https://www.curseforge.com/wow/addons/choochoo-follow),
or extract an addon release ZIP into `World of Warcraft/_forever_/Interface/AddOns/`.
The resulting folder should contain `ChooChoo/ChooChoo.toc`. Restart the game
after installing a new addon.

GitHub's automatically generated source archives are not addon release ZIPs
and do not include the required libraries.

## Getting started

1. Open ChooChoo's options via the minimap button or **Esc → Options → AddOns
   → ChooChoo**.
2. In a group, click **Follow me!** in the train display to send a request.
3. Eligible players receive a dialog. Each player must click **Follow**, use
   the corresponding key binding, or use the follow macro to start following.

By default, requests from friends in your group are allowed. In the options you
can choose any combination of friends, guild members and group members, or
disable requests. Chain mode lets you follow the last wagon instead of the
locomotive.

## Features

- **Train display:** Choose a locomotive and wagons, named boxes, or a minimal
  row of initials. Move the display, choose its growth direction, and adjust
  its size, colours and visibility. Long trains show an excerpt around
  important wagons. During combat, wagon positions update after combat ends.
- **Alerts:** Receive a sound and on-screen warning when a follow breaks, and
  a distance warning when position information is available. The train display
  also shows the state of its couplings.
- **Decouple:** Ask one or more wagons behind you to stop following. They
  receive a request and can stop using its **Stop** button or their key
  binding; ChooChoo cannot stop another player's character automatically.
- **Controls:** Follow a wagon, request followers or ask wagons to decouple
  using the train display. Mouse buttons and modifiers are configurable.
  Additional key bindings are under **Key Bindings → AddOns → ChooChoo**.
- **Options:** Configure the minimap button, request permissions, sounds,
  optional train emote and combat visibility. Resetting options preserves
  display positions.

By default, left-click a wagon to follow it, right-click a wagon behind you to
request decoupling, or right-click the locomotive to request decoupling all
wagons behind you. Left-click your own wagon or the frame to request followers.
These mouse bindings can be changed in the options.

## Commands and macros

| Command | Action |
|---|---|
| `/choo req [name]` | Request followers from the group or one player |
| `/click ChooChooFollowButton` | Accept a request or follow again |
| `/choo decouple [name]` | Ask all wagons behind you, or one wagon, to stop following |
| `/click ChooChooStopButton` | Stop following |
| `/choo train` | Show or hide the train display |
| `/choo options` | Open options |
| `/choo status` | Show known follow states |
| `/choo debug` | Toggle diagnostic messages |

## Feedback and contributions

Report bugs and suggest features in [GitHub Issues](https://github.com/sebastian-x86/choochoo/issues).
For development and pull requests, see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

ChooChoo's own source and generated media are licensed under GPL-3.0-only; see
[`LICENSE`](LICENSE). Embedded third-party libraries have their own terms.
[LibDataBroker-1.1](https://github.com/tekkub/libdatabroker-1-1) has no license
file in its repository, and its [CurseForge listing](https://www.curseforge.com/wow/addons/libdatabroker-1-1)
states "All Rights Reserved". Permission to redistribute it remains unconfirmed.
