# Abyssal

<img src="game/ui/abyssal-icon.png" alt="Abyssal" width="96" height="96" align="right">

Play **DEEP** as a modern desktop or browser game, using your own copy of the original.

Abyssal is a separate game engine, built in Godot, that reads a DEEP JAR you already own and converts it on your own machine. Submarine piloting, stations, trading, missions and combat run natively, with modern lighting, gamepad and touch support, a readable interface and a world map with autopilot.

> **You need your own copy of DEEP.** No game data ships with this engine - no models, textures, music, sound or interface art. Nothing is downloaded for you. Without your own JAR there is nothing to play.

[![Abyssal trailer: a station from outside, a submarine passing under its headlights](docs/screenshots/trailer.jpg)](https://www.youtube.com/watch?v=Si5hHvZAoUE)

**[Watch the one-minute trailer on YouTube](https://www.youtube.com/watch?v=Si5hHvZAoUE)**

![Nodal station in red water, a submarine passing below it with its headlights on](docs/screenshots/nodal-red-water.jpg)

![A fight in open water: red plasma bolts leaving a small attack submarine, its targets ahead](docs/screenshots/plasma-fight.jpg)

## Play

**In your browser:** [abyssal.wwworm.com](https://abyssal.wwworm.com/) - nothing to install. Choose your DEEP JAR and it converts in your browser; the JAR is never uploaded. Needs WebGL 2 and a desktop-class browser.

**Download:** [latest release →](https://github.com/TheWWWorm/abyssal/releases)

| Platform | Download | Start |
| --- | --- | --- |
| Windows x86-64 | `…-windows.zip` | `abyssal.exe` |
| Windows on ARM (ARM64) | `…-windows-arm64.zip` | `abyssal.exe` |
| Linux x86-64 | `…-linux.tar.gz` | `AbyssalEngine/abyssal.x86_64` |
| Linux ARM64 (AArch64) | `…-linux-arm64.tar.gz` | `AbyssalEngine/abyssal.arm64` |
| macOS Apple Silicon | `…-macos.zip` | `Abyssal.app` |
| Android 8+ (ARM64 / x86-64) | `…-android.apk` | Install the APK, then open **Abyssal** |
| Browser (WebGL 2) | `…-web.zip` | Host it yourself over HTTPS |

1. Extract the **entire** archive and keep the files together.
2. Launch the game and choose your DEEP JAR (or drag it onto the window). Its filename does not matter.
3. Wait for the first conversion to finish. It runs offline and only happens once.

No Godot, Python, Java or Node.js install is needed. On Android, keep Android System WebView enabled and up to date; it runs the offline converter during the first import.

**Cockpit view.** While flying any of the eleven submarines, press **V** to switch between the cockpit and chase view. Hold **Alt** and move the mouse to look around. Release it to recenter. The cockpit is also in the camera cycle (**C** by default) and pause menu. If V is already bound to another control, that binding takes priority.

**Reference wiki:** [abyssal.wwworm.com/wiki](https://abyssal.wwworm.com/wiki/) is an illustrated guide to the whole game, in fifteen languages. It contains spoilers; the in-game **Reference** shows only what your save has reached.

### Please note

- **Windows x86-64 engine checks ran on Windows with Godot 4.8.** Windows and macOS packages are unsigned (macOS is not notarized), so the system may warn about or block them. macOS is Apple Silicon only; its 4.8 build was not run on hardware.
- **Linux ARM64 and Windows on ARM** are built but not verified on native hardware.
- **Android** users can find the latest signed APK in the [release downloads](https://github.com/TheWWWorm/abyssal/releases).
- **The browser build needs a web host.** Opening `index.html` from disk will not work.
- Each release's `VALIDATION.md` records exactly what was tested.

### Which DEEP builds work

The engine is developed against the **Sony Ericsson release of DEEP 1.0.8** (SHA-256 `a247f8a872dda268ed8138086bd0de6d038d7faf7ef31469b0efe3eb54209d26`), but any DEEP MIDlet JAR that stores its data the same way is accepted. Localised builds play in their own language.

| Build | Result |
| --- | --- |
| Sony Ericsson 1.0.8, 1.0.3, 1.0.2 (English, Russian) | Works |
| 1.0.8 Mascot Capsule repacks (Russian, Fishlabs manifest) | Works |
| Nokia 1.0.8, 1.0.2 with `data/3d/*.m3g` (JSR-184 edition, English, Russian) | Works, with differences |
| Nokia 1.0.3 "simple sound, low 3d" (English, Russian) | Works, with differences |

The Nokia edition's models were authored for a different renderer, so some differ from the Sony Ericsson release: ships are smaller, algae stand upright and hangar doors are shaped differently. The low-detail 1.0.3 build also has simpler models, leaves out the biowaste and second squid models, reuses station parts in place of two others, and has no sound effects of its own, so the engine's generated sounds play instead. Its textures replace transparency with a dither, which the importer smooths back into soft glows; its algae glow faintly instead of being half-transparent, and its anglerfish, aquar and first shrimp are stored at about a fortieth of their size, so the importer enlarges them to roughly their Sony Ericsson size. The game shows a notice on the title screen when Nokia content is loaded. For the best experience, use the Sony Ericsson JAR.

A build that does not fit stops with a message saying what did not match. Saves move between JARs that differ only in text, so you can switch the story's language and keep your progress.

## Saves

The game keeps imported content and saves in your user storage. **Transfer save** (main menu → Load game, pause menu or a station's System menu) exports a small data-only save file to back up or move to another device; it never contains game content.

## Mods

The game reads a `mods` folder you create, either next to the executable or in the user data folder:

- Linux: `~/.local/share/abyssal-engine/mods/`
- Windows: `%APPDATA%\abyssal-engine\mods\`
- macOS: `~/Library/Application Support/abyssal-engine/mods/`

On Android and in the browser, use the title screen's **Mods** page, which can also replace textures and music on desktop. Mods change look and sound only; collision and gameplay use the imported models.

- **Textures:** `mods/textures/deep.png` (ships, stations, objects) and `mods/textures/fx.png` (creatures, algae, effects). Any size, but keep the original atlas layout; pure white or transparent texels are see-through. Optional OpenGL tangent-space normal maps go in `deep.normal.png` and `fx.normal.png`.
- **Music:** `mods/music/intro.ogg` and `mods/music/station.ogg` (OGG Vorbis, MP3 or WAV, up to 64 MiB).
- **Models:** `mods/models/<name>.glb` (or `.gltf`), scaled to the imported model's size. If the file carries animations, the first one loops. Names:
  - Submarines: `u0` to `u10`, in dealer order.
  - Stations: `station_hangar_ve`, `station_hangar_de`, `station_habitat_ve`, `station_habitat_de`, `station_sidehabitat`, `station_starter`, `station_top`, `station_bottom`, `station_engine`, `station_bridge_01`, `station_bridge_02`, `station_cannon`.
  - Creatures: `shark_01`, `shark_02`, `whale_01`, `whale_02`, `marlin_01`, `marlin_02`, `devilfish_01`, `devilfish_02`, `anglerfish_01`, `anglerfish_02`, `squid_01`, `squid_02`, `shrimp_01`, `shrimp_02`, `turtle_01`, `turtle_02`, `gulper_eel`, `jellyfish`, `manta`, `nautilus`, `fish_swarm`, `alga_blue`, `alga_brown`, `alga_gold`, `alga_green`, `alga_red`.
  - Vessels and objects: `tanker1`, `aquar`, `kapsel`, `box`, `biowaste`, `trash`, `mine`, `torpedo`, `pfeil` (the harpoon), `laser_0` to `laser_11` and `laser_aqua` (the shots), `explosion`, `fischtod`, `eclipse`, `limiter_up`, `limiter_down`, `stream` (the gate), `skybox`.

Restart after adding files by hand. A file the game cannot read is logged and the imported asset is used instead.

### English dialogue

The packaged v1.33.1 desktop, Android and browser builds include synthesized English character dialogue by default. Import a compatible DEEP JAR first. The public source tree contains the generator and instructions, not recordings. Desktop builds can also read a local `voices-en-v2` pack beside the imported content cache or executable. On compatible alternate DEEP editions, the same performances play with the selected JAR's own subtitles. An edition whose cue layout differs stays text-only. Cargo receipts, bounty notices, credits and other interface messages are not read aloud.

M.A.I. has 40 in-flight comments and 106 story, radio and tutorial recordings. A local voice pack takes priority over the bundled voices. Regenerate older packs to hear the updated performances.

To generate your own pack, first import your English JAR. Outside the source tree, run the baker against that cache with local Qwen3-TTS 1.7B VoiceDesign and Base models. The baker uses Python with Qwen TTS, CUDA PyTorch, NumPy, SoundFile, and optionally FFmpeg (recommended on Windows). The released engine does not require these tools.

    python tools/generate_local_voices.py PATH_TO_ENGLISH_CACHE PATH_TO_VOICE_DESIGN PATH_TO_BASE --ffmpeg PATH_TO_FFMPEG

Or download the standalone local voice tools from the 1.33.1 release and run generate_local_voices.py from that directory. Use an FFmpeg build with the rubberband and libvorbis filters, and install SciPy alongside the Qwen dependencies for the M.A.I. effect. The generator renders English speech locally, omits interface notices, renders cries separately from spoken dialogue, applies M.A.I.'s doubled voice and automatically matches the numbered cues to compatible subtitle editions. For local use, copy only the Ogg files listed in `voice_manifest.json` and the manifest; parts, voice references, model weights and production notes are not needed to play. Keep your JAR, converted cache, model weights, and recordings out of source control. The replay button appears on voiced cards and Options > Audio has an independent dialogue-volume setting.

To bake your local pack into a self-built runtime instead of using a sidecar, pass its directory with `--voice-pack`:

    python tools/export_game.py --platform web --release --output PATH_OUTSIDE_REPO --voice-pack PATH_TO_VOICES_EN_V2

The exporter only stages the v2 manifest and its referenced Ogg files. It does not embed the original JAR or your converted game cache. Native exports can use the same flag with their supported platform options.

## Project status and license

The importer recognises a compatible JAR's structure, decodes its resource entries and reads class-file data tables with a **restricted bytecode evaluator**. It never loads or runs original classes in a JVM, and no original bytecode is written to its output. Because it does inspect parts of original method bodies, this is reverse engineering and **not** a clean-room reimplementation. Converted content exists only in your own local cache.

The engine's own source and artwork are licensed under the [Apache License 2.0](LICENSE.md). That grants no rights to the original DEEP game, its JAR or anything converted from it. Third-party components keep their own notices, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Do not redistribute your JAR, converted packs or conversion caches. The name is a working title, not a trademark claim.

## For developers

Requires Godot **4.8 Standard** with matching export templates, and Python 3.10+. Run everything from the repository root and keep builds and game content outside it. Running from source with direct JAR conversion also needs JDK 17+ and FFmpeg.

```sh
# Run from source
python3 tools/run.py --jar /private/path/deep3d.jar --compatibility
# Checks
python3 tools/check.py --cache '/path/printed/by/import' --godot '/path/to/godot'
python3 -m unittest discover -s tests -p 'test_*.py'
python3 tools/audit_provenance.py
# One export (windows, windows-arm64, linux, linux-arm64, macos, web, android)
python3 tools/export_game.py --platform linux --release --output /outside/repo/builds/linux
# All release packages
python3 tools/package_releases.py --version 1.0.0 --output /outside/repo/releases/1.0.0
```

Pass `--godot /path/to/godot` or set `GODOT_PATH` if Godot is not on your PATH. Pinned runtimes are fetched and verified into `~/.cache/abyssal-engine` (override with `ABYSSAL_CACHE_HOME`). No JAR is needed to build.

- **Engine patches.** Use stock 4.8 templates by default. The optional patches under `engine/godot-4.7/` target Godot 4.7-stable only and have not been ported to 4.8. They cover station shadow caching and the custom Windows D3D12 NVIDIA DLSS / AMD FSR integrations. Keep those binaries with a 4.7 build. For 4.8, use stock rendering or supply a separately ported, matching 4.8 template with the existing custom-template options.
- **Compiled helpers.** `accel/abyssal_accel.c` is a GDExtension (plain C against Godot's interface header) for the heaviest arithmetic: effects, fish and the engine wash each frame, and model meshes and surface maps while loading. `python3 accel/build.py` builds it into `game/accel/bin/` with Zig (desktop) and the Android NDK (`--ndk` or `ANDROID_NDK_ROOT`), and exports include it for each platform it was built for. Every helper has a GDScript twin in `game/native/accel.gd`, which the web build and any platform without the library use. Settings → Display → Frame timings shows what each system costs a frame on the device.
- **Android.** Needs Godot's Android build template, JDK 17+ and the Android SDK. Release APKs are signed from `ABYSSAL_ANDROID_KEYSTORE`, `ABYSSAL_ANDROID_KEY_ALIAS` and `ABYSSAL_ANDROID_KEY_PASSWORD`, with `--release --version X.Y.Z --version-code N`.
- **Web hosting.** `public/` is a ready-to-serve web export deployed by `wrangler.toml` and `worker.js`. Refresh it with `tools/prepare_web_host.py --source <web export> --output public`, which splits files over Cloudflare's 25 MiB limit. Test locally with `tools/serve_web.py`.
- **Translations.** Engine text uses `tr("...")` with English keys; catalogs live in `game/native/locale/`. Run `python3 tools/engine_text.py check` after changing text.
- **Source allowlist.** Packaging only includes files listed in `source-manifest.json`; update it when adding or removing source files.

Releases follow [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html). The public compatibility contract covers loading supported saves and settings, compatible-JAR and portable-pack import, and the documented mod formats and command-line interfaces. Breaking it increments MAJOR; backward-compatible features increment MINOR; fixes increment PATCH. Visual, balance and default-setting changes do not break the contract. Tags use `vMAJOR.MINOR.PATCH`, published versions are immutable, and Android's version code increases independently.

## Donations

If you want to support this development or ones similar to it, you can do it at [ko-fi.com/wwworm](https://ko-fi.com/wwworm). Please only do so if you can afford it, and always be financially responsible. I am grateful for any support given.
