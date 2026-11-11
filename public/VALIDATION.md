# Platform support — Abyssal 1.30.0

All seven packages contain the engine and local import tools. Original game content is imported from a compatible DEEP JAR supplied by the player.

## Compiled helpers

The Windows (x86-64 and ARM64), Linux (x86-64 and ARM64), macOS (universal) and Android (arm64-v8a and x86-64) packages include a small compiled helper library built from `accel/abyssal_accel.c`. It computes fish, wake bubbles, effect sprites, engine trails, model meshes and surface maps. Each function has a scripted twin in `game/native/accel.gd` that gives identical results. The game uses the twin when the library is missing or cannot load. The Web package always uses the twins.

## Executed checks

All 46 engine regression checks pass against the exported Linux game resources, run with the Linux helper library loaded. The packaged Linux game was confirmed to load the helper library. Comparison runs during development showed matching results from the compiled helpers and their scripted twins for fish, wake, sprites, model meshes and surface maps across every model in a full content import. All 68 Python tests pass. The translation check reports no missing or invalid entries, and no missing glyphs, across 14 translated catalogs.

Rendered checks run on Windows 11 with an NVIDIA GeForce RTX 3090 Ti. The packaged Windows x86-64 executable starts on Vulkan and OpenGL. On both renderers, the packaged Windows game resources, with the Windows helper library, pass the translated-settings regression across 15 languages, desktop and touch fonts, and four window sizes: 120 combinations per renderer. They also pass checks of the empty title, Russian settings at 1280×720, 900×1600 and 2400×1080, and starting a new game from a Russian JAR and flying in open water with small fish nearby. Captures from both renderers are inspected; engine trails show in flight.

The Linux package's bundled offline importer converts the Russian Sony Ericsson DEEP 1.0.3 JAR into a content pack. The compiled Web build runs in Linux WebKit 26.5. It imports the English Nokia 1.0.3 low-detail JAR through its file picker, starts a new game and shows the first tutorial dialogue in open water. No shader-compilation or network-request errors are observed. The only page errors come from the test machine having no audio device.

The Android APK passes signature and 16 KiB alignment verification and retains the existing release certificate. It identifies itself as `org.abyssal.engine` version 1.30.0 with version code 102, contains the helper library for arm64-v8a and x86-64, and requests no network or broad storage permission.

All seven exported importer source archives match the current source. Archive inspection checks nested game packs and the source ZIP for private assets. The eight NVIDIA DLLs in the Windows x86-64 package match the checksum-verified official Streamline SDK byte for byte. The local RTX 30-series frame-generation modification is excluded. SHA-256 checksums accompany the downloads.

## Limitations

Windows on ARM, macOS, Linux ARM64 and Android device execution is not repeated for this release. The compiled helpers are therefore executed only on Linux x86-64 and Windows x86-64; on the other platforms they are built and packaged but not run. The Windows on ARM package has never been run on ARM hardware. The reduction in per-frame work was measured on a desktop PC; phone temperature and battery use are not measured. Windows Direct3D 12, vendor upscaling and frame generation are not exercised in these tests. Windows and macOS packages are unsigned, and macOS is not notarized. Direct3D 12 with AMD FSR or NVIDIA DLSS requires the Microsoft Visual C++ x64 runtime and is available in the x86-64 Windows package only.

No physical iPhone, iPad or macOS Safari execution is performed. Browser play requires WebGL 2 and HTTPS or localhost. Linux WebKit checks do not establish Apple-device performance. HDR output and performance on integrated or low-memory GPUs are not checked.
