#!/usr/bin/env python3
"""Build a private English voice pack from a locally imported DEEP copy."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

UI_ONLY={"6:257","6:284","6:285","6:286","6:287","1:139","13:92","13:228"}

def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))

def layout(data):
    """Match the Godot 4.8 dialogue-layout serializer (raw JSON numbers are float Variants)."""
    def raw_numbers(row):
        return [raw_numbers(item) for item in row] if isinstance(row,list) else float(row)
    if data["importer"]!="native-6":
        raise ValueError("Reimport with a current Abyssal build")
    bo=data["constants"]["bo"]
    e=data["constants"]["e"]
    story={key:raw_numbers(bo[key]) for key in ("a:[[S","b:[[S")}
    if any(len(rows)!=len(data["campaign"]) for rows in story.values()):
        raise ValueError("Dialogue chapter counts do not match")
    radio={str(ch):[[int(row["speaker"]),int(row["text_id"])] for row in rows] for ch,rows in data["timelines"].items()}
    procedural={key:raw_numbers(e[key]) for key in ("k:[S","l:[S","m:[S","n:[S","o:[S")}
    payload=json.dumps({"schema":1,"story":story,"radio":radio,"procedural":procedural},
        ensure_ascii=False,separators=(",",":"),sort_keys=True)
    return hashlib.sha256(payload.encode()).hexdigest()

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache",type=Path,help="Folder containing your own English native-data.json")
    parser.add_argument("voice_design",type=Path,nargs="?",help="Downloaded Qwen3-TTS 1.7B VoiceDesign directory")
    parser.add_argument("base",type=Path,nargs="?",help="Downloaded Qwen3-TTS 1.7B Base directory")
    parser.add_argument("--ffmpeg",default=shutil.which("ffmpeg"),help="FFmpeg with rubberband and libvorbis")
    parser.add_argument("--batch",type=int,default=3)
    parser.add_argument("--output",type=Path,help="Voice pack directory, by default voices-en-v2 inside the imported cache")
    parser.add_argument("--reuse-clean-recordings",type=Path,help="Reuse the unprocessed output of a previous local bake")
    args=parser.parse_args()
    if not args.ffmpeg:parser.error("Install FFmpeg or pass --ffmpeg")
    if args.batch<1:parser.error("--batch must be positive")
    cache=args.cache.resolve()
    data=read(cache/"native-data.json")
    if data.get("language")!="en":parser.error("Start with your own English copy of DEEP")
    profile=data["jar_sha256"]
    if not re.fullmatch(r"[a-f0-9]{64}",profile):parser.error("Invalid imported-content profile")
    cue_layout=layout(data)
    clean=args.reuse_clean_recordings
    tools=Path(__file__).resolve().parent
    if clean is None:
        if not args.voice_design or not args.base:parser.error("Provide the VoiceDesign and Base models")
        subprocess.run([sys.executable,str(tools/"bake_local_english_voice.py"),str(cache),str(args.voice_design.resolve()),
            "--clone-model",str(args.base.resolve()),"--voice-dir","voices-en-base-qa","--batch",str(args.batch),
            "--ffmpeg",args.ffmpeg],check=True)
        clean=cache/"voices-en-base-qa"
    clean=clean.resolve()
    index=read(clean/"voice_manifest.json")
    if index.get("profile")!=profile or index.get("language")!="en" or index.get("format")!=2:
        parser.error("The clean recordings must match your imported English JAR")
    selected={k:v for k,v in index["clips"].items() if k not in UI_ONLY}
    if not selected:raise ValueError("No character recordings found")
    dest=(args.output or cache/"voices-en-v2").resolve()
    if dest==clean:parser.error("The installed pack must be separate from the clean recordings")
    if dest.exists():
        if not (dest/"voice_manifest.json").is_file() or read(dest/"voice_manifest.json").get("profile")!=profile:
            parser.error("Output already contains a different pack; choose an empty output directory")
        # No files outside the selected manifest are overwritten.
    dest.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="abyssal-voice-install-",dir=dest.parent) as temp:
        stage=Path(temp)
        for key,row in selected.items():
            speaker,text_id=map(int,key.split(":"))
            expected=f"s{speaker:02d}_t{text_id:04d}.ogg"
            if row["file"]!=expected:raise ValueError("Invalid local recording name")
            p=clean/expected
            if not p.is_file() or p.stat().st_size>3145728:raise ValueError("Missing or oversized local recording")
            shutil.copyfile(p,stage/expected)
        manifest={"format":2,"profile":profile,"language":"en","layout":cue_layout,"clips":selected}
        (stage/"voice_manifest.json").write_text(json.dumps(manifest,separators=(",",":")),encoding="utf-8")
        subprocess.run([sys.executable,str(tools/"master_local_mai_voice.py"),str(clean),str(stage),
            "--ffmpeg",args.ffmpeg],check=True)
        dest.mkdir(exist_ok=True)
        for p in stage.glob("*.ogg"):p.replace(dest/p.name)
        (stage/"voice_manifest.json").replace(dest/"voice_manifest.json")
    print(f"Installed {len(selected)} private recordings in {dest}. The game enables them automatically.",flush=True)
if __name__=="__main__":
    main()
