extends RefCounted
## File-only runtime boundary. Content is prepared offline from the owner's JAR.
var root := ""
var data: Dictionary = {}
var registry: Array = []
var failure := ""
## SHA-256 of the JAR this cache was converted from. The engine is developed against
## the Sony Ericsson release of DEEP 1.0.8; any DEEP build that converts is playable.
var profile := ""
## The game data a save depends on. Text (strings, language, name pools and
## station names) is left out, so a translated or reworded JAR keeps its saves.
## So are optional presentation keys (music, water_palette) that later
## importers add under the same importer version: an older import of the same
## JAR must still match a current one.
const RULE_KEYS := ["constants","tables","campaign","timelines","habitats","station_geometry"]
## 1.16.1 to 1.17.0 fingerprinted every key except these. Saves from those
## versions carry that value and are still matched against it.
const LEGACY_TEXT_KEYS := ["jar_sha256","jar_version","language","strings","name_pools","rules_id","legacy_rules_id","previous_rules_id","cache_directory","weapon_geometry","voice_original_hashes"]
static var imported_rules := {}

static func without_station_names(rules: Dictionary) -> Dictionary:
	if rules.get("tables") is Dictionary and rules.tables.get("stations") is Array:
		rules.tables=rules.tables.duplicate()
		rules.tables.stations=rules.tables.stations.map(func(row): return row.slice(1) if row is Array else row)
	return rules

static func without_text_constants(rules: Dictionary) -> Dictionary:
	"""Drops the String fields of the class constants: resource folders, speaker
	names and the slots the original fills from its .lang files while running.
	Sony Ericsson 1.0.2 has one such slot fewer than 1.0.3 and 1.0.8 and the
	same game data otherwise."""
	if rules.get("constants") is Dictionary:
		var constants := {}
		for owner in rules.constants:
			var fields: Variant = rules.constants[owner]
			if fields is Dictionary:
				var kept := {}
				for field in fields:
					if not str(field).contains("java.lang.String"): kept[field]=fields[field]
				fields=kept
			constants[owner]=fields
		rules.constants=constants
	return rules

static func rule_data(parsed: Dictionary) -> Dictionary:
	var rules := {}
	for key in RULE_KEYS:
		if parsed.has(key): rules[key]=parsed[key]
	return without_station_names(rules)

static func rules_id(parsed: Dictionary) -> String:
	"""Fingerprint of a cache's game data: two JARs that differ only in wording
	share it, whichever importer version converted them."""
	return JSON.stringify(without_text_constants(rule_data(parsed)),"",true).sha256_text()

## 1.17.1 to 1.21.13 kept the String constants in the fingerprint. Saves from
## those versions carry that value and are still matched against it.
static func previous_rules_id(parsed: Dictionary) -> String:
	return JSON.stringify(rule_data(parsed),"",true).sha256_text()

static func legacy_rules_id(parsed: Dictionary) -> String:
	var rules := {}
	for key in parsed:
		if key not in LEGACY_TEXT_KEYS: rules[key]=parsed[key]
	return JSON.stringify(without_station_names(rules),"",true).sha256_text()

static func rules_of_import(jar_sha256: String, cache_directory: String) -> String:
	"""Rules of an earlier import of the given JAR, found beside the open cache.
	Saves from before rules_id existed name only their JAR; this lets them load
	once that JAR is replaced by a reworded copy. Empty when it is not on disk."""
	if not is_digest(jar_sha256) or cache_directory.is_empty(): return ""
	if imported_rules.has(jar_sha256): return imported_rules[jar_sha256]
	var parent := cache_directory.get_base_dir()
	for name in DirAccess.get_directories_at(parent):
		var path := parent.path_join(name).path_join("native-data.json")
		if not FileAccess.file_exists(path): continue
		var parsed=JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is not Dictionary or parsed.get("importer","")!="native-6" or not is_digest(parsed.get("jar_sha256","")): continue
		imported_rules[parsed.jar_sha256]=rules_id(parsed)
		if parsed.jar_sha256==jar_sha256: return imported_rules[jar_sha256]
	return ""

static func is_digest(value) -> bool:
	if value is not String or value.length()!=64: return false
	for character in value:
		if not "0123456789abcdef".contains(character): return false
	return true

const COPYEDIT_ENGLISH_PROFILE := "a247f8a872dda268ed8138086bd0de6d038d7faf7ef31469b0efe3eb54209d26"
const COPYEDITS := {
	217: [["ship 's","ship's"]],
	280: [["stations data","station's data"]],
	286: [["Brillant!","Brilliant!"]],
	344: [["You shields","Your shields"]],
	345: [["your armour don't","your armour doesn't"]],
	639: [["be carful","be careful"]],
	650: [["nautilusses","nautiluses"]],
	651: [["stations surface","station's surface"]],
	652: [["didn't'","didn't"],["nautilusses","nautiluses"]],
	655: [["nautilusses","nautiluses"]],
	669: [["this Aquarians","these Aquarians"]],
	696: [["you are form a resistance force","you are forming a resistance force"]],
	815: [["too see her","to see her"]],
	901: [["peace of cake","piece of cake"]],
	912: [["Doesn't is consume","Doesn't it consume"]],
	988: [["imporance","importance"]],
	998: [["on route already","en route already"]],
	1000: [["leave know","leave now"]],
}

static func copyedit_english(parsed: Dictionary) -> void:
	# Leave the archive and all other language editions untouched.
	if parsed.get("jar_sha256")!=COPYEDIT_ENGLISH_PROFILE or parsed.get("language")!="en":return
	if parsed.get("strings") is not Array:return
	var hashes := {}
	for id in COPYEDITS:
		if id>=parsed.strings.size() or parsed.strings[id] is not String:continue
		var text: String=parsed.strings[id]
		var before := text
		for pair in COPYEDITS[id]:
			if text.count(pair[0])==1:text=text.replace(pair[0],pair[1])
		if text!=before:
			hashes[id]=before.sha256_text()
			parsed.strings[id]=text
	parsed.voice_original_hashes=hashes


func load_cache(directory: String) -> bool:
	failure=""
	var path := directory.path_join("native-data.json")
	if not FileAccess.file_exists(path):
		failure=tr("Import your DEEP JAR to prepare the native content.")
		return false
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary or not is_digest(parsed.get("jar_sha256","")) or parsed.get("schema",0)!=1:
		failure=tr("The content profile is unsupported. Reimport your JAR.")
		return false
	if parsed.get("importer","")!="native-6":
		failure=tr("This native content cache needs an update. Reimport your JAR.")
		return false
	var registry_path := directory.path_join("resource_registry.json")
	if not FileAccess.file_exists(registry_path):
		failure=tr("The resource index is missing. Reimport your JAR.");return false
	var entries=JSON.parse_string(FileAccess.get_file_as_string(registry_path))
	if entries is not Array or entries.is_empty() or not parsed.has_all(["tables","constants","strings","campaign","habitats","timelines"]):
		failure=tr("The content cache is incomplete. Reimport your JAR.");return false
	for entry in entries:
		if entry is not Dictionary or not entry.has_all(["id","model","textures"]) or entry.textures is not Array:
			failure=tr("The resource index is invalid. Reimport your JAR.");return false
		for resource in [entry.model]+entry.textures:
			if resource is not String or not resource.begins_with("data/") or resource.contains("..") or resource.contains("\\"):
				failure=tr("The resource index contains an unsafe path.");return false
	parsed.rules_id=rules_id(parsed); parsed.previous_rules_id=previous_rules_id(parsed); parsed.legacy_rules_id=legacy_rules_id(parsed); parsed.cache_directory=directory
	copyedit_english(parsed)
	root=directory;data=parsed;registry=entries;profile=str(parsed.jar_sha256)
	# Derived geometry is not part of the imported rules/save fingerprint.
	data.weapon_geometry=preload("res://native/simulation/weapon_mounts.gd").read(root,registry)
	return true

func jar_edition(hash_fallback: bool=true) -> String:
	"""Which DEEP build the cache came from, e.g. "DEEP 1.0.8 EN": the JAR
	manifest's MIDlet-Version and the language. An import from before the
	version was recorded names the start of the JAR's hash instead."""
	var version := str(data.get("jar_version",""))
	var parts: Array[String]=["DEEP" if version.is_empty() else "DEEP "+version]
	# Fan translations often replace another folder's text, so the text decides.
	var folder := str(data.get("language",""))
	var language := preload("res://native/presentation/engine_language.gd").content_language(folder,data.get("strings",[]))
	language=(folder if language.is_empty() else language).to_upper()
	if not language.is_empty(): parts.append(language)
	if hash_fallback and version.is_empty() and profile.length()>=8: parts.append(profile.left(8))
	return " ".join(parts)

func text(id: int) -> String:
	return str(data.strings[id]) if id>=0 and id<data.strings.size() else ""

func ship_name(id: int) -> String:
	var ids: Array = data.constants.e["d:[[S"]
	return text(int(ids[id][0]))

func record_name(record: Dictionary) -> String:
	var id := int(record.id)
	if id>=0 and id<data.tables.ships.size(): return ship_name(id)
	return str(record.model).get_file().get_basename().replace("_"," ").capitalize()
