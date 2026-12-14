# Abyssal 1.31.0 validation

- Engine/editor/export templates: Godot 4.8 stable, official templates.
- Windows x86-64: tested on real hardware. Imported a user-supplied DEEP 1.0.8 JAR; checked the catch-and-dock flow, save reload, controller/menu behavior, and optional cross-language voice playback.
- The catch-and-dock defect reproduced on the same pre-release code on both Godot 4.7.2 and 4.8. The fix passed all 21 dock checks with 4.8.
- Linux x86-64/ARM64, Windows ARM64 and macOS: build exports, not newly verified on this hardware. Desktop packages are unsigned.
- Browser: separate engine-only export. No dialogue recordings are distributed or played by the browser.
- No new Android APK: the existing Android release and signing identity were not changed.
- No original game data, converted cache, English recordings, or Qwen model is included. Import your own DEEP JAR.
- The legacy custom Windows DLSS/FSR engine patches are not part of the stock 4.8 build. Previous releases remain available.