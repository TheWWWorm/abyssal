#!/usr/bin/env python3
"""Build the compiled helpers (abyssal_accel.c) for every exported platform.

  python3 accel/build.py [--zig ZIG] [--ndk NDK] [platform ...]

Platforms: linux, linux-arm64, windows, windows-arm64, macos, android.
Desktop libraries are cross-compiled with Zig (zig cc), Android's with the
Android NDK's clang. They go to game/accel/bin/, named as
game/accel/abyssal_accel.gdextension expects; the macOS one is universal
(arm64 + x86_64). A platform whose compiler is missing is skipped with a
message, and the game uses its GDScript helpers there, as the web build
always does.
"""
import argparse
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = HERE / "abyssal_accel.c"
BIN = HERE.parent / "game" / "accel" / "bin"
# Paths of the build machine are kept out of the libraries.
FLAGS = ["-std=c11", "-O2", "-Wall", "-Wextra", "-Wno-cast-function-type", "-fvisibility=hidden", "-ffp-contract=off", "-shared",
         f"-ffile-prefix-map={HERE}=accel", "-g0"]
ANDROID_API = 24


def run(cmd):
    print("  " + " ".join(str(c) for c in cmd))
    subprocess.run([str(c) for c in cmd], check=True)


def zig_cc(zig, target, output, extra=()):
    run([zig, "cc", "-target", target, *FLAGS, *extra, "-o", output, SOURCE])


def fat_macho(slices, output):
    """Joins thin Mach-O files into one universal file (what lipo -create does)."""
    align = 14
    header = struct.pack(">II", 0xCAFEBABE, len(slices))
    entries, blobs = b"", []
    offset = 1 << align
    for path in slices:
        data = Path(path).read_bytes()
        cputype, cpusubtype = struct.unpack("<ii", data[4:12])
        entries += struct.pack(">iiIII", cputype, cpusubtype, offset, len(data), align)
        blobs.append((offset, data))
        offset = (offset + len(data) + (1 << align) - 1) & ~((1 << align) - 1)
    out = bytearray(header + entries)
    for at, data in blobs:
        out += b"\0" * (at - len(out)) + data
    Path(output).write_bytes(bytes(out))


def linux(zig, ndk):
    zig_cc(zig, "x86_64-linux-gnu.2.28", BIN / "libabyssal_accel.linux.x86_64.so", ["-fPIC", "-s", "-lm"])


def linux_arm64(zig, ndk):
    zig_cc(zig, "aarch64-linux-gnu.2.28", BIN / "libabyssal_accel.linux.arm64.so", ["-fPIC", "-s", "-lm"])


def windows_target(zig, triple, name):
    # Zig writes an import library and debug files beside the DLL; only the
    # DLL is kept.
    with tempfile.TemporaryDirectory() as tmp:
        dll = Path(tmp) / "abyssal_accel.dll"
        zig_cc(zig, triple, dll, ["-s"])
        shutil.copy(dll, BIN / name)


def windows(zig, ndk):
    windows_target(zig, "x86_64-windows-gnu", "abyssal_accel.windows.x86_64.dll")


def windows_arm64(zig, ndk):
    windows_target(zig, "aarch64-windows-gnu", "abyssal_accel.windows.arm64.dll")


def macos(zig, ndk):
    with tempfile.TemporaryDirectory() as tmp:
        slices = []
        for arch in ("aarch64", "x86_64"):
            thin = Path(tmp) / f"{arch}.dylib"
            zig_cc(zig, f"{arch}-macos.11.0", thin, ["-fPIC", "-s", "-Wl,-install_name,@rpath/libabyssal_accel.macos.dylib"])
            slices.append(thin)
        fat_macho(slices, BIN / "libabyssal_accel.macos.dylib")


def android(zig, ndk):
    tools = Path(ndk) / "toolchains/llvm/prebuilt/linux-x86_64/bin"
    for arch, triple in (("arm64", "aarch64-linux-android"), ("x86_64", "x86_64-linux-android")):
        clang = tools / f"{triple}{ANDROID_API}-clang"
        if not clang.exists():
            raise FileNotFoundError(clang)
        # 16 KB pages: required by recent Android devices.
        run([clang, *FLAGS, "-fPIC", "-s", "-Wl,-z,max-page-size=16384", "-o", BIN / f"libabyssal_accel.android.{arch}.so", SOURCE, "-lm"])


PLATFORMS = {"linux": linux, "linux-arm64": linux_arm64, "windows": windows, "windows-arm64": windows_arm64,
             "macos": macos, "android": android}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--zig", default=os.environ.get("ZIG", shutil.which("zig") or "zig"))
    parser.add_argument("--ndk", default=os.environ.get("ANDROID_NDK_ROOT", ""))
    parser.add_argument("platforms", nargs="*", default=list(PLATFORMS))
    args = parser.parse_args()
    unknown = [name for name in args.platforms if name not in PLATFORMS]
    if unknown:
        parser.error("unknown platform: " + ", ".join(unknown))
    BIN.mkdir(parents=True, exist_ok=True)
    skipped = []
    for name in args.platforms:
        needs = args.ndk if name == "android" else args.zig
        if not needs or (name != "android" and not shutil.which(needs)) or (name == "android" and not Path(needs).is_dir()):
            skipped.append(name)
            continue
        print(name)
        PLATFORMS[name](args.zig, args.ndk)
    for library in sorted(BIN.iterdir()):
        data = library.read_bytes()
        if str(HERE).encode() in data or b"/home/" in data or b"/tmp/" in data:
            print(f"{library.name}: contains a local path", file=sys.stderr)
            return 1
    for name in skipped:
        print(f"{name}: compiler not found, skipped", file=sys.stderr)
    return 1 if skipped and len(skipped) == len(args.platforms) else 0


if __name__ == "__main__":
    sys.exit(main())
