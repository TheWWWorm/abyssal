extends SceneTree
const Voice=preload("res://native/presentation/radio_voice.gd")
func _initialize():
 var args:=OS.get_cmdline_user_args()
 var data=JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("native-data.json")))
 var path:=args[1].path_join("voice_manifest.json")
 var pack=JSON.parse_string(FileAccess.get_file_as_string(path))
 if not data is Dictionary or not pack is Dictionary or pack.get("profile")!=data.get("jar_sha256") or pack.get("format")!=2 or pack.get("clips",{}).is_empty():
  push_error("Only the verified original English voice pack can be enrolled");quit(2);return
 var layout:=Voice.dialogue_layout(data)
 if layout.length()!=64:
  push_error("Missing or incomplete source cue structure");quit(2);return
 pack.layout=layout
 var f:=FileAccess.open(path,FileAccess.WRITE)
 f.store_string(JSON.stringify(pack))
 f.close()
 print("VOICE_LAYOUT ",layout," ",pack.clips.size())
 quit()
