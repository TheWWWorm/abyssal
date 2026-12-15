extends AudioStreamPlayer
## Bundled English character dialogue, with an optional native local override.
## Playback still requires importing a compatible DEEP edition.
const BUS := "Abyssal Dialogue"
const INDEX_LIMIT := 262144
const CLIP_LIMIT := 3145728
var directory := ""
var clips: Dictionary = {}
var source_strings: Array = []
var original_hashes: Dictionary = {}
var pending: Array[String] = []
var allowed := true
var pilot_female := false
var verified_layout := false
var mai_speaking := false

func _ready() -> void:
	var index := AudioServer.get_bus_index(BUS)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, BUS)
		AudioServer.set_bus_send(index, &"Master")
	bus=BUS
	finished.connect(play_next)
	set_level(.93, true)


static func dialogue_layout(data: Dictionary) -> String:
	# Language text, platform-specific geometry, and radio timer durations aren't cue identities.
	# Require the complete ordered (speaker, string ID) story and procedural mapping instead.
	if data.get("importer")!="native-6" or data.get("constants") is not Dictionary \
			or data.get("campaign") is not Array or data.get("timelines") is not Dictionary:
		return ""
	var bo = data.constants.get("bo",{})
	var e = data.constants.get("e",{})
	if bo is not Dictionary or e is not Dictionary:return ""
	var chapters := {}
	for key in ["a:[[S","b:[[S"]:
		if bo.get(key) is not Array or bo[key].size()!=data.campaign.size():return ""
		chapters[key]=bo[key]
	var live := {}
	for chapter in data.timelines:
		if data.timelines[chapter] is not Array:return ""
		var cues := []
		for row in data.timelines[chapter]:
			if row is not Dictionary or not row.has_all(["speaker","text_id"]):return ""
			cues.append([int(row.speaker),int(row.text_id)])
		live[chapter]=cues
	var procedural := {}
	for key in ["k:[S","l:[S","m:[S","n:[S","o:[S"]:
		if e.get(key) is not Array:return ""
		procedural[key]=e[key]
	return JSON.stringify({"schema":1,"story":chapters,"radio":live,"procedural":procedural},"",true).sha256_text()

func configure(root: String, profile: String, data: Dictionary, shared_dir: String="") -> void:
	clear_line()
	clips={}
	source_strings=[]
	original_hashes={}
	directory=""
	verified_layout=false
	if root.is_empty() or profile.length()!=64:
		return
	var strings = data.get("strings",[])
	if strings is not Array:return
	var layout := dialogue_layout(data)
	var candidates: Array = []
	if not OS.has_feature("web"):
		candidates=[[root.path_join("voices-en-v2"),2],[root.path_join("voices-en"),1]]
		if shared_dir.is_empty() and not OS.has_feature("editor"):
			shared_dir=OS.get_executable_path().get_base_dir().path_join("voices-en-v2")
		if not shared_dir.is_empty():candidates.append([shared_dir,2])
	candidates.append(["res://private_voice",2])
	for choice in candidates:
		var candidate: String = choice[0]
		var f := FileAccess.open(candidate.path_join("voice_manifest.json"), FileAccess.READ)
		if f == null or f.get_length() > INDEX_LIMIT:continue
		var index = JSON.parse_string(f.get_as_text())
		if index is not Dictionary or index.get("format") != choice[1] or index.get("language") != "en" or index.get("clips") is not Dictionary or index.clips.size()>1500:
			continue
		var layout_matches: bool=choice[1]==2 and not layout.is_empty() and index.get("layout")==layout
		if index.get("profile")!=profile and not layout_matches:continue
		directory=candidate
		source_strings=strings
		original_hashes=data.get("voice_original_hashes",{})
		clips=index.clips
		verified_layout=layout_matches
		return


func set_level(gain: float, audio: bool) -> void:
	allowed=audio and is_finite(gain) and gain > 0.
	if not allowed: clear_line()
	var index := AudioServer.get_bus_index(BUS)
	if index < 0: return
	AudioServer.set_bus_mute(index,not allowed)
	AudioServer.set_bus_volume_db(index,linear_to_db(clampf(gain,.0001,1.)) if allowed else 0.)

func clip_path(ref: Variant) -> String:
	if directory.is_empty() or ref is not Array or ref.size()!=2 or ref[0] is not int or ref[1] is not int:
		return ""
	var voice: int=ref[0]
	var id: int=ref[1]
	# Engine commentary has no corresponding string in the imported game.
	if voice==1 and (id in range(9000,9004) or id in range(9010,9016) or id in range(9020,9050)):
		var file: String="s01_t%04d.ogg"%id
		var row=clips.get("1:%d"%id)
		if directory!="res://private_voice" and row is Dictionary and row.get("file")==file:
			var local:=directory.path_join(file)
			if FileAccess.file_exists(local):return local
		# Older local dialogue packs predate these recordings.
		var bundled:="res://private_voice/"+file+".bin"
		return bundled if FileAccess.file_exists(bundled) else ""
	if voice<0 or voice>14 or id<=0 or id>=source_strings.size():
		return ""
	var record = clips.get("%d:%d"%[voice,id])
	var basename := "s%02d_t%04d.ogg"%[voice,id]
	if record is not Dictionary or record.get("file")!=basename or str(source_strings[id]).strip_edges().is_empty():
		return ""
	if not verified_layout and record.get("sha")!=str(source_strings[id]).sha256_text() and record.get("sha")!=original_hashes.get(id,""):return ""
	var path := directory.path_join(basename+".bin" if directory=="res://private_voice" else basename)
	return path if FileAccess.file_exists(path) else ""

func line_paths(refs: Array) -> Array[String]:
	var result: Array[String]=[]
	if not allowed or refs.is_empty() or refs.size()>8: return result
	for ref in refs:
		var resolved = ref
		if pilot_female and ref is Array and ref.size()==2 and ref[0] is int and ref[0]==0:
			resolved=[14,ref[1]]
		var path := clip_path(resolved)
		# Don't speak only half a contract if a private pack is incomplete.
		if path.is_empty(): return []
		result.append(path)
	return result

func play_line(refs: Array) -> bool:
	clear_line()
	pending=line_paths(refs)
	if pending.is_empty():return false
	mai_speaking=refs[0][0]==1
	play_next()
	return playing

func play_next() -> void:
	stream=null
	while allowed and not pending.is_empty():
		var f := FileAccess.open(pending.pop_front(),FileAccess.READ)
		if f==null or f.get_length()<=0 or f.get_length()>CLIP_LIMIT:continue
		var loaded := AudioStreamOggVorbis.load_from_buffer(f.get_buffer(f.get_length()))
		if loaded==null:continue
		stream=loaded
		play()
		return

func clear_line() -> void:
	mai_speaking=false
	stop()
	stream=null
	pending.clear()
