#!/usr/bin/env python3
"""Build downloadable engine-only previews with offline JAR import."""
import argparse,hashlib,json,pathlib,re,shutil,subprocess,sys,tarfile,tempfile,zipfile
from paths import ROOT

VALIDATION_PENDING = "# Platform support\n\nThese packages were exported without a device validation record. Export success alone does not establish native execution, fresh JAR import or gameplay compatibility. Windows/macOS packages are unsigned. See README.md for platform requirements.\n"


def custom_templates(values):
    templates={}
    for value in values or []:
        platform,separator,path=value.partition('=')
        if not separator or platform not in {'linux','linux-arm64','windows','windows-arm64','macos','web'} or not path:
            raise ValueError('--template requires a desktop or web PLATFORM=PATH')
        if platform in templates:raise ValueError('Duplicate template for '+platform)
        template=pathlib.Path(path).expanduser().resolve()
        if not template.is_file():raise ValueError('No export template at '+str(template))
        templates[platform]=template
    return templates


def add_documents(folder):
    (folder/"VALIDATION.md").write_text(VALIDATION_PENDING)
    for name in ['README.md','LICENSE.md','THIRD_PARTY_NOTICES.md']:
        shutil.copyfile(ROOT/name,folder/name)
    (folder/"provenance").mkdir(exist_ok=True)
    for name in ["decoder-provenance.json","weapon-audio.json"]:
        shutil.copyfile(ROOT/"provenance"/name,folder/"provenance"/name)


def archive_build(folder,target,platform):
    """No private input/cache belongs in a release; preserve executable modes."""
    files=sorted(p for p in folder.rglob('*') if p.is_file() or p.is_symlink())
    if any(p.is_symlink() or p.suffix.lower() in {'.jar','.abyss','.class'} for p in files):
        raise ValueError('Private content or symlink in release staging')
    if platform in {'linux','linux-arm64'}:
        with tarfile.open(target,'w:gz') as archive:
            for p in files:archive.add(p,arcname='AbyssalEngine/'+p.relative_to(folder).as_posix(),recursive=False)
    else:
        with zipfile.ZipFile(target,'w',zipfile.ZIP_DEFLATED) as archive:
            for p in files:
                if platform=='macos' and p.name=='abyssal.zip':
                    with zipfile.ZipFile(p) as app:
                        for info in app.infolist():archive.writestr(info,app.read(info.filename))
                else:archive.write(p,p.relative_to(folder).as_posix())


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=pathlib.Path,required=True)
    parser.add_argument('--voice-pack',type=pathlib.Path,help='Bundle a generated English pack in every selected runtime')
    parser.add_argument('--version',default='0.1.0-preview.5')
    parser.add_argument('--platform',action='append',choices=['linux','linux-arm64','windows','windows-arm64','macos','web','android'])
    parser.add_argument('--godot',default=shutil.which('godot-4') or shutil.which('godot'))
    parser.add_argument('--version-code',type=int,default=5,help='Monotonically increasing Android version code')
    parser.add_argument('--validation',type=pathlib.Path,help='Player-facing platform support notes included with the release')
    parser.add_argument('--template',action='append',metavar='PLATFORM=PATH',help='Custom desktop or web release template; repeat for multiple platforms')
    parser.add_argument('--windows-template',type=pathlib.Path,help='Windows Direct3D 12 template with the AMD FSR integration and optionally NVIDIA DLSS for --streamline; must match the editor version (the bundled 4.7 patches are legacy)')
    parser.add_argument('--fsr-sdk',type=pathlib.Path,help='With --windows-template: directory prepared by prepare_fsr_sdk.py')
    parser.add_argument('--streamline',type=pathlib.Path,help='With --windows-template: also NVIDIA DLSS, from the directory prepared by prepare_streamline.py')
    parser.add_argument('--android-native-libs',type=pathlib.Path,help='Patched Godot platform/android/java/lib/libs directory')
    args=parser.parse_args()
    if not re.fullmatch(r'[0-9][A-Za-z0-9.-]{0,60}',args.version):parser.error('Invalid version identifier')
    if args.version_code<1:parser.error("Android version code must be positive")
    if bool(args.windows_template)!=bool(args.fsr_sdk):parser.error('The Windows template needs --fsr-sdk, and --fsr-sdk the template')
    if args.streamline and not args.windows_template:parser.error('--streamline needs --windows-template and --fsr-sdk')
    try:templates=custom_templates(args.template)
    except ValueError as error:parser.error(str(error))
    if args.windows_template and 'windows' in templates:parser.error('Choose --windows-template or --template windows=PATH, not both')
    output=args.output.expanduser().resolve()
    if output.is_relative_to(ROOT):parser.error('Keep releases outside the engine source tree')
    output.mkdir(parents=True,exist_ok=True)
    platforms=args.platform or ['linux','linux-arm64','windows','windows-arm64','macos','web','android']
    records=[]
    for platform in platforms:
        with tempfile.TemporaryDirectory(prefix='release-'+platform+'-',dir=output) as temp:
            folder=pathlib.Path(temp)/'build'
            # One x86-64 Windows package: the patched template starts on Vulkan
            # and offers Direct3D 12 with AMD FSR, or with NVIDIA DLSS, in
            # Settings. The vendor SDKs have no ARM build, so ARM Windows uses
            # the official template with Vulkan and OpenGL only.
            runtime_args=['--windows-template',str(args.windows_template),'--fsr-sdk',str(args.fsr_sdk)] if platform=='windows' and args.windows_template else []
            if runtime_args and args.streamline:runtime_args+=['--streamline',str(args.streamline)]
            if platform in templates:runtime_args+=['--template',str(templates[platform])]
            if args.voice_pack:runtime_args+=['--voice-pack',str(args.voice_pack)]
            if platform=='android' and args.android_native_libs:runtime_args+=['--android-native-libs',str(args.android_native_libs)]
            subprocess.run([sys.executable,str(ROOT/'tools/export_game.py'),'--platform',platform,'--output',str(folder),'--release','--godot',args.godot,'--version',args.version,'--version-code',str(args.version_code),*runtime_args],check=True)
            add_documents(folder)
            if args.validation:shutil.copyfile(args.validation,folder/"VALIDATION.md")
            name=f'abyssal-engine-{args.version}-{platform}'+('.tar.gz' if platform in {'linux','linux-arm64'} else '.apk' if platform=='android' else '.zip')
            target=output/name
            if target.exists():raise FileExistsError('Release archive already exists: '+str(target))
            if platform=="android":shutil.copyfile(folder/"abyssal.apk",target)
            else:archive_build(folder,target,platform)
            records.append({'platform':platform,'file':name,'bytes':target.stat().st_size,'sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'template':'release','signing':'unsigned' if platform in ['windows','windows-arm64','macos'] else 'release key' if platform=='android' else 'not applicable','direct_jar_import':True})
    metadata={'version':args.version,'channel':'preview' if '-' in args.version else 'release','source_manifest_sha256':hashlib.sha256((ROOT/'source-manifest.json').read_bytes()).hexdigest(),'artifacts':records,'testing':'See VALIDATION.md for actual execution results; export success is not device validation.'}
    (output/'VALIDATION.md').write_text(args.validation.read_text() if args.validation else VALIDATION_PENDING)
    (output/'release.json').write_text(json.dumps(metadata,indent=2)+'\n')
    (output/'SHA256SUMS').write_text(''.join(f"{r['sha256']}  {r['file']}\n" for r in records))
    print(json.dumps(metadata,indent=2))
if __name__=='__main__':main()
