#!/usr/bin/env python3
"""Export an engine-only game from manifest-listed source into an external directory."""
import argparse, hashlib, json, os, pathlib, re, shutil, subprocess, tempfile
from paths import ROOT, cache_home
from branding import ARTWORK, web_assets
from weapon_audio_assets import AUDIO, verify_audio
PLATFORMS={'web':('Web','index.html'),'linux':('Linux','abyssal.x86_64'),'linux-arm64':('Linux','abyssal.arm64'),'windows':('Windows Desktop','abyssal.exe'),'windows-arm64':('Windows Desktop','abyssal.exe'),'macos':('macOS','abyssal.zip'),'android':('Android','abyssal.apk')}
RECIPE = 'game/native/textures/reconstruction_recipe.json'

VIEWPORT_DEFAULT = '<meta name="viewport" content="width=device-width, user-scalable=no, initial-scale=1.0">'
VIEWPORT_MOBILE = '<meta name="viewport" content="width=device-width, user-scalable=no, initial-scale=1.0, viewport-fit=cover">'
MOBILE_HEAD = """\t\t<meta name="mobile-web-app-capable" content="yes">
\t\t<meta name="apple-mobile-web-app-capable" content="yes">
\t\t<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
\t\t<meta name="apple-mobile-web-app-title" content="Abyssal">
\t\t<meta name="theme-color" content="#03090e">
"""


def stage_mobile_page(html):
    """Make the hosted page behave like an app on a handheld browser."""
    if VIEWPORT_DEFAULT not in html and VIEWPORT_MOBILE not in html:
        raise ValueError('Cannot locate the viewport declaration')
    html = html.replace(VIEWPORT_DEFAULT, VIEWPORT_MOBILE, 1)
    if 'apple-mobile-web-app-capable' not in html:
        html = html.replace('</head>', MOBILE_HEAD + '</head>', 1)
    # Inline these small files so page and resize policy update together, even
    # when an installed app retains older cached runtime assets.
    for tag, name in [('style', 'viewport.css'), ('script', 'viewport.js')]:
        element = 'abyssal-' + name.replace('.', '-')
        html = re.sub(r'<'+tag+r' id="'+element+r'">[\s\S]*?</'+tag+r'>\s*', '', html)
        source = (ROOT/'browser'/name).read_text()
        html = html.replace('</head>', f'<{tag} id="{element}">\n{source}</{tag}>\n</head>', 1)
    return html


def stamp_web_build(output):
    """Version the game pack and runtime independently, including engine-only updates."""
    output=pathlib.Path(output)
    pack=output/'index.pck'
    digest=hashlib.sha256(pack.read_bytes()).hexdigest()
    pack_name=f'game-{digest}.pck'
    # Keep previous versioned packs available for pages opened during an export.
    shutil.copyfile(pack,output/pack_name)
    page=output/'index.html'
    html=page.read_text()
    match=re.search(r'const GODOT_CONFIG = (\{[^\n]+\});',html)
    if match is None:raise ValueError('Cannot locate Godot Web configuration')
    config=json.loads(match.group(1))
    config['canvasResizePolicy']=0
    config['mainPack']=pack_name
    config['fileSizes'].pop('index.pck',None)
    config['fileSizes'][pack_name]=pack.stat().st_size
    # A custom engine can change without changing the PCK. Static hosts may
    # cache the WASM for days, so its URL must change along with its JS loader.
    previous=config['executable']
    suffixes=['.js','.wasm','.audio.worklet.js','.audio.position.worklet.js','.side.wasm']
    runtime=[(suffix,output/(previous+suffix)) for suffix in suffixes if (output/(previous+suffix)).is_file()]
    if not all((output/(previous+suffix)).is_file() for suffix in ['.js','.wasm']):
        raise ValueError('Cannot locate the exported JavaScript and WebAssembly runtime')
    runtime_hash=hashlib.sha256()
    for suffix,path in runtime:
        runtime_hash.update(suffix.encode());runtime_hash.update(path.read_bytes())
    executable='engine-'+runtime_hash.hexdigest()[:16]
    for suffix,path in runtime:
        name=executable+suffix
        if path.name!=name:
            shutil.copyfile(path,output/name);path.unlink()
        if previous+suffix in config['fileSizes']:
            config['fileSizes'].pop(previous+suffix)
            config['fileSizes'][name]=(output/name).stat().st_size
    config['executable']=executable
    html=html[:match.start(1)]+json.dumps(config,separators=(',',':'))+html[match.end(1):]
    html=re.sub(r'src="'+re.escape(previous)+r'\.js(?:\?[^\"]*)?"',f'src="{executable}.js"',html)
    html=stage_mobile_page(html)
    html=web_assets(output,html)
    # Development-build identity stays outside Godot so cached game code cannot
    # report the identity of a newer export. It never accesses player storage.
    # It is recorded in the page head rather than drawn over the running game,
    # where it sat on top of the touch controls.
    html=re.sub(r'<div id="engine-build"[^>]*>.*?</div>\n?', '', html)
    html=re.sub(r'[ \t]*<meta name="engine-build"[^>]*>\n?', '', html)
    html=html.replace('</head>', f'\t\t<meta name="engine-build" content="{digest}">\n</head>', 1)
    temporary=page.with_suffix('.html.tmp');temporary.write_text(html);temporary.replace(page)
    return digest[:12]

# The Windows package, from a template with the vendor graphics SDKs: AMD's
# FidelityFX always, NVIDIA's Streamline as well when it is passed. Their
# splashes and the vendor artwork belong to the packages that bundle them.
SPLASHES = {'amd': 'game/ui/abyssal-splash-fsr.png', 'nvidia': 'game/ui/abyssal-splash-dlss.png'}
SDK_ARTWORK = (*SPLASHES.values(), 'game/ui/vendors/')
# NVIDIA's GeForce RTX badge and the splash made with it, from
# generate_branding.js --nvidia-badge. NVIDIA's marks are not Apache-2.0
# source, so the artwork stays outside the repository and comes in here.
NVIDIA_BADGE = 'nvidia-geforce-rtx-white.png'
NVIDIA_SPLASH = 'abyssal-splash-nvidia.png'
SPLASH_MILLISECONDS = 2500


# The compiled helpers each platform loads (accel/build.py writes them to
# game/accel/bin). The web build, and any platform whose library was not
# built, uses the GDScript twins in game/native/accel.gd instead.
ACCEL='game/accel/abyssal_accel.gdextension'
ACCEL_LIBRARIES={'linux':['libabyssal_accel.linux.x86_64.so'],'linux-arm64':['libabyssal_accel.linux.arm64.so'],
    'windows':['abyssal_accel.windows.x86_64.dll'],'windows-arm64':['abyssal_accel.windows.arm64.dll'],
    'macos':['libabyssal_accel.macos.dylib'],'android':['libabyssal_accel.android.arm64.so','libabyssal_accel.android.x86_64.so']}

def stage_accel(stage, platform):
    """Stage the compiled helpers for this platform where they are built;
    returns whether they were."""
    libraries=[ROOT/'game/accel/bin'/name for name in ACCEL_LIBRARIES.get(platform,[])]
    if not libraries:return False
    if not all(library.is_file() for library in libraries):
        print(f'{platform}: compiled helpers not built (python3 accel/build.py {platform}); the package uses the GDScript ones',file=__import__('sys').stderr)
        return False
    (stage/'accel/bin').mkdir(parents=True,exist_ok=True)
    shutil.copyfile(ROOT/ACCEL,stage/'accel'/pathlib.Path(ACCEL).name)
    for library in libraries:shutil.copyfile(library,stage/'accel/bin'/library.name)
    return True

def stage_project(stage, platform, version="0.1.0-preview.5", version_code=5, template=None, sdks=(), nvidia_artwork=None, voice_pack=None):
    names=json.loads((ROOT/'source-manifest.json').read_text())['files']
    for name in names:
        if not name.startswith('game/'):continue
        # The compiled helpers' description comes with their libraries alone.
        if name==ACCEL:continue
        # Vendor-attributed artwork belongs to the packages with their SDKs.
        if name.startswith(SDK_ARTWORK) and not sdks:continue
        # Only the splash the package shows; NVIDIA's artwork brings its own.
        shown=None if nvidia_artwork else SPLASHES['nvidia' if 'nvidia' in sdks else 'amd']
        if name.startswith(tuple(SPLASHES.values())) and name!=shown:continue
        if name.endswith('/NOTICE.md'):continue
        source=ROOT/name
        if source.is_symlink() or (source.suffix not in {'.gd','.gdshader','.gdshaderinc','.tscn','.godot','.uid','.svg','.otf','.import'} and name not in ARTWORK and name not in AUDIO and name != RECIPE):raise ValueError('Unexpected runtime source: '+name)
        if name in AUDIO:verify_audio(source,name)
        target=stage/pathlib.Path(name).relative_to('game');target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target)
    stage_accel(stage,platform)
    settings=stage/'project.godot'
    text=settings.read_text()
    if sdks:
        splash='res://'+str(pathlib.Path(SPLASHES['nvidia' if 'nvidia' in sdks else 'amd']).relative_to('game'))
        if nvidia_artwork:
            shutil.copyfile(nvidia_artwork/NVIDIA_SPLASH,stage/'ui'/NVIDIA_SPLASH);splash='res://ui/'+NVIDIA_SPLASH
            shutil.copyfile(nvidia_artwork/NVIDIA_BADGE,stage/'ui/vendors'/NVIDIA_BADGE)
            # About draws the badge far below its size: mipmaps keep it whole.
            (stage/'ui/vendors'/(NVIDIA_BADGE+'.import')).write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\nmipmaps/generate=true\n')
        text=text.replace('boot_splash/image="res://ui/abyssal-splash.png"','boot_splash/image="%s"'%splash)
        # The splash carries the vendors' attribution. Godot shows it only
        # until the first frame, a moment on a fast PC, so it is held.
        text=text.replace('boot_splash/use_filter=true\n','boot_splash/use_filter=true\nboot_splash/minimum_display_time=%d\n'%SPLASH_MILLISECONDS)
        # The credits name the SDKs the package bundles (graphics_credits.gd).
        text+='\n[abyssal]\n\n'+''.join(f'graphics_sdk/{sdk}=true\n' for sdk in sdks)
    # The title shows the package's version under its logo.
    text=text.replace('[application]\n','[application]\n\nconfig/version="%s"\n'%version,1)
    # Desktop x86-64 and ARM Windows keep the project's Forward+ renderer
    # (Vulkan), which the enhanced lighting is written for; the project falls
    # back to OpenGL by itself where no Vulkan device exists. ARM Windows
    # graphics ship Vulkan and Direct3D 12 drivers. Web and Android have no
    # Forward+; macOS and ARM Linux exports are unverified and stay on OpenGL.
    if platform not in {'linux','windows','windows-arm64'}:text=text.replace('renderer/rendering_method="forward_plus"','renderer/rendering_method="gl_compatibility"')
    # Android runs the Mobile renderer on Vulkan, with the same fallback to
    # OpenGL ES where the device has no usable Vulkan driver. The web has no
    # Vulkan or WebGPU path in this Godot: it stays on WebGL 2.
    if platform=='android':text=text.replace('renderer/rendering_method.mobile="gl_compatibility"','renderer/rendering_method.mobile="mobile"')
    if platform in {'web','android'}:
        text=text.replace('anti_aliasing/quality/msaa_3d=2','anti_aliasing/quality/msaa_3d=0').replace('atlas_size=8192','atlas_size=2048').replace('directional_shadow/size=4096','directional_shadow/size=1024')
    if platform in {'web','android','macos','linux-arm64'}:text=text.replace('[rendering]','[rendering]\n\ntextures/vram_compression/import_etc2_astc=true')
    settings.write_text(text)
    options={'texture_format/s3tc_bptc':'true','texture_format/etc2_astc':'false'}
    if platform=='web':options={'variant/extensions_support':'false','variant/thread_support':'false','vram_texture_compression/for_desktop':'true','vram_texture_compression/for_mobile':'true','html/export_icon':'true','html/canvas_resize_policy':'0','progressive_web_app/enabled':'false'}
    elif platform=='android':options={'architectures/armeabi-v7a':'false','architectures/arm64-v8a':'true','architectures/x86_64':'true','architectures/x86':'false','gradle_build/use_gradle_build':'true','gradle_build/min_sdk':'26','gradle_build/target_sdk':'36','package/unique_name':'"org.abyssal.engine"','package/name':'"Abyssal"','package/signed':'true','version/code':str(version_code),'version/name':json.dumps(version),'screen/immersive_mode':'true','permissions/internet':'false','permissions/vibrate':'true','permissions/read_external_storage':'false','permissions/write_external_storage':'false','permissions/manage_external_storage':'false'}
    elif platform=='macos':options={'application/bundle_identifier':'"org.abyssal.engine"','application/icon':'"res://ui/abyssal-icon.icns"','application/short_version':'"0.1"','application/version':'"0.1"','binary_format/architecture':'"universal"','codesign/codesign':'0','notarization/notarization':'0'}
    elif platform=='linux-arm64':options.update({'binary_format/architecture':'"arm64"','texture_format/etc2_astc':'true'})
    # ARM Windows graphics read the same BC textures as x86-64 Windows.
    elif platform=='windows-arm64':options['binary_format/architecture']='"arm64"'
    else:options['binary_format/architecture']='"x86_64"'
    if platform in {'windows','windows-arm64'}:options.update({'application/icon':'"res://ui/abyssal-icon.ico"','application/modify_resources':'true'})
    if platform=='android':options['launcher_icons/adaptive_monochrome_432x432']='"res://ui/abyssal-monochrome.svg"'
    if template:options['custom_template/debug']=options['custom_template/release']=json.dumps(str(template))
    header=f'''[preset.0]
name="{platform}"
platform="{PLATFORMS[platform][0]}"
runnable=true
export_filter="all_resources"
include_filter="native/textures/reconstruction_recipe.json"
exclude_filter=""
export_path=""
script_export_mode=1

[preset.0.options]
'''
    if voice_pack is not None:
        voice_dir=pathlib.Path(voice_pack).expanduser().resolve()
        manifest_path=voice_dir/"voice_manifest.json"
        if not manifest_path.is_file() or manifest_path.stat().st_size>262144:
            raise ValueError("Missing or oversized local voice manifest")
        manifest=json.loads(manifest_path.read_text(encoding="utf-8-sig"))
        if not isinstance(manifest,dict) or manifest.get("format")!=2 or manifest.get("language")!="en":
            raise ValueError("Expected an English v2 local voice pack")
        if not re.fullmatch(r"[a-f0-9]{64}",str(manifest.get("layout",""))):
            raise ValueError("Invalid voice pack layout")
        rows=manifest.get("clips")
        if not isinstance(rows,dict) or not 1<=len(rows)<=1500:
            raise ValueError("Invalid voice clip table")
        private=stage/"private_voice"
        private.mkdir()
        (private/"voice_manifest.json").write_text(json.dumps(manifest),encoding="utf-8")
        for key,row in rows.items():
            if not isinstance(row,dict) or not re.fullmatch(r"\d{1,2}:\d{1,4}",key):
                raise ValueError("Invalid dialogue cue")
            speaker,cue=map(int,key.split(":"))
            filename=f"s{speaker:02d}_t{cue:04d}.ogg"
            if speaker>14 or not cue or row.get("file")!=filename:
                raise ValueError("Invalid local voice filename")
            audio=voice_dir/filename
            if audio.is_symlink() or not audio.is_file() or not 4<audio.stat().st_size<=3145728:
                raise ValueError("Missing or oversized local recording: "+filename)
            with audio.open("rb") as stream:
                if stream.read(4)!=b"OggS":
                    raise ValueError("Expected Ogg audio: "+filename)
            shutil.copyfile(audio,private/(filename+".bin"))
        header=header.replace('include_filter="native/textures/reconstruction_recipe.json"',
            'include_filter="native/textures/reconstruction_recipe.json,private_voice/*.json,private_voice/*.bin"')
        if platform in {"windows","windows-arm64","linux","linux-arm64"}:
            options["binary_format/embed_pck"]="true"
    (stage/'export_presets.cfg').write_text(header+'\n'.join(f'{k}={v}' for k,v in options.items())+'\n')

WEB_HEADERS = """# Served by Cloudflare Pages and other static hosts that read _headers.
# The single-threaded Web export needs no cross-origin isolation.
/*
  X-Content-Type-Options: nosniff
  Referrer-Policy: no-referrer

/*.wasm
  Content-Type: application/wasm

# Game packs carry a content hash in their filename, so they never change in place.
/*.pck
  Cache-Control: public, max-age=31536000, immutable

/importer/vendor/*
  Cache-Control: public, max-age=604800
"""


def write_static_headers(output):
    """Emit a _headers file so static hosts serve WebAssembly and caching correctly."""
    (pathlib.Path(output)/'_headers').write_text(WEB_HEADERS)


def check_template(template, nvidia):
    """The template has AMD's integration, and NVIDIA's exactly when the
    package is to carry NVIDIA's runtime."""
    data=template.read_bytes()
    if b'amd_fidelityfx_loader_dx12.dll' not in data:raise ValueError('The Windows template lacks the AMD FidelityFX integration')
    if (b'sl.interposer.dll' in data)!=nvidia:raise ValueError('The Windows template must include NVIDIA Streamline exactly when --streamline is passed')


def stage_vendor_runtimes(output, fsr_sdk, streamline=None):
    """AMD's signed runtime, the DirectX Agility runtime, NVIDIA's production
    runtime when asked, and their license terms beside a Windows export from
    the patched engine. The game starts on Vulkan and loads none of them
    until a Direct3D 12 renderer is chosen in Settings (renderer_choice.gd)."""
    from prepare_fsr_sdk import DLLS as AMD_DLLS, NOTICES as AMD_NOTICES, AGILITY_FILES, AGILITY_CORE_SHA256, digest
    fsr_sdk=pathlib.Path(fsr_sdk)
    for name in AMD_DLLS:shutil.copyfile(fsr_sdk/'Kits/FidelityFX/signedbin'/name,output/name)
    if digest(fsr_sdk/'agility/x86_64/D3D12Core.dll')!=AGILITY_CORE_SHA256:raise ValueError('DirectX Agility runtime checksum mismatch')
    (output/'x86_64').mkdir(exist_ok=True);shutil.copyfile(fsr_sdk/'agility/x86_64/D3D12Core.dll',output/'x86_64/D3D12Core.dll')
    notices=output/'licenses/amd-fidelityfx';notices.mkdir(parents=True,exist_ok=True)
    for name in AMD_NOTICES:shutil.copyfile(fsr_sdk/name,notices/pathlib.Path(name).name)
    notices=output/'licenses/microsoft-directx-agility';notices.mkdir(parents=True,exist_ok=True)
    for name in AGILITY_FILES.values():
        if name.startswith('licenses/'):shutil.copyfile(fsr_sdk/'agility'/name,notices/pathlib.Path(name).name)
    if streamline:
        from prepare_streamline import DLLS, NOTICES
        streamline=pathlib.Path(streamline)
        for name in DLLS:shutil.copyfile(streamline/'bin/x64'/name,output/name)
        notices=output/'licenses/nvidia-streamline';notices.mkdir(parents=True,exist_ok=True)
        for name in NOTICES:shutil.copyfile(streamline/name,notices/name.replace('/','-'))


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--platform',choices=PLATFORMS,required=True);p.add_argument('--output',type=pathlib.Path,required=True,help='An external build directory');p.add_argument('--godot',default=os.environ.get('GODOT_PATH') or shutil.which('godot-4') or shutil.which('godot'));p.add_argument('--release',action='store_true',help='Release template; Android requires configured signing credentials');p.add_argument('--stage-only',action='store_true');p.add_argument('--version',default='0.1.0-preview.5');p.add_argument('--version-code',type=int,default=5);p.add_argument('--template',type=pathlib.Path,help='Custom desktop or web export template for the selected platform and build type');p.add_argument('--windows-template',type=pathlib.Path,help='Windows template with the AMD FSR integration and optionally NVIDIA DLSS for --streamline; must match the editor version (the bundled 4.7 patches are legacy)');p.add_argument('--fsr-sdk',type=pathlib.Path,help='Directory prepared by prepare_fsr_sdk.py');p.add_argument('--streamline',type=pathlib.Path,help='Also NVIDIA DLSS: SDK directory prepared by prepare_streamline.py');p.add_argument('--nvidia-artwork',type=pathlib.Path,help='With --streamline: a directory with NVIDIA\'s '+NVIDIA_BADGE+' and '+NVIDIA_SPLASH);p.add_argument('--android-native-libs',type=pathlib.Path,help='Patched Godot platform/android/java/lib/libs directory; supplied architectures replace the official native libraries');p.add_argument("--voice-pack",type=pathlib.Path,help="Optional external generated voices-en-v2 directory; only the manifest and Oggs are added to the build");args=p.parse_args()
    if args.template and (args.platform not in {'linux','linux-arm64','windows','windows-arm64','macos','web'} or args.windows_template):p.error('--template is for desktop or web exports and cannot be combined with --windows-template.')
    if args.android_native_libs and args.platform!='android':p.error('--android-native-libs is only supported for Android.')
    if args.version_code<1:p.error("Android version code must be positive")
    output=args.output.expanduser().resolve()
    if output.is_relative_to(ROOT):p.error('Export outside the source directory.')
    if not args.godot and not args.stage_only:p.error('Install Godot 4.8 and matching export templates, or pass --godot.')
    if bool(args.windows_template)!=bool(args.fsr_sdk) or (args.windows_template and args.platform!='windows'):p.error('The vendor SDK build needs --windows-template and --fsr-sdk, for x86-64 Windows only.')
    if args.streamline and not args.windows_template:p.error('--streamline needs --windows-template and --fsr-sdk.')
    if args.nvidia_artwork and not args.streamline:p.error('--nvidia-artwork needs --streamline.')
    selected_template=args.windows_template or args.template
    template=selected_template.expanduser().resolve() if selected_template else None
    if template and not template.is_file():p.error('No export template at '+str(template))
    if args.windows_template:check_template(template,bool(args.streamline))
    sdks=(('amd','nvidia') if args.streamline else ('amd',)) if args.windows_template else ()
    artwork=args.nvidia_artwork.expanduser().resolve() if args.nvidia_artwork else None
    if artwork and not all((artwork/name).is_file() for name in (NVIDIA_BADGE,NVIDIA_SPLASH)):p.error('--nvidia-artwork needs '+NVIDIA_BADGE+' and '+NVIDIA_SPLASH)
    # Same reviewed input set as source packaging. Exported resources never include the local cache.
    from package_source import source_files
    source_files()
    output.mkdir(parents=True,exist_ok=True)
    home=cache_home()/'exports';home.mkdir(parents=True,exist_ok=True)
    if args.stage_only:
        stage=output/'project';stage.mkdir(exist_ok=False);stage_project(stage,args.platform,args.version,args.version_code,template,sdks,artwork,args.voice_pack);print(stage);return
    with tempfile.TemporaryDirectory(prefix=args.platform+'-',dir=home) as temporary:
        stage=pathlib.Path(temporary);stage_project(stage,args.platform,args.version,args.version_code,template,sdks,artwork,args.voice_pack)
        if args.platform=='android':
            from android_runtime import stage as stage_android
            stage_android(stage,args.godot,args.release,args.android_native_libs.expanduser().resolve() if args.android_native_libs else None)
        subprocess.run([args.godot,'--headless','--path',str(stage),'--editor','--import','--quit'],check=True)
        subprocess.run([args.godot,'--headless','--path',str(stage),'--export-release' if args.release else '--export-debug',args.platform,str(output/PLATFORMS[args.platform][1])],check=True)
    if args.platform=='web':
        from browser_runtime import stage as stage_browser_runtime
        stage_browser_runtime(output)
        write_static_headers(output)
        print('Web build:',stamp_web_build(output))
    if args.platform in {"linux","linux-arm64","windows","windows-arm64","macos"}:
        from desktop_runtime import stage as stage_desktop_runtime, embed_macos
        stage_desktop_runtime(output,args.platform)
        if args.platform=="macos":embed_macos(output)
    if args.windows_template:stage_vendor_runtimes(output,args.fsr_sdk,args.streamline)
    # Preserve bundled engine attribution in native/web distributions as well as source.
    subprocess.run([args.godot,'--headless','--script',str(ROOT/'tools/export_notices.gd'),'--',str(output/'GODOT_LICENSES.txt')],check=True)
    shutil.copyfile(ROOT/'THIRD_PARTY_NOTICES.md',output/'THIRD_PARTY_NOTICES.md')
    (output/'licenses').mkdir(exist_ok=True)
    for name in ['Apache-2.0.txt','OFL-1.1.txt','CC0-1.0.txt','Pixabay-Content-License.txt']:shutil.copyfile(ROOT/'licenses'/name,output/'licenses'/name)
    print(output/PLATFORMS[args.platform][1])
if __name__=='__main__':main()
