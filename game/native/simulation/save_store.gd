extends RefCounted
## Native save schema. Only data is read; no scripts/resources are instantiated
## from file paths in a save. The owner's content profile must match on load.
const Content = preload("res://native/content.gd")
const EngineLanguage = preload("res://native/presentation/engine_language.gd")
const Session = preload("res://native/simulation/session.gd")
const Mission = preload("res://native/simulation/mission.gd")
const Ship = preload("res://native/simulation/ship_stats.gd")
const ImportedArt = preload("res://native/presentation/imported_art.gd")
const MISSION_FIELDS := ["kind","sponsor","sponsor_faction","portrait","reward","deposit","destination","destination_name","difficulty","jump_limit","jumps","terminal","story","failed","completed","briefing","item_id","item_count","target_kind","total","minimum","percentage","threshold"]
const SESSION_FIELDS := ["name","credits","elapsed_ms","counters","discovered","fish_found","goods_found","station_id","recent_stations","hull","shield","armor","docked","entered_gate","last_arrival_ms","pending_cargo_payment","notices"]
var failure := ""
## Set when read() had to fall back to the previous checkpoint. The caller tells
## the player, so a silently older expedition never looks like the saved one.
var recovered := false

static func fields(object, names: Array) -> Dictionary:
	var result: Dictionary = {}
	for key in names: result[key]=object.get(key)
	return result

static func integral(value):
	if value is float: return int(value)
	if value is Array: return value.map(integral)
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value: result[key]=integral(value[key])
		return result
	return value

static func restore_fields(object, values: Dictionary, names: Array) -> void:
	for key in names:
		if values.has(key): object.set(key,integral(values[key]))

static func gear(item) -> Variant:
	return null if item==null else fields(item,["id","price","quantity","discounted"])

static func cargo(items: Array) -> Array:
	return items.map(func(item): return {"id":item.id,"owned":item.owned,"price":item.price})

static func ship_state(ship) -> Dictionary:
	return {"id":ship.id,"price":ship.price,"upgraded":ship.upgraded,"selected_weapon":ship.selected_weapon,"equipment":ship.equipment.map(gear),"cargo":cargo(ship.cargo)}

static func mission_state(mission) -> Dictionary:
	return fields(mission,MISSION_FIELDS)

static func capture(session) -> Dictionary:
	var result := fields(session,SESSION_FIELDS)
	result.face_layers=session.face_layers.duplicate()
	result.pilot_female=session.pilot_female
	# Optional: only a pilot with an imported picture has one (cw.a stores it
	# in place of the layers; here the layers stay for older readers).
	var photo=session.get("face_photo")
	if photo is String and not photo.is_empty(): result.face_photo=photo
	result.hints_said=session.hints_said.duplicate()
	result.trail=session.trail.duplicate()
	result.schema=2; result.random_engine="java-lcg"; result.jar_sha256=session.data.jar_sha256
	if session.data.has("rules_id"): result.rules_id=session.data.rules_id
	result.medals=session.medals.state(); result.pending_bounty=session.pending_bounty
	# Store the native 64-bit PRNG as decimal text, avoiding JSON number round trips.
	result.random_state=str(session.rng.state)
	result.ship=ship_state(session.ship)
	result.chapter=session.campaign.chapter; result.rebel_stations=session.campaign.rebel_stations
	result.primary=mission_state(session.campaign.primary); result.secondary=mission_state(session.campaign.secondary)
	result.active=0 if session.campaign.active==session.campaign.primary else (1 if session.campaign.active==session.campaign.secondary else -1)
	result.stations=[]
	for station in session.stations:
		if not station.generated: continue
		result.stations.append({"id":station.id,"equipment":station.equipment.map(gear),"ships":station.ships.map(ship_state),"cargo":cargo(station.cargo),"missions":station.missions.map(mission_state)})
	return result

static func load_gear(session, value):
	if value==null: return null
	var item = session.make_equipment(int(value.id))
	restore_fields(item,value,["price","quantity","discounted"])
	return item

static func load_cargo(session, values: Array) -> Array:
	var result: Array = []
	for value in values:
		var item = session.make_goods(int(value.id),int(value.owned)); item.price=int(value.price); result.append(item)
	return result

static func load_ship(session, value: Dictionary):
	var ship := Ship.new(); ship.configure(session.data.tables.ships[int(value.id)])
	restore_fields(ship,value,["price","upgraded","selected_weapon"])
	ship.equipment=value.equipment.map(func(item): return load_gear(session,item))
	ship.set_cargo(load_cargo(session,value.cargo))
	return ship

static func load_mission(value: Dictionary):
	var mission := Mission.new(); restore_fields(mission,value,MISSION_FIELDS); return mission

static func same_rules(value: Dictionary, data: Dictionary) -> bool:
	"""The save's JAR, or one that differs from it only in text. Translating a
	JAR changes its hash, and that alone must not cost the player their game."""
	if str(value.get("jar_sha256",""))==str(data.jar_sha256): return true
	var current := str(data.get("rules_id",""))
	if current.is_empty(): return false
	var saved := str(value.get("rules_id",""))
	if not saved.is_empty() and saved in [current,str(data.get("previous_rules_id","")),str(data.get("legacy_rules_id",""))]: return true
	# Saves from before rules_id existed, or whose JAR's import is still here.
	return Content.rules_of_import(str(value.get("jar_sha256","")),str(data.get("cache_directory","")))==current

func restore(data: Dictionary, value: Dictionary):
	if int(value.get("schema",0)) not in [1,2] or not same_rules(value,data):
		failure=tr("This save needs a matching DEEP content profile."); return null
	if not validate(value,data): failure=tr("The native save is incomplete or invalid."); return null
	var session := Session.new(); session.new_game(data,str(value.name),0)
	restore_fields(session,value,SESSION_FIELDS)
	# Optional, as saves from before it existed have none: those start the
	# trail where the expedition stands.
	session.trail=integral(value.trail) if value.has("trail") else [session.station_id]
	if value.has("face_layers"): session.face_layers=face_order(integral(value.face_layers),data)
	if value.has("face_photo"): session.face_photo=str(value.face_photo)
	session.pilot_female=value.get("pilot_female",face_is_female(session.face_layers,data))
	# Saves from the engine's own generator carry a state this one cannot
	# continue; their value seeds the game's generator instead.
	if value.get("schema",1)==1 or value.get("random_engine","")!="java-lcg":session.rng.seed_from(str(value.random_state).to_int())
	else:session.rng.state=str(value.random_state).to_int()
	session.ship=load_ship(session,value.ship)
	if value.has("medals"): session.medals.restore(value.medals)
	session.pending_bounty=int(value.get("pending_bounty",0))
	session.campaign.chapter=int(value.chapter); session.campaign.rebel_stations=value.rebel_stations
	session.campaign.primary=load_mission(value.primary); session.campaign.secondary=load_mission(value.secondary)
	session.campaign.mark_story()
	session.campaign.active=Mission.new() if int(value.active)<0 else (session.campaign.primary if int(value.active)==0 else session.campaign.secondary)
	for saved in value.stations:
		var station: Dictionary = session.stations[int(saved.id)]
		station.generated=true; station.equipment=saved.equipment.map(func(item): return load_gear(session,item))
		station.cargo=load_cargo(session,saved.cargo); station.ships=saved.ships.map(func(item): return load_ship(session,item))
		station.missions=saved.missions.map(load_mission)
	if value.has("hints_said"):
		session.hints_said=value.hints_said.duplicate()
	elif session.elapsed_ms>20000:
		# Saves made before hint history existed have already spent long enough
		# underway to know the basic dock and gate lessons. Do not restart those
		# two tutorials after an engine update.
		session.hints_said.dock=true
		if session.campaign.chapter>2:session.hints_said.gate=true
	return session

static func face_order(layers: Array, data: Dictionary) -> Array:
	"""Earlier versions of this remake kept every face as backdrop, chin, suit:
	the order the original draws a woman in (ab.a), which put a man's suit
	over his chin. The original never puts a man's chin second, so a face with
	one there and a suit third is turned back to the man's order."""
	var table: Array=data.get("constants",{}).get("ab",{}).get("a:[[[B",[])
	if layers.size()!=6 or table.size()<3 or table[1].size()<3 or table[2].size()<2: return layers
	var whole:=func(values: Array) -> Array: return values.map(func(id): return int(id))
	var chins: Array=whole.call(table[2][0]+table[2][1])
	var suits: Array=whole.call(table[1][0]+table[1][1]+table[1][2])
	if int(layers[1]) in chins and int(layers[2]) in suits: return [layers[0],layers[2],layers[1]]+layers.slice(3)
	return layers

static func face_is_female(layers: Array, data: Dictionary) -> bool:
	var texture_layers: Array=data.get("constants",{}).get("ab",{}).get("a:[[[B",[])
	if layers.size()!=6 or texture_layers.size()<5: return false
	if texture_layers[2].size()<3 or texture_layers[3].size()<3 or texture_layers[4].size()<3: return false
	# Legacy saves stored portrait textures, not the selected gender.
	var whole:=func(values: Array) -> Array: return values.map(func(id): return int(id))
	return int(layers[1]) in whole.call(texture_layers[2][2]) and int(layers[3]) in whole.call(texture_layers[3][2]) and int(layers[4]) in whole.call(texture_layers[4][2])

func validate(value: Dictionary, data: Dictionary) -> bool:
	if value.has("pilot_female") and value.pilot_female is not bool: return false
	if value.has("trail"):
		if value.trail is not Array or value.trail.size()>6:return false
		for id in value.trail:
			if (id is not int and id is not float) or int(id)!=id or id<0 or id>=data.tables.stations.size():return false
	if value.has("hints_said"):
		if value.hints_said is not Dictionary or value.hints_said.size()>256:return false
		for key in value.hints_said:
			if key is not String or key.length()>64 or value.hints_said[key] is not bool:return false
	if value.has("face_layers"):
		if value.face_layers is not Array or value.face_layers.size()!=6: return false
		for layer in value.face_layers:
			if (layer is not int and layer is not float) or int(layer)!=layer or layer< -1 or layer>94: return false
	if value.has("face_photo") and (value.face_photo is not String or ImportedArt.photo_image(value.face_photo)==null): return false
	if value.has("medals"):
		if value.medals is not Dictionary: return false
		for key in ["levels","pending"]:
			if not value.medals.has(key) or value.medals[key] is not Array or value.medals[key].size()!=24: return false
			for id in value.medals[key].size():
				var tier=value.medals[key][id]
				if tier is not float and tier is not int: return false
				if int(tier)!=tier or tier<0 or tier>data.constants.f["a:[[I"][id].size(): return false
		for key in ["kills","catches","pirates","weapon_count","maximum_credits","minimum_credits"]:
			if not value.medals.has(key) or (value.medals[key] is not float and value.medals[key] is not int): return false
			if int(value.medals[key])!=value.medals[key] or value.medals[key]<0: return false
	if value.has("pending_bounty") and (value.pending_bounty is not int and value.pending_bounty is not float or int(value.pending_bounty)!=value.pending_bounty or value.pending_bounty<0): return false
	for key in SESSION_FIELDS+["random_state","ship","chapter","rebel_stations","primary","secondary","active","stations"]:
		if not value.has(key): return false
	if int(value.station_id)<0 or int(value.station_id)>=data.tables.stations.size(): return false
	if value.discovered.size()!=200 or value.rebel_stations.size()!=200: return false
	if int(value.chapter)<1 or int(value.chapter)>data.campaign.size(): return false
	if value.stations is not Array or value.stations.size()>3: return false
	var ships: Array = [value.ship]
	var cargo_rows: Array = []
	var equipment: Array = []
	for station in value.stations:
		if station is not Dictionary or not station.has_all(["id","equipment","cargo","ships","missions"]): return false
		if int(station.id)<0 or int(station.id)>=200: return false
		ships.append_array(station.ships); cargo_rows.append_array(station.cargo); equipment.append_array(station.equipment)
	for ship in ships:
		if ship is not Dictionary or not ship.has_all(["id","price","equipment","cargo"]): return false
		if int(ship.id)<0 or int(ship.id)>=data.tables.ships.size(): return false
		if ship.equipment.size()!=int(data.tables.ships[int(ship.id)][4]): return false
		equipment.append_array(ship.equipment); cargo_rows.append_array(ship.cargo)
	for item in equipment:
		if item==null: continue
		if item is not Dictionary or not item.has_all(["id","price","quantity","discounted"]): return false
		if int(item.id)<0 or int(item.id)>=data.tables.equipment.size(): return false
	for item in cargo_rows:
		if item is not Dictionary or not item.has_all(["id","price","owned"]): return false
		if int(item.id)<0 or int(item.id)>=data.tables.goods.size() or int(item.owned)<0: return false
	return true

func write(path: String, session) -> bool:
	failure=""
	if session.demo_mode:
		failure=tr("Demo sessions are not saved.");return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null: failure=tr("Could not write the save file."); return false
	file.store_string(JSON.stringify(capture(session))); file.flush(); file.close()
	if FileAccess.file_exists(path):
		var backup_error := DirAccess.copy_absolute(path,path+".bak")
		if backup_error!=OK: failure=tr("Could not preserve the previous checkpoint."); return false
	var error := DirAccess.rename_absolute(path+".tmp",path)
	if error!=OK: failure=tr("Could not finish saving."); return false
	return true

static func quiet_parse(text: String):
	"""A damaged save is reported through failure text, not pushed to the log:
	the player needs the message, and a recovery from the backup is not an error."""
	var reader := JSON.new()
	return reader.data if reader.parse(text)==OK else null
func read_one(path: String, data: Dictionary):
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null: failure=tr("No native save was found."); return null
	var value = quiet_parse(file.get_as_text())
	if value is not Dictionary: failure=tr("The save file could not be read."); return null
	return restore(data,value)

func read(path: String, data: Dictionary):
	"""write() keeps the previous checkpoint beside the save. A truncated write,
	a full disk or a copied-in file leaves that backup as the only way back, so
	an unreadable save falls through to it instead of ending the expedition."""
	failure=""
	recovered=false
	var session = read_one(path,data)
	if session!=null: return session
	var backup := path+".bak"
	if not FileAccess.file_exists(backup): return null
	var primary_failure := failure
	failure=""
	session = read_one(backup,data)
	if session==null:
		# Report the real save's problem; the backup is an unusable second copy.
		failure=primary_failure
		return null
	recovered=true
	failure=""
	return session

## The phone game keeps three saves and an autosave. The autosave is the
## station checkpoint written on every dock; the three are the player's own.
const AUTOSAVE_PATH := "user://native/campaign.json"
const SLOT_PATHS := ["user://native/slot-1.json","user://native/slot-2.json","user://native/slot-3.json"]

static func slot_title(index: int) -> String:
	return EngineLanguage.translate("Autosave") if index>=SLOT_PATHS.size() else EngineLanguage.translate("Slot %d")%(index+1)

static func slot_path(index: int) -> String:
	return AUTOSAVE_PATH if index>=SLOT_PATHS.size() else SLOT_PATHS[index]

static func summary(path: String,data: Dictionary) -> Dictionary:
	"""What a save is, without restoring it: the diver, the chapter, the
	station and the time underway. Empty when there is nothing readable."""
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	var value=quiet_parse(file.get_as_text())
	if value is not Dictionary or not value.has_all(["name","chapter","station_id","elapsed_ms"]):return {}
	var stations: Array=data.get("tables",{}).get("stations",[])
	var station: int=int(value.station_id)
	return {"name":str(value.name),"chapter":int(value.chapter),"elapsed_ms":int(value.elapsed_ms),"credits":int(value.get("credits",0)),
		"station":str(stations[station][0]) if station>=0 and station<stations.size() else "",
		"modified":FileAccess.get_modified_time(path)}

static func describe(entry: Dictionary) -> String:
	if entry.is_empty():return "- %s -"%EngineLanguage.translate("Blank").to_upper()
	var minutes: int=int(entry.elapsed_ms)/60000
	return EngineLanguage.translate("%s · Chapter %d · %s · %d h %02d min")%[entry.name,entry.chapter,entry.station,minutes/60,minutes%60]
