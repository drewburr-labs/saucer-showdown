# Saucer Showdown

A team arcade brawler: two alien fleets fight over one farm, and there are three ways to win a round: by force, by cows, or by getting the bull home.

This is the **prototype** (step 1 of the concept doc): one map, bots in every seat a human doesn't take, and all three win conditions working. The art is drawn by scripts (see [Art](#art)), and the sound is synthesised by a script.

![Screenshot](docs/screenshot.png)

## Download

[The latest release](https://github.com/drewburr-labs/saucer-showdown/releases/latest) has a zip each for Windows, Linux and macOS.

**On a Mac** (macOS 13 or later on an Apple chip, macOS 11 or later on Intel): unzip it and move **Saucer Showdown** to your Applications folder. It isn't notarized by Apple, so macOS blocks it the first time:

1. Open it, and close the warning with **Done** (not Move to Trash).
2. Go to **System Settings → Privacy & Security**, scroll down to the note about Saucer Showdown and click **Open Anyway**. On macOS 14 and older, right-clicking the app and choosing **Open** does the same.

After that it opens normally. The game can only update itself once it's out of the Downloads folder.

## Run it from source

Needs Godot 4.7 (standard build).

```bash
godot --path .
```

Or open the folder in the Godot editor and press F5.

The game opens on the home screen, with bots playing behind it:

- **Play online** hosts a room or joins one by its code (see [Play online](#play-online)).
- **Play local** opens a lobby for a game on this machine (see [Play local](#play-local)).
- **How to play** explains the game one section at a time, down the left: the goal, the controls (read from the current bindings), a labelled map of the farm, the Overlord and Greys, then cows, the bull, Probe Stations, Boost Pads and combat, where every rule has its own animated picture. The d-pad or LB / RB move through the sections. It's in the in-game menu too.
- **Settings** has sound (master, music and effects volume, mute), songs (turn any battle song off, or listen to it), display (windowed or fullscreen, resolution, frame rate limit, an optional 30 fps limit for the menus and while paused, VSync, a frame rate counter) and controls (rebind either keyboard player's keys). Settings are saved in `user://settings.cfg`. On an ultrawide screen the farm carries on either side of the arena, which stays the same size for everyone.

When a match is decided, everyone votes on a rematch: jump (Space, Enter or A) to play again, fire (J or B) to go back to the lobby (online or local). If everyone votes to play again, the match starts over with the same seats; one vote to go back, or 10 seconds without everyone's vote, takes everyone back, to neutral ground: sides are picked afresh each time.

## How to win a round

| Win | Goal |
| --- | --- |
| Military | Shoot down the rival Overlord 3 times (each saucer takes 3 hits) |
| Economic | Bank 12 cows in your silo |
| Bull | Herd the bull into your pen |

**The bull** stands in the middle of the farm and walks away from Greys on the ground near it: stand on the far side of it and it heads for your pen. One Grey is enough. More on the same side move it faster, and Greys on the other side cancel yours one for one. Warriors, Greys still shielded from a respawn and Greys carrying a cow don't count. In a 2v2, where each team has one Grey, the bull walks twice as fast and its temper rises twice as fast. Every Grey near it past the first raises its temper (the ring over its back); a lone Grey lets it cool. Shooting the bull doesn't hurt it, but every shot that hits, from either team, raises its temper too. An Overlord's tractor beam can't lift the bull, but holds it where it stands; its temper still rises, and a charge breaks free. When the ring fills, the bull snorts, paws the ground, then charges the side with more Greys (the nearest Grey if they're even, or the way the last shot came from if no Grey is near), flattening any Grey it hits and keeping the ground it covered. Jump to clear a charge. Whichever team's pen the bull ends up in wins the round, and the pen's gate swings shut behind it.

A match is a single round, best of 3 rounds (the default) or best of 5, picked before it starts; every round is played on the same farm. The top bar always says which, with the round number and a pip for each round win the match takes, and each round opens with a note on where the match stands ("Round 2 of a best of 3: first to 2 round wins takes the match").

When a round is won, a pop-up names how ("BULL VICTORY"), then slides away to the match board: a card for every round the match can run to, each won round showing how it was won in the winner's colours (a grey shooing the bull, an armed grey, or a glowing cow, all animated), with the score. The next round starts on its own 10 seconds after the win, or sooner when anyone presses jump (Space, Enter or A).

## Controls

| | Move | Jump | Fire / use | Tractor beam | Shield | Join |
| --- | --- | --- | --- | --- | --- | --- |
| Player 1 | WASD | Space | J | K | L | always in |
| Player 2 | Arrows | Up | . | / | , | `.` in the Play local lobby; Enter online (with More players on) |
| Gamepad | Stick / D-pad | A | B | X | Y | A in the Play local lobby, or online with More players on |

Everyone keeps the unit they start the match with.

- **Overlord (saucer):** flies freely. Fire shoots where you're moving. Hold the beam over a cow or a teammate to lift it, and fly it wherever you like at full speed; you can't shoot while beaming. Touch a Probe Station to claim it.
- **Grey:** runs and jumps; down + jump drops through a platform. Press use next to a cow to pick it up, and again to put it down. Carry it to your silo ledge to bank it. Stand beside the bull to shoo it away from you.
- **Probe Station** (upper decks): stand in it with a cow and it takes the cow and arms you: you come out a warrior with a ray gun and a short hover (hold jump). Hovering burns fuel, shown by a bar overhead; landing refills it. Warriors can't carry cows or herd the bull. Enemy-claimed stations are locked. A station does one job, a warrior or a probed cow, then goes dark for 15 seconds; the cow shape on it fills up as it recharges.
- **Boost Pad** (lower decks): stand on it with a cow for a speed boost that lasts until you go down.
- **Probed cows:** a cow the Overlord lowers onto a Probe Station drops from the beam and turns that team's colour. From then on only Greys can carry it, slowly. It banks for 2 in that team's silo and 3 in the other's, so it's worth stealing.
- **Cow heists:** an enemy grey that presses use next to a cow in your beam takes it.
- **Saucer shield:** press shield to raise it for 0.6 seconds. It blocks every shot that reaches it, from saucers and warriors, but the saucer can't shoot from behind it. Raised for nothing it takes 6 seconds to recharge; block a shot and it takes 2. The bar under the saucer shows the recharge, to both teams.
- **Saucer damage:** a saucer takes 3 hits to bring down. It smokes after one and sparks after two; the bar beside its lives shows what's left. A fresh saucer is back to full.
- **Saucer wrecks:** a downed saucer stays where it falls as a platform until its Overlord respawns.

Other keys: Esc (or Start on a gamepad) opens the in-game menu (resume, restart, show controls, how to play, settings, back to the lobby or home), F1 controls, F3 hand Player 1's seat to a bot and watch (local games). Keyboard keys and gamepad buttons can be changed in Settings (every gamepad shares one set; the left stick always moves, and Start always opens the menu).

Every menu works with a gamepad alone: the d-pad or left stick moves between controls, A presses, B goes back, and LB / RB switch tabs in Settings and sections in How to play. A on a text field (your name, a room code) opens an on-screen keyboard: X deletes, Y switches case, Start finishes and B cancels.

### Gamepads

Up to eight gamepads can play on one machine, in any mix of Xbox, PS3, PS4, PS5 and Switch: each presses A in the [Play local](#play-local) lobby to join. If the mouse or keyboard opened the lobby and nobody uses the keyboard, leave Player 1 on neutral ground, or on a side: the last gamepad to press A in the match takes it over.

- Buttons go by position, and the game shows the names on the pads plugged in: jump is the bottom button, which is A on Xbox and Cross on PlayStation. The exception is a Switch Pro Controller or a pair of Joy-Cons, where jump and accept are A and fire and back are B, as they're labelled. A single right Joy-Con held sideways goes by its letters too; a left one, which has arrows instead, goes by position.
- The triggers work too: right fires, left is the tractor beam. A single Joy-Con has none, so its SR fires and its SL beams. The left bumper raises an Overlord's shield, so the aiming thumb can stay on its stick; on a single Joy-Con only the top button does.
- The right stick aims an Overlord's or a warrior's shots; without it they go where you're moving. The aim stays for half a second after the stick is let go, so the same thumb can press fire.
- A gamepad that drops out mid-match gets its player back when it reconnects. A different one plugged in instead takes over.
- **Windows** reads at most four Xbox gamepads by default (a limit of its XInput); the others don't count towards it. To use more, run `setx SDL_JOYSTICK_RAWINPUT 1` once and start the game again, which switches Godot's gamepad library to another driver. This comes from that library's source and hasn't been tried with real pads.
- **PS3** gamepads work without extra software on macOS and Linux. Windows needs a driver such as [DsHidMini](https://github.com/nefarius/DsHidMini).

## Play local

One lobby for every game on this machine. Everyone starts on **neutral ground** in the middle and picks an open spot on either side; picking your own again steps you back, which frees it. Bots play the spots nobody takes. Each bot draws a personality every round: some lean towards cows, the bull or a fight, but all of them still do every job. Whatever opened the lobby is Player 1, and only Player 1 can work the menus and press **Start match**, which waits until everyone else has a side (Player 1 needn't: they can start a match for the others); everyone else joins from their own device:

| | Join | Pick a seat | Ready | Leave |
| --- | --- | --- | --- | --- |
| Player 1 on a gamepad | Already in | Move to it, then A | | B: steps back, then leaves the lobby |
| Gamepad | A | Point your marker at it with the stick or d-pad, then A (B goes back) | A | B: takes back ready, then steps back, then leaves |
| Second keyboard player | `.` (their fire key) | `.` again tries the next one | | `/` (their beam key) steps back, then leaves |
| Phone | Scan the code | Tap it | Tap **Ready** | In its menu |

- **Swapping seats:** one player steps back to neutral ground and the other takes their spot.
- **What each player has** is shown on their row: "Joy-Con R", "Xbox", "PS5", "iPhone". Long names are cut to 14 letters. Phones only say as much as their browser does: iPhones never give their model, and most Android browsers give just "Android" or "Samsung Galaxy".
- **Ready** shows who's set, beside what they play with, and settles their seat: to move or step back, a player takes it back first (B on a gamepad, **Cancel ready** on a phone), then readies up again. It doesn't start the match: Player 1 does.
- **Match settings** has the team size (2v2, 3v3 or 4v4, growing by itself when more people join than fit), the bot difficulty (Easy, Normal or Hard) and the match length (a single round, best of 3 or best of 5). They're all saved.
- **Alone**, every keyboard and gamepad here controls Player 1, and a stray press can't add a player.

### Phones as controllers

Press **Let phones join** and scan the code, or type the address under it into the phone's browser. There's nothing to install. Phones have to be on the same network as this machine; it needs no internet. The choice is saved, and phones can only reach the game while the lobby, or a match from it, is open.

- **Seats:** a phone starts on neutral ground and taps an open spot to take it, or its own to step back. Someone who joins mid-match takes over a bot.
- **Controls:** a stick under one thumb (its middle is wherever the thumb comes down, and stays there until it lifts; **Fixed stick** in the phone's menu keeps it in one place on the screen instead) and two buttons under the other. Greys have **Jump** and **Use**, which turns into **Fire** while they're a warrior; Overlords have **Beam** and **Fire**, with **Shield** above Beam. The phone can be held either way up.
- **The phone's menu** (top right, while picking seats and in the match): turn **Fixed stick** on or off, move the stick to the other side, or leave; in a match, also pause for everyone (any phone can resume) or change name. The phone remembers both stick settings.
- **Dropping out:** if a phone locks or loses its connection, a bot takes over, and the player gets their seat back when it returns.
- **After a round:** any phone can start the next one. After the match each phone votes on a rematch.

If the page won't load on a phone:

- Check it's on the same Wi-Fi. Guest networks often stop devices from reaching each other.
- On Windows, allow the game through the firewall when it asks. It uses TCP ports 24680 and 24681, or the next free pair.
- If there's a button to try another address, press it: a computer with a VPN or virtual machines has several.

## Play online

Pick **Play online** and type your name. One player picks **Host a game** and gets a five-letter room code; friends type it in and press **Join**. Games go through the Saucer Showdown relay server (`relay.drewburr.com`), so nobody has to forward ports.

Everyone lands in the **lobby**, which shows the room code and each team's seats: its Overlord, then its Greys. Everyone starts on neutral ground between the teams and picks any open seat on either side; they can also rename themselves. Picking your own seat, or B on a gamepad, steps you back to neutral ground, so someone else can have it (if you're ready, B takes that back first). A seat nobody takes is played by a bot. The top of the lobby shows the match: its team size, bots and length (say, "3v3 · Normal bots · Best of 3"). Only the host has a **Match settings** button, which opens a page to pick 2v2, 3v3 or 4v4, how well the bots play (Easy, Normal or Hard: Easy bots aim wide, shoot less and fly slower saucers; Hard bots aim true, block more shots with the saucer's shield, open fire from further off and rethink their plans sooner) and the match length (a single round, best of 3 or best of 5). Everyone, host included, picks a side and presses **Ready** when they're set, and the match starts as soon as the whole room is ready (pressing it again takes it back; any change to the match settings asks everyone again); shrinking the team size sends Greys with no seat left back to neutral ground. A room holds as many players as the team size has seats (4, 6 or 8); anyone who tries to join a full room is told so, and the lobby says when it's full. The host can't pick a size too small for the players already in.

In the match, whatever pressed Ready on each machine (a keyboard or a gamepad) plays the seat its player picked, for the whole match; with **More players** turned on in the lobby, anyone else at that machine joins with Enter or A, just like couch play. Bots fill every empty seat, and take over when someone leaves. Someone who joins while a match is on goes straight into a free seat. When the match is decided, each machine votes: if all of them want a rematch it starts over with the same seats, otherwise everyone goes back to the lobby.

- Everyone needs the same build; a mismatched one is turned away with the two versions named.
- Only the host can pause (opening the menu with Esc or Start pauses everyone), end the match, or change the match settings. Anyone can move the win screen on.
- Online play uses rollback netcode: your own moves show at once (after 2 ticks, about 33 ms, of input delay) and other players' are predicted, then corrected when their real input arrives. A correction can make a remote player jump a little. The game only waits ("Waiting for players…") if a connection falls more than 200 ms behind.
- The ping shown is the real round trip to the host, through the relay.
- If the relay server restarts, everyone pauses ("Reconnecting…") and the game carries on in the same room within a few seconds. If it crashed instead, that takes 20 to 30 s, and the host sends everyone the match again in case something was lost on the way.
- From the command line (after `--`): `--join=CODE` joins a room; `--relay=HOST[:PORT]` uses a different relay (say, one running locally); `--lag=MS` delays every packet this machine sends, to fake a slow connection; `--local[=GREYS]` skips the menus and starts a local match (1, 2 or 3 greys a team).
- Direct play without the relay, for a LAN or development: `--host` (with `--port=N`) hosts on this machine, and `--join=ADDRESS[:PORT]` joins it. The host needs UDP port 24680 reachable.

## Layout

```
scripts/
  main.gd              game shell: menus or match, lobby, seats, score, fixed-tick loop
  settings.gd          saved settings (name, sound, display, bot difficulty, key bindings) and applying them
  sim/                 the whole game, with no nodes or rendering
    config.gd          every tuning number
    map_data.gd        the night-farm map and the bots' platform graph
    entities.gd        unit, cow, bolt, wreck, bull data
    sim.gd             rules and physics; step_frame() advances one tick; snapshots
    bot.gd             bot brains (write the same inputs a human does)
    input_frame.gd     one tick of every unit's input, packed into bytes
    fmath.gd           sin/cos that give the same bits on every platform
  input/pads.gd        which gamepads are plugged in, their kind, and what each calls its buttons
  input/local_input.gd keyboards and gamepads, packed into one packet per tick
  phone/phones.gd      phones as controllers: which phone is which player, their input, what each shows
  phone/phone_server.gd  serves the phones their page, and talks to it over WebSockets
  phone/qr.gd          draws the QR code to join with
  net/net_peer.gd      game message protocol, and the direct ENet transport
  net/relay_link.gd    the same, through the relay server
  update/updater.gd    update check and self-install from GitHub Releases
  steam/steam.gd       Steam name, invites and status, in the Steam builds
  discord/presence.gd  Discord status (what you're playing), over Discord's local socket or pipe
  audio/sound.gd       effects, loops, menu clicks and music, from the sim's events and state
  view/
    arena_view.gd      draws the arena from sim state: sprites, animation, particles, glow
    hud.gd             top bar, controls overlay, online status
    win_screen.gd      the win pop-up and the match board after it
    art.gd             loads and team-colours the sprites, and the fonts
  ui/
    lineup.gd          a lobby team as a lineup: its saucer above, its Greys on the ground
    menus.gd           home, the local lobby, play online, the lobby, the in-game menu, how to play
    settings_page.gd   the sound / songs / display / controls tabs
    how_to_play.gd     the how to play page: a section per element, with its rules
    how_to_pic.gd      its looping pictures, acted out with the game's sprites
    ui_kit.gd          the menus' theme and widget builders
assets/
  art/                 the painted sprites, rendered by tools/art
  sprites/             SVG art, one file per sprite
  phone/index.html     the controller page phones open
  fonts/               Lilita One and Fredoka (SIL Open Font License)
  sounds/              every effect (WAV) and music track (Ogg), made by tools/make_sounds.gd
default_bus_layout.tres  the Master, Music and Effects buses (a limiter on Master)
tools/
  screenshot.gd        runs the game and saves screenshots
  menu_shots.gd        saves a screenshot of every menu page
  art/                 the shapes the painted sprites are rendered from, and render.sh
  sprite_sheet.gd      saves every sprite, in both team colours, on one sheet
  make_icon.gd         draws docs/icon.png, the game's icon (also the Discord app's), from the shapes in tools/art
  make_sounds.gd       synthesises every sound in assets/sounds
  sim_trace.gd         plays fixed matches and writes the sim's checksums
  update_relay.sh      refreshes relay/ from a tag of drewburr-labs/game-relay, and fetches its server for test_net
  fetch_godotsteam.sh  fetches GodotSteam, the plugin the Steam builds use, into addons/ (ignored by git)
  rehearse_update.sh   exports an old and a new debug build and updates one to the other through a local feed
  run_tests.sh         runs test scripts all at once, as CI does, and fails if any failed
tests/
  test_sim.gd          headless tests for every rule and win condition
  test_updater.gd      headless tests for version ordering and asset choice
  test_net.gd          host and clients over loopback (and with fake lag), checked tick by tick; the lobby
  test_relay_restart.gd  a match carries on when the relay restarts or crashes under it
  test_input.gd        jump presses, gamepad bindings, read and rebound on the settings page; F1 help naming them
  test_menus.gd        every menu driven by a gamepad alone, the on-screen keyboard included
  test_phones.gd       phones over real sockets: joining, playing, dropping out, pausing, voting
  test_discord.gd      the Discord status for each state, and its IPC against a fake Discord
  test_steam.gd        Steam name, invites and status in the real game, against a fake Steam
  test_sound.gd        every battle song loops, each map gets a different one from the last, and songs can be turned off or listened to
  bot_stats.gd         balance probe: how bot-only matches end
relay/                 a copy of the relay's client scripts from drewburr-labs/game-relay (see relay/README.md)
  relay_protocol.gd    the wire format and the relay's address
  relay_client.gd      a game's side of the relay: host, join, send
  VERSION              the game-relay tag the copy was taken at
export_presets.cfg     Linux, Windows and macOS export settings, and Steam ones for Linux and Windows
.github/workflows/
  release.yml          builds and attaches every platform to a release
  determinism.yml      checks Linux, Windows and macOS simulate identically
```

The simulation is deterministic and separate from rendering: inputs in, one fixed tick out. That is what makes it testable headless, and it is the shape rollback netcode needs.

## How online play works

Offline and online run the same loop in `main.gd`. Each machine samples its local devices into one input packet per tick and hands it to the host (offline, the machine is its own host). Once the host has everyone's input for a tick, it applies seat changes, packs the inputs into a confirmed `InputFrame`, and sends it to every client.

Each machine runs its sim at the "present", ahead of the last confirmed frame. For ticks not yet confirmed it predicts: its own players' input is known, and everyone else is assumed to keep doing what they last did. When a confirmed frame disagrees with what was predicted, it loads the saved state from that tick and replays up to the present. Every machine therefore ends up with the identical match. Offline, every frame is confirmed at once and nothing is predicted.

- **Time sync:** the host measures how early each client's inputs arrive and tells it (`SYNC`). The client gains or drops a tick every other frame until its inputs arrive about a tick early. In practice a client runs ahead of the host by half the round trip, the host almost never rolls back, and each client predicts about one round trip ahead.
- **Limits:** the present never runs more than 12 ticks (200 ms) past the confirmed frames; beyond that it waits.
- **Effects:** a replayed tick doesn't repeat the effects it already showed. The win screen and score wait for the win to be confirmed.

- **Late joiners** get a snapshot of the host's sim, then the frames from there on.
- **Desyncs:** every second each client sends its checksum; if it doesn't match the host's, the host sends that client its current state and it carries on.
- **Mismatched builds:** a client sends a fingerprint (the checksum of a short bot match), so any change to the sim or tuning is caught when it connects.

The sim pieces that make this possible:

- **A match is its seed plus its input frames.** `Sim.step_frame()` takes one `InputFrame` per tick: 5 bytes per unit (stick axes quantised to a signed byte, plus button bits). A unit flagged `BOT` is driven by the sim's own bot, whose seed comes from the match seed, so bots need no network traffic and switching a seat between human and bot is just a different frame.
- **Rewind:** `save_state()` and `load_state()` snapshot everything, bots included. Loading reuses objects with the same id, so the view's animations survive a rollback.
- **Desync check:** `checksum()` is a 32-bit hash of the state, for peers to compare.
- **Same bits everywhere:** the sim uses only `+ - * /`, `sqrt` and `floor`, which IEEE 754 defines exactly. Anything else (sin, cos, rotations) goes through `fmath.gd`. The Determinism workflow plays fixed matches on Linux, Windows and macOS (Apple chip) and fails if their checksums ever differ. Keep new sim code to those operations too.

A 4v4 tick with bots costs about 0.2 ms, so rewinding and replaying 7 ticks every frame takes under 2 ms.

## Art

The Greys, cow, bull, saucers and the arena itself are PNG sheets in `assets/art`. They're rendered from small 3D shapes in `tools/art`, shaded flat with ink outlines and lit from the right, where the moon is, so to change one, edit its shape and run `tools/art/render.sh`. It needs `ffmpeg`, and either ROCm's `hipcc` and an AMD GPU (seconds) or `g++` (minutes). `tools/art/render.sh --preview out.png grey1_0` draws a single sheet somewhere else, to check a change as you make it.

Every other sprite is a plain SVG in `assets/sprites`, so it can be edited in Inkscape or any text editor. They are imported as "Keep File" and shipped as-is; `scripts/view/art.gd` rasterises them at 2× when the game starts.

- **Team colours:** parts drawn in magenta are recoloured per team: `#ff00ff` becomes the team colour, `#800080` its shade and `#ff80ff` its highlight.
- **Pivots:** each file's comment says which point sits on the sim's position (usually the hitbox centre) and which way it faces. Rings and lights are drawn in code so they can animate.
- **Not supported:** the SVG renderer ignores `<pattern>` fills, so repeat shapes by hand.

To check art changes without playing, render a sprite sheet or screenshots (screenshots need a display; use `xvfb-run -a` on a headless machine):

```bash
godot --headless --path . --script tools/sprite_sheet.gd -- sprites.png
```

```bash
godot --path . --script tools/screenshot.gd -- shots 3 12 30
```

```bash
godot --path . --script tools/menu_shots.gd -- shots
```

## Sound

Every sound is synthesised by `tools/make_sounds.gd` from oscillators, noise, filters and echoes; nothing is recorded. Each one is a short recipe in that file, so to change a sound, edit its recipe and make it again (music takes a minute or two; ffmpeg must be on PATH to encode it):

```bash
godot --headless --path . --script tools/make_sounds.gd -- moo1 moo2
```

```bash
godot --headless --path . --import
```

With no names it makes all of them. A recorded or hand-made file can replace any of them too: keep the name (WAV for effects, Ogg for music).

- `scripts/audio/sound.gd` plays them. Effects come from the sim's events (hits, kills, banked cows, heists, power-ups, claims) and from watching its state each tick (shots, jumps, respawns, pickups, beams), panned to where they happen. How loud each one plays is its `GAIN` there.
- Like the view, it only reads the sim. A rolled-back tick doesn't repeat its events' sounds, and the win fanfare waits for the win to be confirmed.
- The bots' match behind the menus plays quietly; the menus have their own music, and each map of a match gets one of the four battle songs (`SONGS` in `sound.gd`) at random from the ones turned on in Settings, never the same one twice in a row. Players in an online match may hear different songs.
- Every button clicks, and moving the focus with keys or a gamepad ticks.
- The loops (`beam_loop` and every music track) are set to loop in their `.import` files.

## Tests

```bash
godot --headless --path . --script tests/test_sim.gd
```

```bash
godot --headless --path . --script tests/test_updater.gd
```

```bash
godot --headless --path . --script tests/test_net.gd
```

```bash
godot --headless --path . --script tests/test_relay_restart.gd
```

```bash
godot --headless --path . --script tests/test_input.gd
```

```bash
godot --headless --path . --script tests/test_menus.gd
```

```bash
godot --headless --path . --script tests/test_phones.gd
```

```bash
godot --headless --path . --script tests/test_discord.gd
```

```bash
godot --headless --path . --script tests/test_sound.gd
```

```bash
godot --headless --path . --script tests/bot_stats.gd -- 3
```

```bash
godot --headless --path . --script tools/sim_trace.gd -- trace.txt
```

## Relay server

Online games go through a small relay so players behind home routers can connect: the host opens a room and gets a code, friends join with it, and the relay passes packets between them. The relay isn't part of this game: it's [game-relay](https://github.com/drewburr-labs/game-relay), which any game can use, and its README has everything about running, building, checking and watching one.

- **Address:** the game connects to the public relay at `relay.drewburr.com:24680`. `-- --relay=HOST[:PORT]` points a build at another.
- **In this repo:** only the client. [`relay/`](relay/README.md) holds a copy of the relay's two client scripts, taken at the game-relay tag in `relay/VERSION`. `tools/update_relay.sh <tag>` moves it to a newer one.
- **Restarts:** the relay hands its rooms over when it restarts, and `relay_client.gd` gets back in by itself. When it says messages may have been lost (after a crash), the host sends everyone the match again (`RESYNC` in `scripts/net/net_peer.gd`).
- **In the tests:** `tests/test_net.gd` and `tests/test_relay_restart.gd` play through a real relay over loopback. `tools/update_relay.sh --server` fetches the server's scripts at the same tag into `tests/relay_server/`, which git ignores; the test runs it for you if the folder is missing or from another tag.
- **Run one locally:** `docker run -p 24680:24680/udp ghcr.io/drewburr-labs/game-relay`, then start the game with `-- --relay=127.0.0.1`.

## Steam

The Steam builds talk to Steam through [GodotSteam](https://codeberg.org/godotsteam/godotsteam). The other builds don't carry it, and the game plays the same without it or without Steam running.

- **Name:** a player who hasn't typed a name goes by their Steam one.
- **Invites:** **Invite friends**, beside the room code in the online lobby, opens Steam's list of friends to invite. It only shows with Steam running. An invite carries the room's code, so online play still goes through the relay. Accepting one leaves whatever the player was doing and joins; if the game isn't running, Steam starts it with `-- --join=CODE`. The code goes only to the friends who are invited, never on the player's profile.
- **Status:** the Steam profile shows the same line as Discord.

To try it from source with Steam running, on Linux or Windows, before the game has an app ID of its own (480 is Valve's test app):

```bash
tools/fetch_godotsteam.sh && godot --headless --path . --import && SteamAppId=480 godot --path .
```

Run `tools/fetch_godotsteam.sh --remove` before exporting a normal build, or Steam's libraries go into that too.

## Releases and updates

Publishing a GitHub release runs `.github/workflows/release.yml`. It stamps the release's tag into the game as its version, runs the tests, exports Linux, Windows and macOS builds, and attaches them to the release as `saucer-showdown-<tag>-linux.zip`, `-windows.zip` and `-macos.zip`. The Linux and Windows zips hold one self-contained executable; the macOS one holds `Saucer Showdown.app`, which runs on Apple and Intel chips.

Use tags like `v0.2.0`. Running the workflow by hand from the Actions tab builds the same zips as an artifact without touching a release.

A released build checks the repo's latest release when it starts, and again whenever you press the update button on the home screen with nothing to install (it says whether the game is up to date). If that tag is newer than its own, the button offers the update; pressing it downloads the zip for the platform, checks it against the SHA-256 GitHub publishes for the asset, installs it over the running game and restarts. If that fails (say the release's builds are still being uploaded), pressing the button again asks GitHub again and installs whatever it finds. Pre-releases and drafts are never offered.

- The check is off in the editor, in `dev` builds (anything not built by the workflow) and in builds exported with a `steam` feature tag, since Steam updates its own installs.
- **Steam builds** come from the "Steam Linux" and "Steam Windows" export presets, which are the normal ones plus that tag, and carry GodotSteam's libraries beside the executable (see [Steam](#steam)). Every run of the Release workflow makes them and keeps them for 90 days as the run's `saucer-showdown-<tag>-steam` artifact. They must never be attached to a release: the updater would take one for a normal build. There is no Mac one yet, because Steam wants new Mac apps notarized.
- The releases must be publicly readable. While this repo is private the check gets a 404 and stays silent.
- On Windows the swap is done by a small script after the game exits, because a running `.exe` can't be replaced. It retries for about 30 seconds while the old `.exe` stays locked (antivirus often holds it, especially in Downloads). If the restarted game isn't the version it installed, the HUD says the update failed instead of offering it again.
- On macOS the whole `.app` is swapped for the new one, keeping the name the player gave it. macOS runs a freshly downloaded app from a read-only copy until it's moved, so there the update asks the player to move it to Applications.
- The Mac app is signed ad hoc, which Apple chips need to run it at all. Skipping the first-start warning takes an Apple Developer ID certificate and notarization, which the workflow doesn't do.

To rehearse an update against a local feed, debug exports accept `-- --update-feed=<url>` (a JSON file shaped like GitHub's "latest release" reply) and `-- --update-auto` (install without waiting for the button). `tools/rehearse_update.sh` does the whole thing: `build <godot> <dir>` exports debug builds stamped v0.0.1 and v0.0.2 for every platform, and `run <dir> linux|windows|macos` serves the new one on a local feed, starts the old one, and passes once the new build has replaced it and started. The Updater workflow runs it on Linux, Windows and macOS (in a window there, keeping a screenshot as an artifact), and on Windows again with the old `.exe` held open after the game quits, as antivirus does.

## Known rough edges

- Bot balance: since saucers take 3 hits, bot-only matches mostly end in Economic wins after roughly 2–3 minutes, still short of the 3–5 minute target.
- The Windows and macOS halves of the updater are only rehearsed in CI (a debug build on a GitHub runner), not yet on a player's machine.
- Phones as controllers have only been tried with emulated phones in Chromium, not yet with real ones or in Safari.
- The art and sound are a first pass, not final.
- Online: all games go through the one relay, so players far from it get a longer ping. There's no matchmaking: you share a room code.
- Online: a rollback correction moves remote players instantly instead of smoothing them into place, and an effect from a wrong prediction (say, a hit that didn't happen) stays on screen.
