# CLAUDE.md

## Always commit and push

Claude runs on a remote development machine. The user can only test, review or try work once it is on GitHub, so:

- **Commit and push every finished piece of work without asking.** Don't stop at "want me to commit?" — just do it.
- Push straight to `main` on `origin`, not to a feature branch. From a worktree branch: `git fetch origin && git rebase origin/main && git push origin HEAD:main`.
- Commit in sensible steps as you go rather than one giant commit at the end, and push after each.
- Never add Claude as a co-author of a commit. Some older commits have a `Co-Authored-By: Claude` line; don't copy it.
- Never force-push or rewrite history that's already pushed unless the user asks.
- Pushing is the finish line. Don't open pull requests, or offer to, unless the user asks for one.

## Project

Godot 4.7 (standard build, GL Compatibility) team arcade brawler. See README.md for gameplay, layout and release process.

- `scripts/sim/` is the whole game as a deterministic simulation with no nodes or rendering. Keep it that way: rendering must never feed back into the sim.
- `scripts/ui/` is the menus (home, settings, online lobby, in-game menu); they only call into `main.gd`. They must all work with a gamepad alone (`tests/test_menus.gd` checks every enabled control is reachable); `pad_keyboard.gd` is the on-screen keyboard for text fields. Player settings live in `scripts/settings.gd`. In a lobby everyone starts on neutral ground (team -1) and steps into an open seat, or back out to free it; nobody is ready without a side, and in a local game Player 1 isn't in `lobby` at all until they have one. A seat is a team, a role and a `slot` (which Grey); `lineup.gd` lays the seats out with the characters in them, and `menus.gd`'s `_link_seats()` sets where up, down, left and right go.
- Local games and online rooms share `main.gd`'s `lobby` list. In a local one each player is a device at this machine or a phone, not a peer (see "Local games" in `main.gd`); only Player 1's device works the menus there.
- `scripts/phone/` is phones as controllers in local games (never online). `phone_server.gd` serves the page `assets/phone/index.html` and a WebSocket beside it, `phones.gd` ties phones to players in `main.gd`'s `lobby`, `qr.gd` draws the code to scan. The page is one self-contained file with no build step; `include_filter` in `export_presets.cfg` ships it. Never trust what a phone sends. Fire is always the right-hand button, for every role, and the stick's middle never moves while a thumb is on it.
- `scripts/audio/sound.gd` plays sound from the sim's events and state, like the view. Every sound in `assets/sounds/` is made by `tools/make_sounds.gd`; edit a recipe there and re-run it rather than editing audio files. Loops are set to loop in their `.import` files.
- `scripts/view/` draws the sim's state each frame. Most sprites are PNG sheets in `assets/art/`, drawn by `Art.draw()` from the layouts in `art.gd`'s `SHEETS`. Never edit those PNGs: they're rendered from 3D shapes in `tools/art/` (C++, shaded flat with ink outlines); change a shape there and run `tools/art/render.sh [greys|beasts|props]`, which needs `ffmpeg` and draws on the GPU in seconds with ROCm's `hipcc`, or else on the CPU in minutes with `g++` (`--cpu` forces that). While working on a shape, look at one sheet, or some of its frames, with `tools/art/render.sh --preview /path/to/out.png grey1_0 [frame]...`, which leaves `assets/art` alone. The same source builds for both (see the top of `engine.h`), so never write a shape twice. Each Grey on a team has its own build, by `Unit.slot`, the same on both teams. The moon is upper right, so the art is lit from the right: a sprite the game mirrors needs a second sheet, `_flip`, and its name in `art.gd`'s `TURNS`. Keep the barn and decks dull, so units stand out. A new sheet's `.import` needs `mipmaps/generate=true`. The rest are SVGs in `assets/sprites/`, whose magenta placeholders (`#ff00ff`, `#800080`, `#ff80ff`) `art.gd` recolours per team.
- The bull pens are only scenery: Greys spawn beyond them and run through, so never draw anything across the ends that reads as a wall, except the gate that shuts on a bull win.
- `relay/` is a copy of the two client scripts from the relay server's own repo, `drewburr-labs/game-relay`, at the tag in `relay/VERSION`. Never edit them here: change them in game-relay (checked out beside this repo at `../game-relay` on this machine), tag it, then run `tools/update_relay.sh <tag>` and commit. The game loads `relay/relay_protocol.gd` and `relay/relay_client.gd`. The server is not in this repo and must not be added back: `tests/test_net.gd` and `tests/test_relay_restart.gd` play through the real one, which `tools/update_relay.sh --server` fetches at the same tag into `tests/relay_server/` (ignored by git; the test fetches it itself when it's missing or from another tag, so the first run in a new checkout needs the network). `relay/` must never get its own `project.godot` (Godot would skip the folder in exports). The relay's image, metrics, probe and docs all live in game-relay.
- `scripts/discord/presence.gd` shows the player's status on Discord through Discord's local IPC (a Unix socket, or a named pipe on Windows), on its own thread, as the Discord application in `APP_ID`. The status shows the Discord application's own icon, uploaded by hand in Discord's developer portal: it's `docs/icon.png`, drawn from the sprites by `tools/make_icon.gd` (which also draws `docs/icon_macos.png`, the Mac app's icon). `tests/test_discord.gd` covers the socket against a fake Discord; the Windows pipe has no test here.
- `scripts/steam/steam.gd` is the player's Steam name, invites and status, through the GodotSteam plugin. Only the Steam builds carry the plugin: `tools/fetch_godotsteam.sh` puts it in `addons/godotsteam/` (ignored by git), so everything else must work without the `Steam` singleton. An invite is only a relay room code; never put the code in Steam's rich presence, where every friend could join by it. `tests/test_steam.gd` uses a fake Steam, and with the plugin fetched also checks that it has every call the game makes.
- The arena is always 1280x720 in the middle of the picture. On a screen wider than 16:9, `main.gd`'s `_fit_window()` widens the picture (to 32:9 at most) and `Art.side` is how much scenery shows past each end: the view and HUD draw in arena coordinates, so a full-width panel runs from `-Art.side` to `Cfg.W + Art.side`. Never show more of the game there, or wide screens get an advantage. Menus are on their own layer and anchor to the whole picture.
- SVG sprites are imported as "keep" (each has a `.svg.import` with `importer="keep"`); new sprites need that file too. The SVG renderer ignores `<pattern>` fills.

## Commands

```bash
godot --headless --path . --import
godot --headless --path . --script tests/test_sim.gd
godot --headless --path . --script tests/test_updater.gd
godot --headless --path . --script tests/test_net.gd
godot --headless --path . --script tests/test_relay_restart.gd
godot --headless --path . --script tests/test_input.gd
godot --headless --path . --script tests/test_menus.gd
godot --headless --path . --script tests/test_phones.gd
godot --headless --path . --script tests/test_discord.gd
godot --headless --path . --script tests/test_steam.gd
godot --headless --path . --script tests/test_sound.gd
```

Visual checks (this machine has no display, so wrap screenshots in `xvfb-run`):

```bash
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --script tools/screenshot.gd -- /path/to/out 3 12 30
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --script tools/menu_shots.gd -- /path/to/out
godot --headless --path . --script tools/sprite_sheet.gd -- /path/to/sprites.png
```

Every test has a `TIME_LIMIT` (see `tests/watchdog.gd`): past it, the run fails and names the step it was stuck on instead of hanging. Keep a new test well inside its limit, and don't raise a limit to make a slow test pass. `test_net` takes free ports at random, so it can run alongside another copy.

Run the tests before every commit, and look at screenshots after any change to `scripts/view/`, `scripts/ui/` or `assets/`.
