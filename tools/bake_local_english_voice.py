from pathlib import Path
import argparse, collections, hashlib, json, os, re, shutil, subprocess, time
os.environ.setdefault("HF_HUB_OFFLINE","1")
os.environ.setdefault("TRANSFORMERS_OFFLINE","1")
import numpy as np
import soundfile as sf
import torch
from qwen_tts import Qwen3TTSModel
from qwen_tts.core.models.modeling_qwen3_tts import Qwen3TTSSpeakerEncoder, mel_spectrogram
from qwen_tts.core.models.configuration_qwen3_tts import Qwen3TTSSpeakerEncoderConfig
from safetensors.torch import load_file
p=argparse.ArgumentParser()
p.add_argument("content",type=Path);p.add_argument("model",type=Path)
p.add_argument("--batch",type=int,default=4); p.add_argument("--audit",action="store_true")
p.add_argument("--ffmpeg",default=shutil.which("ffmpeg"))
p.add_argument("--speaker-encoder",type=Path,help="Only for the optional experimental embedding route; local speaker encoder safetensors, with Qwen config in a sibling .json")
p.add_argument("--clone-model",type=Path,help="Local Qwen3-TTS Base model for reference-locked casting")
p.add_argument("--voice-dir",default="voices-en-v2",choices=["voices-en-v2","voices-en-base-qa"])
p.add_argument("--opening-only",action="store_true",help="Render only the opening and early guidance into the private pack")
p.add_argument("--only-ids",type=int,nargs="+",help="Render all speakers for these source string IDs in an isolated retake cache")
a=p.parse_args()
if not a.clone_model and not a.speaker_encoder and not a.audit:
    p.error("Supply --clone-model with a local Qwen3-TTS Base directory.")
data=json.loads((a.content/"native-data.json").read_text(encoding="utf-8-sig"))
assert data["language"]=="en" and len(data["campaign"])==48
st=data["strings"]; e=data["constants"]["e"]; bo=data["constants"]["bo"]
names=["Pilot","M.A.I.","Ayumi","Raymond","Pierre","Leah","Colonist","Rebel","Fenko","Jack","Pirate","Raoul","Colin","Dispatcher"]
cast=[
"Adult male freelance diver, late twenties. Conversational English, slightly rough mid-low register, direct and wry, initially a reluctant outsider. A human speaking a few inches from a headset mic.",
"Female-presenting ship computer. Clean, mid-high, crisp warm voice with quick responsive phrasing; dry wit and a slightly maddening confidence. A character, not a lifeless GPS. No computer beeps.",
"Adult woman, alert and self-possessed. Cool, precise alto with a dry forward resonance and clear low notes. Discreet, practical, understated warmth with someone she trusts.",
"Adult man, early middle age, smooth measured low baritone that becomes strained under pressure. Charming if it buys time; defensiveness can crack the poise.",
"Adult man, mature tenor with a gentle French inflection in fluent English, warm and impatient when events corner him, every word intelligible, no caricature.",
"Adult woman, warm resonant lower mezzo, grounded even when frightened, controlled breath and candid phrasing. Quiet strength rather than formality.",
"Adult man, colony infrastructure dispatcher, older and weathered, plain practical diction and a moderately low grainy voice. Tired of repeating himself.",
"Adult woman, resistance field operator, compact mid-low sturdy radio voice with restrained urgency. Private and decisive, not an announcer.",
"Adult man, low textured but precise voice, a little weary, close dry headset sound. Well practised at staying composed.",
"Adult man, older colony boss, rough low male baritone, quick impatient ends to sentences and an air of superiority. Not a cartoon boss.",
"Adult man, rough and slightly nasal mid-low radio voice, cocky and quick with hard consonants, unnerving when he drops the swagger.",
"Adult man, earnest medium baritone with rounded vowels and a slightly breathy onset. Direct and fallible; hold back any pomp.",
"Adult man, younger, slightly high-mid forward resonance, agile diction with an edge. Alert and impatient but does not bark.",
"Adult female station contract dispatcher, dry clear neutral alto. Familiar commercial radio cadence, never grand or computer-generated sounding."
]
ctx=[
"First departure and the novice diver's orientation.","The novice is learning to fish and M.A.I. pokes at his reluctance.","Jack Dawn wants real results and looks down on the new pilot.","Buy the first weapon; impatience turns to resolve.","First pirate search yields nothing. The pilot is starting to take the threats seriously.","The first pirate fight is happening near the colony; short practical radio calls.","Explain stream travel and get underway; the mission is changing.","Nautilus hunt: give a field briefing, then acknowledge the catch.","Reorient at the next holding, feeling events gathering pace.","A mercenary job makes the danger more personal.","Defend life capsules. A vulnerable target raises the stakes.","During travel the characters can catch their breath, but no one is at ease.","Contact with resistance makes motives and loyalties uncertain.","Confederates need extraction, keep the radio direct and watchful.","Leah needs safe passage to Holos, speak to specific people, not a crowd.","The resistance needs supplies. Facts, leverage, restrained impatience.","Espionage. Don't broadcast more than you need to; mistrust under the line.","A lead emerges about the resistance head. Keep it discreet.","Finding a hidden figure is delicate; direction is scarce and trust is earned.","Defend a vulnerable group underwater, give a clear actionable warning.","A route between stations after the last operation.","A pirate gang is in range; tactics and stakes first, no theatrics.","Brief reset between dangerous jobs; listeners already know the world.","Mines are closing off the route. Read the contact precisely and stay alive.","An intermediate debrief; logistics are important, no announcement voice.","A person is at risk; the job is escort, not an abstract mission.","Growing political pressure. Old allies and enemies start sounding different.","Raymond's confrontation. Let recognition or betrayal break through quietly; the threats are personal.","After the confrontation, reassess and keep moving.","The convoy depends on the pilot. Brief under pressure, debrief with relief if appropriate.","Returning from the convoy, figuring out the next step.","The Biotek generator is part of a plan; the technical details matter.","Move between people and gear. Steady undercurrent of uncertainty.","Eclipse project begins. Technical briefings are clipped and concrete.","Working toward the Eclipse, patience is fraying.","Eclipse assembly and its cost in trust; keep conversations close.","A pause on the way to machinery. Quiet urgency stays under the surface.","More work and uncertainty about the prototype.","Travel while the plan takes shape, no generic dramatic cadence.","The PCR incubator is necessary; the explanation should be intelligible.","Trouble around the incubator. Stakes are genuine, even if a line jokes.","Finish the incubator job, deliberate and tired.","Field test. Pride or disbelief gives way to precise observations.","Assault on Fiir. Tactical urgency with no unnecessary yelling.","Before the offensive, read the aftermath with a moment of stillness.","First offensive. People on the radio can lose each other.","Before the last offensive, keeps fear in check; focus on the next action.","Final offensive. Difficult choices and dangerous radio contact. Preserve the differences between warning, threat and farewell."
]
assert len(ctx)==48
names.append("Female Pilot")
cast.append("Adult woman freelance diver, late twenties, a grounded low mezzo with clear midrange, plain conversational English, slightly rough around the edges, skeptical dry humor. Human, close headset, distinctly different from M.A.I. Do not speak like a radio announcer.")
ids={}
def add(s,i,chap=None,phase=""):
    s,i=int(s),int(i)
    if i<=0 or not (0<=s<len(cast)) or i>=len(st) or not st[i].strip():return
    ids.setdefault((s,i),[]).append((chap,phase))
for label,key in [("briefing","a:[[S"),("debrief or encounter","b:[[S")]:
    for ch,values in enumerate(bo[key]):
        for n in range(0,len(values)-1,2): add(values[n],values[n+1],ch,label)
for ch,values in data["timelines"].items():
    for line in values: add(line["speaker"],line["text_id"],int(ch),"live radio")
for i in [*e["o:[S"],280,281,*range(342,353)]:add(1,i,None,"flight guidance or setback")
for key in ["k:[S","l:[S","m:[S","n:[S"]:
    for i in e[key]:add(13,i,None,"contract desk")

# Ship-specific substitutions remain exact on screen, but recordings refer to actions, not to one controller.
KEYED={637:{"0":"the station's Help action"},638:{"0":"Help"},270:{"0":"the dock control"},271:{"0":"the dock control"},342:{"0":"the dock control","9":"the autopilot control"},343:{"0":"the dock control","9":"the autopilot control"},346:{"3":"your boost control"},633:{"9":"the autopilot control"},641:{"9":"the autopilot control"},642:{"1":"the weapon switch","7":"the autofire control"},649:{"1":"the weapon switch"}}
def speech(t, i):
    t=t.replace("\\n","\n").replace("\u0000","").replace("\u001c"," ")
    # Card titles are shown with the caption; speaking a bracketed header aloud is distracting.
    t=re.sub(r"^\s*\[[^]\n]+\]\s*","",t)
    t=t.replace("#","pilot").replace("M.A.I.","May").replace("S.T.R.E.A.M.","Stream").replace("S.T.R.E.A.M","Stream")
    if i==257:t=t.split("Profit:")[0].strip()
    if i in KEYED:
        mp=KEYED[i]
        t=re.sub(r"(?<![\w.])(["+"".join(mp)+r"])(?!\w)",lambda m: mp[m[1]],t)
        t=t.replace("pressing key your boost control","using your boost control").replace("Help key for help","Use the station's Help action").replace("press the station's Help action","use the station's Help action")
    t=t.replace("$"," credits ").replace("Brillant!","Brilliant!")
    # Keep the imported string as the cue identity, including on older caches.
    corrections={
        280:("stations data","station's data"),344:("You shields","Your shields"),
        345:("your armour don't","your armour doesn't"),637:("MK I","Mark One"),
        639:("be carful","be careful"),641:("with key the autopilot control","with the autopilot control"),
        655:("nautilusses","nautiluses"),740:("I you have","If you have"),815:("too see her","to see her"),
    }
    if i in corrections:t=t.replace(*corrections[i])
    if i==641:t=t.replace("StreamS","Streams")
    return re.sub(r"\s+"," ",t).strip()
def mood(s,i,t,contexts):
    ch,phase=contexts[0]; low=t.lower()
    v=["Close dry recording, act in fluent English to one person. Use only the spoken text, with no stage directions, music, sound effects or extra words."]
    if ch is not None:v.append(ctx[ch])
    if phase=="live radio":v.append("A live transmission during a dive. Speak like the other person is in danger or at work; do not make a speech.")
    if s==1 and i in {344,345,349}:v.append("An immediate cockpit warning; plain, clear, and urgent, not panicked.")
    elif s==1 and (t.startswith("[") or i in {637,346}):v.append("Step-by-step friendly help that the pilot can follow in the water. Read clearly and allow a brief breath between instructions.")
    elif re.search(r"\b(thank|love|sorry|promise|goodbye|sister|father|mother|please)\b",low):v.append("Listen for the personal plea or admission, and let it get quieter instead of theatrical.")
    elif re.search(r"\b(now|run|quick|attack|incoming|hurry|fire|retreat|emergency)\b",low) and (phase=="live radio" or "!" in t):v.append("Get the urgent instruction out briskly, with one clear emphasis on the action.")
    elif re.search(r"\b(blame|idiot|traitor|fail|hate|damn|lie|bastard)\b",low):v.append("A clipped challenge or a frustrated aside; keep the anger in the consonants instead of yelling.")
    elif re.search(r"\b(great|perfect|excellent|awesome|wonderful|incredible|good work)\b",low):v.append("Let genuine relief or approval through; keep it natural.")
    elif t.endswith("?"):v.append("Ask a genuine question and leave room for an answer.")
    if s==1 and i in [628,630,637,347]:v.append("Wry affection under the ship AI's deadpan timing.")
    if i==92:v.append("A short confirmation, not a victory announcement.")
    return " ".join(v)
# The female pilot speaks the same original cues through a separate voice.
for (s,i),contexts in list(ids.items()):
    if s==0:ids[14,i]=list(contexts)
out=a.content/a.voice_dir; out.mkdir(exist_ok=True)
parts=out/"parts";parts.mkdir(exist_ok=True)
tasks=[]
# Keep nonverbal sounds separate from any following dialogue. The Base
# clone reads the spelling aloud and ignores acting instructions.
REACTIONS={
    "10:647": ("Ahhhh!!!",651,28,"Adult man, rough and slightly nasal mid-low radio voice. A sudden loud raw scream of pain, breath catches and breaks into a ragged growl. One sustained open vowel, no words, no music."),
    "11:936": ("Ugh!",936,23,"Adult male medium baritone with rounded vowels. A sudden short strained grunt of frustration, low, breathy, pained and exasperated. No words."),
    "9:1030": ("Aah!!",1032,23,"Older man with a rough low male baritone. A furious loud agonized yell, raspy and powerful, one open vowel, no words."),
}
# Engine-only M.A.I. transmissions. Keep these out of the imported story table.
flight={
    9000:"Look at the hull! Get us to a station!",
    9001:"Radiation! Dive, will you?",
    9002:"We're too deep! Pull up!",
    9003:"The hold's full. Where did you intend to put the next one?",
    9010:"Tell me something. Who taught you to fish?",
    9011:"I was going to switch myself off for a while. Then I thought you might like that.",
    9012:"You still want to go home?",
    9013:"Do you suppose Jack ever goes fishing? I'd love to know what he pays himself.",
    9014:"How much do you suppose a fisherman earns back home?",
    9015:"I was just thinking. If you ever sell this ship, I go with you, don't I?",
    9020:"Next time, would you mind dropping me off at a station first?",
    9021:"Are you all right? I mean you. I know what condition the ship's in.",
    9022:"You do remember I'm in here with you?",
    9023:"And now I suppose you'll tell me you had everything under control.",
    9024:"All those ships! What on earth did you say to them?",
    9025:"Well, I hope you agreed on a price per ship.",
    9026:"You know, I really didn't think you could do that.",
    9027:"Oh, very nice! Can we go now?",
    9028:"Oh, you got it! I'd already said goodbye to it.",
    9029:"Well, that was a long way to go for supper.",
    9030:"Just how far were you going to follow that fish?",
    9031:"How much do you think we'd get for it? Be honest.",
    9032:"Let's have a look. Anything we can sell?",
    9033:"Oh, I'd have left that where it was.",
    9034:"Do me a favour. Let me do the bargaining this time.",
    9035:"They're aboard. Give them a minute, will you?",
    9036:"There. Now you can ask them what happened.",
    9037:"You got them out. I'm glad.",
    9038:"That'll do. We're clear of the radiation.",
    9039:"Better. Stay down here a while.",
    9040:"There. Hear the difference?",
    9041:"The pressure's all right again. You can breathe now.",
    9042:"Well? Aren't you going to wave?",
    9043:"I rather liked that one.",
    9044:"You were supposed to keep an eye on the fish.",
    9045:"You know what I miss about Gosu? Oh, give me a minute.",
    9046:"I've been meaning to ask you. Is fishing always this exciting?",
    9047:"I could take over for a while, if you like.",
    9048:"Do you ever wonder what they do with all those fish?",
    9049:"I could read you the job offers again. Starting with the one you should have taken.",
}
for cue in flight:ids[1,cue]=[(None,"flight")]
RETAKES={"1:639",*REACTIONS}
for (s,i),contexts in ids.items():
    if a.only_ids and i not in a.only_ids:continue
    source=flight[i] if s==1 and i in flight else st[i]
    text=speech(source,i)
    if not text:continue
    k=f"{s}:{i}"; dest=f"s{s:02d}_t{i:04d}.ogg"
    prompt="Keep the fixed reference speaker. "+mood(0 if s==14 else s,i,source,contexts)
    reaction=REACTIONS.get(k) if re.match(r"^a+r+g+h!+",text,re.I) else None
    if reaction:text=re.sub(r"^a+r+g+h!+\s*","",text,flags=re.I)
    # Length-bounded scenes keep pronunciation stable and allow resuming a bake.
    phrases=re.split(r"(?<=[.!?])\s+",text) if text else []
    chunks=[]
    for phrase in phrases:
        words=phrase.split()
        if len(words)>62:
            sub=[ " ".join(words[j:j+42]) for j in range(0,len(words),42)]
        else:sub=[phrase]
        for piece in sub:
            if chunks and len((chunks[-1]+" "+piece).split())<=48:chunks[-1]+=" "+piece
            else:chunks.append(piece)
    if reaction:chunks.insert(0,reaction[0])
    if not chunks:continue
    tasks.append(dict(key=k,path=dest,speaker=s,id=i,source_sha=hashlib.sha256(source.encode()).hexdigest(),prompt=prompt,parts=chunks,contexts=contexts,reaction=reaction))
def part_path(t,n):
    # Invalidate old spoken takes on a resumed bake.
    version="_v2" if t["key"] in RETAKES else ""
    if t["speaker"]==1:version="_"+hashlib.sha256(t["parts"][n].encode()).hexdigest()[:12]
    return parts/(t["path"].replace(".ogg",f"{version}_{n}.ogg"))
def ready(t):
    dest=out/t["path"]
    if not dest.is_file():return False
    if t["key"] not in RETAKES and t["speaker"]!=1:return True
    stamp=dest.stat().st_mtime_ns
    return all(p.is_file() and stamp>=p.stat().st_mtime_ns for p in (part_path(t,j) for j in range(len(t["parts"]))))
def write_manifest():
    found={}
    for task in tasks:
        fp=out/task["path"]
        if ready(task):
            found[task["key"]]={"file":fp.name,"sha":task["source_sha"]}
    manifest=out/"voice_manifest.json"
    temp=out/"voice_manifest.new"
    temp.write_text(json.dumps({"format":2,"profile":data["jar_sha256"],"language":"en","clips":found},separators=(",",":")),encoding="utf-8")
    temp.replace(manifest)
    return len(found)
print("CATALOG",len(tasks),sum(len(t["parts"]) for t in tasks),collections.Counter(names[t["speaker"]] for t in tasks),flush=True)
(out/"production.local.json").write_text(json.dumps(tasks,indent=2,ensure_ascii=False),encoding="utf-8")
if a.audit:raise SystemExit(0)

assert torch.cuda.is_available(),"The GPU is required for this local bake."
def load_model(path):
    return Qwen3TTSModel.from_pretrained(str(path),device_map="cuda:0",dtype=torch.bfloat16,attn_implementation="sdpa",local_files_only=True)
model=None
RATE=24000
torch.set_num_threads(3)
if not a.clone_model:
    cfg=json.loads(a.speaker_encoder.with_suffix(".json").read_text(encoding="utf-8-sig"))
    encoder=Qwen3TTSSpeakerEncoder(Qwen3TTSSpeakerEncoderConfig(**cfg["config"]))
    encoder.load_state_dict(load_file(str(a.speaker_encoder)),strict=True)
    encoder.eval()
def embed(samples):
    x=torch.from_numpy(np.asarray(samples,dtype=np.float32).reshape(-1)).unsqueeze(0)
    mel=mel_spectrogram(x,n_fft=1024,num_mels=128,sampling_rate=RATE,hop_size=256,
      win_size=1024,fmin=0,fmax=12000).transpose(1,2)
    with torch.inference_mode(): return encoder(mel)[0]
anchors=out/"anchors";anchors.mkdir(exist_ok=True)
reference_text="I'm here. Give me a second to check the readings. That's better. Now tell me what happened while I was gone."
for start in range(0,len(cast),5):
    missing=[s for s in range(start,min(start+5,len(cast))) if not (anchors/f"s{s:02d}.wav").exists()]
    if not missing:continue
    torch.manual_seed(1309+start)
    torch.cuda.manual_seed_all(1309+start)
    if model is None:model=load_model(a.model)
    waves,sr=model.generate_voice_design(text=[reference_text]*len(missing),language=["English"]*len(missing),
      instruct=[cast[s]+" Speak naturally, with one continuous identity." for s in missing],max_new_tokens=268,temperature=.63)
    assert sr==RATE
    for s,wave in zip(missing,waves,strict=True):
        assert len(wave)>RATE*2 and np.isfinite(wave).all()
        dest=anchors/f"s{s:02d}.wav"
        sf.write(dest,np.asarray(wave,dtype=np.float32)*.75,RATE)
        print("CAST_ANCHOR",s,names[s],round(len(wave)/RATE,2),flush=True)
def anchored(batch,limit,temperature):
    voices=[t["speaker"] for t,j,txt in batch]
    if a.clone_model:
        return model.generate_voice_clone(text=[txt for t,j,txt in batch],language=["English"]*len(batch),
          voice_clone_prompt=[prompts[s] for s in voices],max_new_tokens=limit,temperature=temperature,
          non_streaming_mode=True)
    texts=[model._build_assistant_text(txt) for t,j,txt in batch]
    styles=[model._build_instruct_text(t["prompt"]) for t,j,txt in batch]
    codes,_=model.model.generate(input_ids=model._tokenize_texts(texts),instruct_ids=model._tokenize_texts(styles),
      languages=["English"]*len(batch), non_streaming_mode=True,
      voice_clone_prompt={"ref_spk_embedding":[anchor_vecs[s] for s in voices],"ref_code":[None]*len(batch),
                          "x_vector_only_mode":[True]*len(batch),"icl_mode":[False]*len(batch)},
      **model._merge_generate_kwargs(max_new_tokens=limit,temperature=temperature))
    return model.model.speech_tokenizer.decode([{"audio_codes":x} for x in codes])
def write_ogg(path, samples):
    if not a.ffmpeg:
        sf.write(path,samples,RATE,format="OGG",subtype="VORBIS")
        return
    subprocess.run([a.ffmpeg,"-nostdin","-hide_banner","-loglevel","error","-y",
        "-f","f32le","-ar",str(RATE),"-ac","1","-i","pipe:0","-c:a","libvorbis",
        "-q:a","5","-f","ogg",str(path)],input=np.asarray(samples,dtype="<f4").tobytes(),
        check=True, creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
def normalize(x,sr,t,words):
    x=np.asarray(x,dtype=np.float32).reshape(-1)
    if sr!=RATE or not np.isfinite(x).all():raise ValueError("Invalid output")
    hit=np.flatnonzero(abs(x)>.0055)
    if len(hit)<sr//13:raise ValueError("Not speech")
    x=x[max(0,hit[0]-840):min(len(x),hit[-1]+1560)].copy()
    if not max(.29,words*.088)<=len(x)/sr<=max(5.,words*.71+2.7):raise ValueError(f"{len(x)/sr:.2f}s for {words} words")
    level=.091 if t["speaker"]!=1 else .088
    x*=min(.84/max(abs(x)),level/np.sqrt(np.mean(x*x)))
    n=min(220,len(x)//4)
    x[:n]*=np.linspace(0,1,n);x[-n:]*=np.linspace(1,0,n)
    return np.concatenate([np.zeros(380,np.float32),x,np.zeros(1560,np.float32)])
def combine(t):
    source=[part_path(t,k) for k in range(len(t["parts"]))]
    if not all(x.is_file() for x in source):return False
    wave=[]
    for j,f in enumerate(source):
        x,sr=sf.read(f,dtype="float32");assert sr==RATE
        if j:wave.append(np.zeros(int(.17*sr),np.float32))
        wave.append(x)
    merged=np.concatenate(wave)
    peak=float(max(abs(merged)))
    if peak>.76:merged*=.76/peak
    dest=out/t["path"]
    temp=dest.with_suffix(".tmp.ogg")
    for attempt in range(3):
        write_ogg(temp,merged)
        check,sr=sf.read(temp,dtype="float32")
        assert sr==RATE and np.isfinite(check).all() and abs(len(check)-len(merged))<=2, (sr,len(check),len(merged))
        decoded_peak=float(max(abs(check)))
        if decoded_peak<.98:break
        merged*=.82/decoded_peak
    else:raise ValueError(f"Ogg {dest.name} decoded above peak limit: {decoded_peak:.3f}")
    temp.replace(dest)
    print("READY",t["key"],len(merged)/RATE,flush=True)
    return True
def opening(t):
    return any(c in {0,1,2,3} or label=="flight guidance or setback" for c,label in t["contexts"])
todo=[]
for t in tasks:
    if ready(t) or (a.opening_only and not opening(t)):continue
    for j,text in enumerate(t["parts"]):
        if part_path(t,j).exists():continue
        if j==0 and t["reaction"]:
            if model is None:model=load_model(a.model)
            _,seed,limit,style=t["reaction"]
            torch.manual_seed(seed)
            waves,sr=model.generate_voice_design(text=text,language="English",instruct=style,
                max_new_tokens=limit,temperature=.85)
            wave=waves[0]
            if t["key"]=="9:1030":
                # Bring the short yell down into Jack's lower register.
                wave=np.interp(np.arange(0,len(wave),.79),np.arange(len(wave)),wave)
            write_ogg(part_path(t,j),normalize(wave,sr,t,1))
        elif not re.search(r"\w",text):
            write_ogg(part_path(t,j),np.zeros(int(.72*RATE),np.float32))
        else:
            todo.append((t,j,text))
    combine(t)
todo.sort(key=lambda x:(not opening(x[0]),int(len(x[2].split())//4),x[0]["speaker"],x[0]["id"],x[1]))
if todo:
    if a.clone_model:
        if model is not None:
            del model
            torch.cuda.empty_cache()
        model=load_model(a.clone_model)
        prompts=model.create_voice_clone_prompt(
          ref_audio=[str(anchors/f"s{s:02d}.wav") for s in range(len(cast))],
          ref_text=[reference_text]*len(cast), x_vector_only_mode=False)
        print("CAST_REFERENCE_PACK",len(prompts),flush=True)
    else:
        if model is None:model=load_model(a.model)
        anchor_vecs=[embed(sf.read(anchors/f"s{s:02d}.wav",dtype="float32")[0]) for s in range(len(cast))]
write_manifest()
failed=[]
def render(batch):
    if not batch:return
    t0=time.monotonic()
    torch.manual_seed(274)
    torch.cuda.manual_seed_all(274)
    max_words=max(len(x[2].split()) for x in batch)
    try:
        waves,sr=anchored(batch,min(462,max(122,int(max_words*7.7+50))),.63)
    except (RuntimeError, ValueError) as err:
        if len(batch)>1:
            torch.cuda.empty_cache()
            half=len(batch)//2
            render(batch[:half]);render(batch[half:]);return
        failed.append((batch[0][0]["key"],batch[0][1],str(err)));print("FAILED",failed[-1],flush=True);return
    for (t,j,words),wave in zip(batch,waves,strict=True):
        try:
            norm=normalize(wave,sr,t,len(words.split()))
        except ValueError as err:
            print("RETRY",t["key"],j,str(err),flush=True)
            try:
                torch.manual_seed(824)
                other,sr2=anchored([(t,j,words)],470,.53)
                norm=normalize(other[0],sr2,t,len(words.split()))
            except (RuntimeError,ValueError) as err:
                failed.append((t["key"],j,str(err)));print("FAILED",failed[-1],flush=True);continue
        write_ogg(part_path(t,j),norm)
        combine(t)
    count=write_manifest()
    print("BATCH",len(batch),"ready",count,"of",len(tasks),"seconds",round(time.monotonic()-t0,1),flush=True)
for j in range(0,len(todo),a.batch):render(todo[j:j+a.batch])
count=write_manifest()
print("COMPLETE",count,"of",len(tasks),"failed",failed,flush=True)
raise SystemExit(0 if count==len(tasks) or (a.opening_only and not failed) else 2)
