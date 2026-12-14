#!/usr/bin/env python3
"""Run engine regression checks without bundling proprietary test fixtures."""
import argparse, pathlib, subprocess, sys, shutil, tempfile
from paths import ROOT

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--cache',type=pathlib.Path,required=True);p.add_argument('--godot',default=shutil.which('godot-4') or shutil.which('godot'));p.add_argument('--gpu',action='store_true');p.add_argument('--compatibility',action='store_true');args=p.parse_args()
    if not args.godot:p.error('Pass --godot or install Godot 4.8')
    cache=args.cache.resolve()
    from pack_content import pack
    temporary=tempfile.TemporaryDirectory(prefix="abyssal-pack-check-")
    portable=pathlib.Path(temporary.name)/"private.abyss"
    pack(cache,portable)
    cases={
        "model_deformation_check.gd":cache,
        "torpedo_model_check.gd":None,
        "platform_input_check.gd":cache,
        "gamepad_ui_check.gd":cache,
        "menu_feedback_check.gd":cache,
        "readability_check.gd":cache,
        "settings_layout_check.gd":None,
        "ocean_atmosphere_check.gd":cache,
        "ocean_options_check.gd":cache,
        "content_pack_check.gd":portable,
        'native_session_check.gd':cache/'native-data.json',
        'modern_gameplay_check.gd':cache/'native-data.json',
        'cooldown_presentation_check.gd':cache/'native-data.json',
        'native_coordinates_check.gd':cache/'native-data.json',
        'gate_clearance_check.gd':cache/'native-data.json',
        'world_spacing_check.gd':cache,
        'provenance_rules_check.gd':cache/'native-data.json',
        'native_travel_check.gd':cache/'native-data.json',
        'native_navigation_check.gd':cache/'native-data.json',
        'native_open_world_mission_check.gd':cache/'native-data.json',
        'story_rendezvous_check.gd':cache/'native-data.json',
        'actor_visibility_check.gd':cache,
        'native_stream_check.gd':cache,
        'engine_ui_check.gd':cache,
        'weapon_audio_check.gd':cache,
        'weapon_options_check.gd':cache,
        'weapon_origin_check.gd':cache,
        'combat_feedback_check.gd':cache,
        'catch_feedback_check.gd':cache,
        'trip_tallies_check.gd':cache,
        'demo_session_check.gd':cache,
        'demo_ui_check.gd':cache,
        'dock_milestone_check.gd':cache,
        'title_save_check.gd':cache,
        'popup_drag_check.gd':cache,
        'engine_stream_check.gd':cache,
        'station_shadow_check.gd':cache,
        'graphics_quality_check.gd':cache,
        'mods_check.gd':cache,
        'mod_texture_ui_check.gd':cache,
        'texture_filtering_check.gd':cache,
        'preview_antialiasing_check.gd':cache,
        'reconstruction_check.gd':None,
        'reconstruction_startup_check.gd':cache,
        'engine_language_check.gd':cache,
        'wiki_check.gd':cache/'native-data.json',
        'discord_presence_check.gd':cache,
    }
    failures=[]
    for name,argument in cases.items():
        command=[args.godot,'--path',str(ROOT/'game')]
        if not args.gpu:command+=['--headless']
        # Named either way: a renderer chosen in this machine's game settings
        # (renderer_choice.gd) must not change what the checks run on.
        command+=['--rendering-method','gl_compatibility' if args.compatibility else 'forward_plus']
        command+=['--script',str(ROOT/'tests'/name)]
        if argument is not None:command+=['--',str(argument)]
        try:
            result=subprocess.run(command,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=180)
            bad=result.returncode!=0 or 'SCRIPT ERROR:' in result.stdout or 'ERROR:' in result.stdout
            print(('FAIL ' if bad else 'PASS ')+name,flush=True)
            print(result.stdout.strip(),flush=True)
            if bad:failures.append(name)
        except subprocess.TimeoutExpired:
            failures.append(name);print('FAIL '+name+' (timeout)',flush=True)
    print(f'{len(cases)-len(failures)}/{len(cases)} checks passed')
    temporary.cleanup()
    return bool(failures)
if __name__=='__main__':sys.exit(main())
