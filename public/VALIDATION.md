# Abyssal 1.33.1 validation

Windows testing used Godot 4.8 stable and an imported Sony Ericsson DEEP data set. All 47 headless game checks passed.

Frame pacing was measured on a Retroid Pocket 5 at 1920x1080 and 60 Hz, with debug builds of the game code and an early-game save. The same dive ran at 30 FPS on 1.33.0 and at 60 FPS with this update. The longest frame in normal flight fell from about 45 ms to about 20 ms. Busy fights and other devices were not measured. The signed release APK was not played on a handset.

Each runtime package includes 655 synthesized English clips. Supply your own compatible DEEP JAR. No original JAR, imported cache or voice model weights are distributed.

Desktop packages are unsigned. The macOS package targets Apple Silicon. Exports do not establish device compatibility. No macOS or ARM desktop playthrough was performed.
