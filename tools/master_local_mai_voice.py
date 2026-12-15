"""Master only synthetic M.A.I. lines. The clean synthetic cast masters stay intact."""
from pathlib import Path
import argparse, json, math, subprocess
import numpy as np
import soundfile as sf
from scipy import signal

p=argparse.ArgumentParser()
p.add_argument("clean",type=Path)
p.add_argument("pack",type=Path)
p.add_argument("--ffmpeg",required=True)
p.add_argument("--report",type=Path)
p.add_argument('--retakes',type=Path)
args=p.parse_args()
manifest=json.loads((args.pack/"voice_manifest.json").read_text(encoding="utf-8-sig"))
clips={k:v for k,v in manifest["clips"].items() if k.startswith("1:")}
take_index={}
if args.retakes and (args.retakes/"voice_manifest.json").is_file():
    take_index=json.loads((args.retakes/"voice_manifest.json").read_text(encoding="utf-8-sig"))["clips"]
assert all(v["file"].startswith("s01_t") for v in clips.values())
rate=24000
def filt(x, low, high):
    return signal.sosfilt(signal.butter(2,[low,high],btype="bandpass",fs=rate,output="sos"),x)
def db(x):
    return 20*math.log10(max(1e-8,float(np.sqrt(np.mean(np.square(x))))))
def shifted_layer(x):
    # A true independent pitch voice, retained at the exact same speech speed.
    result=subprocess.run([args.ffmpeg,"-nostdin","-hide_banner","-loglevel","error",
        "-f","f32le","-ar",str(rate),"-ac","1","-i","pipe:0","-af",
        "rubberband=pitch=0.749154:formant=preserved:pitchq=quality",
        "-f","f32le","pipe:1"],input=x.astype("<f4").tobytes(),stdout=subprocess.PIPE,
        check=True,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    sub=np.frombuffer(result.stdout,dtype="<f4")
    assert len(sub)>.80*len(x) and np.isfinite(sub).all()
    if len(sub)<len(x):sub=np.pad(sub,(0,len(x)-len(sub)))
    sub=filt(sub[:len(x)],185,4400)
    sub=np.pad(sub,(430,0))[:len(x)]   # 18 ms, a distinct voice, not an echo.
    sub*=min(2.,10**((db(x)-db(sub))/20))
    return sub

def conversational_take(x):
    # Follow the speaker's own stresses. Lift voiced peaks by at most
    # half a semitone, without shifting pauses or changing clip length.
    from scipy.interpolate import CubicSpline
    frames=np.arange(0,len(x),rate//100)
    power=np.add.reduceat(x.astype(np.float64)**2,frames)
    envelope=np.sqrt(signal.convolve(power,signal.windows.hann(17),mode="same"))
    emphasis=np.clip(envelope/max(1e-8,np.percentile(envelope,95)),0,1)
    t=np.arange(len(x))
    stress=np.interp(t,frames,emphasis)
    speed=1+np.clip(.044*(stress-stress.mean()),-.028,.028)
    pos=np.cumsum(speed)
    pos=(pos-pos[0])*((len(x)-1)/(pos[-1]-pos[0]))
    return CubicSpline(t,x)(pos).astype(np.float32)

def mix(x):
    if db(x)<-65:return x, -120.
    n=np.arange(len(x),dtype=np.float64)
    t=n/rate
    band=filt(x,115,6700)
    sub=shifted_layer(x)
    shimmer=filt(band*(.73*np.sin(2*np.pi*102.1*t)+.27*np.sin(2*np.pi*167.4*t+.45)),330,5150)
    main=.90*x+.10*band
    lower=.15*sub
    y=main+lower+.046*shimmer
    offset=db(x)-db(y)
    y*=10**(offset/20)
    peak=np.max(np.abs(y))
    if peak>.74:y*=.74/peak
    return y.astype(np.float32),db(lower)-db(main)
rows=[]
for k,v in clips.items():
    name=v["file"]
    retake=take_index.get(k)
    src=(args.retakes if retake and retake.get("sha")==v["sha"] else args.clean)/name
    dest=args.pack/name
    if not src.is_file():raise FileNotFoundError(src)
    x,sr=sf.read(src,dtype="float32")
    assert sr==rate and x.ndim==1 and np.isfinite(x).all()
    cue=int(k.split(":")[1])
    # Keep instructions, urgent calls and serious scenes at their natural pace.
    banter=9010<=cue<=9049 and cue not in (9020,9021,9035,9036,9037,9038,9039,9040,9041)
    if banter or cue in (279,347,351,628,630,640,671,686,694,709,717,719,740,744,760,762,769,815,909,953,959,964,968,970,1040,1042,1048):
        x=conversational_take(x)
    y, under_db=mix(x)
    tmp=dest.with_name(dest.stem+".mai.tmp.ogg")
    subprocess.run([args.ffmpeg,"-nostdin","-hide_banner","-loglevel","error","-y","-f","f32le","-ar",str(rate),"-ac","1","-i","pipe:0","-c:a","libvorbis","-q:a","5","-f","ogg",str(tmp)],input=y.astype("<f4").tobytes(),check=True,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    check,device_rate=sf.read(tmp,dtype="float32")
    assert device_rate==rate and len(check)==len(x) and np.isfinite(check).all()
    peak=float(np.max(np.abs(check)))
    delta=db(check-x)-db(x)
    difference=db(check)-db(x)
    lower_ok=-25<under_db<-11
    if peak>=.995 or (db(x)>-45 and not (-7.0<difference<1.5 and -26<delta<-2.5 and lower_ok)):
        raise ValueError(f"{name}: delta {delta:.2f} dB, gain {difference:.2f} dB, peak {peak:.3f}")
    tmp.replace(dest)
    rows.append(dict(file=name,seconds=round(len(x)/rate,3),peak=round(peak,3),difference_db=round(delta,2),gain_db=round(difference,2),under_voice_db=round(under_db,2)))
if args.report:args.report.write_text(json.dumps(rows,indent=2),encoding="utf-8")
g=[abs(r["gain_db"]) for r in rows if r["difference_db"]<0]
print(f"MAI_DUAL_VOICE {len(rows)} clips, same timing; median loudness change {np.median(g) if g else 0:.2f} dB",flush=True)
