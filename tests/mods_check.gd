extends SceneTree
## Player-supplied art: an atlas of any size stands in for an imported one and
## is still addressed in the original's texels; a glTF stands in for a model,
## fitted onto the imported model's own extent; without a mods folder nothing
## changes. Runs headless: nothing here needs a frame drawn.
var failures := 0
func expect(ok: bool, why: String) -> void:
	if not ok: failures+=1; push_error(why)
func _initialize(): call_deferred("run")
func run():
	var args := OS.get_cmdline_user_args()
	var content=load("res://native/content.gd").new()
	if not content.load_cache(args[0]): quit(1); return
	var Mods=load("res://native/presentation/mods.gd")
	var folder := "user://mods-check"
	Mods.only_root=folder;Mods.templates.clear();Mods.missing.clear()
	for sub in ["textures","models"]: DirAccess.make_dir_recursive_absolute(folder.path_join(sub))
	var Library=load("res://scripts/model_library.gd")
	var plain=Library.new();plain.root=content.root
	var atlas: Texture2D=plain.texture("data/textures/deep.bmp")
	var original: Vector2=Vector2(atlas.get_width(),atlas.get_height())
	expect(not Mods.has_model("data/v3d/u0.mbac") and Mods.texture_path("data/textures/deep.bmp").is_empty(),"No mods folder content means no replacements")
	expect(plain.texture_size("data/textures/deep.bmp")==original,"Without a replacement the atlas is drawn at its own size")
	# A doubled atlas.
	var doubled := Image.create(int(original.x)*2,int(original.y)*2,false,Image.FORMAT_RGBA8);doubled.fill(Color(1,0,1,1))
	expect(doubled.save_png(ProjectSettings.globalize_path(folder.path_join("textures/deep.png")))==OK,"Test atlas written")
	var modded=Library.new();modded.root=content.root
	var drawn: Texture2D=modded.texture("data/textures/deep.bmp")
	expect(drawn.get_width()==int(original.x)*2 and drawn.get_height()==int(original.y)*2,"A replacement atlas is drawn at its own, larger size")
	expect(modded.texture_size("data/textures/deep.bmp")==original,"Geometry keeps addressing the replacement atlas in the original's texels")
	var material: ShaderMaterial=modded.affine_material("data/textures/deep.bmp",0,false,true,false)
	expect(material.get_shader_parameter("texture_size")==original,"Materials receive the original texel count, not the replacement's pixel count")
	check_normal_texture(Mods,modded,material,folder,original)
	var cut: Texture2D=modded.texture("data/textures/deep.bmp",true)
	expect(cut.get_size()==drawn.get_size() and cut.get_image().get_pixel(0,0)==Color(1,0,1,1),"The cut-out polygons draw from the same one replacement")
	var key_test := Image.create(8,8,false,Image.FORMAT_RGBA8);key_test.fill(Color(1,0,0,1));key_test.fill_rect(Rect2i(0,0,4,8),Color.WHITE)
	var keyed_atlas: Image=Library.keyed_image(key_test)
	expect(keyed_atlas.get_pixel(3,4).a==0.0 and keyed_atlas.get_pixel(3,4).r>0.9 and keyed_atlas.get_pixel(3,4).g<0.1,"The key turns transparent and takes the neighbouring art's colour, so filtering cannot bleed white")
	var keyed: ShaderMaterial=modded.affine_material("data/textures/deep.bmp",0,false,true,true)
	expect(keyed.shader.code.contains("greaterThanEqual(color.rgb,vec3(0.97))") and not material.shader.code.contains("greaterThanEqual"),"Cut-out materials key out pure white, the phone's palette index 0; opaque ones do not")
	var seen: Image=Mods.cut_out(Image.load_from_file(content.root.path_join("data/textures/deep.bmp.png")),256)
	var clear := 0
	for y in seen.get_height():
		for x in seen.get_width():
			if seen.get_pixel(x,y).a==0: clear+=1
	expect(clear>100 and clear<seen.get_width()*seen.get_height()/4,"The cut-out preview clears the white and nothing else")
	# The Mods page: a library already drawing takes a replacement up on
	# reload, reports it, and gives the original back when it is removed.
	plain.reload_textures()
	expect(atlas.get_width()==int(original.x)*2,"Reloading textures swaps the replacement into the texture the materials hold")
	var status: Dictionary=Mods.texture_status(content.root,Mods.ATLASES[0])
	expect(status.replaced and status.size==Vector2i(int(original.x)*2,int(original.y)*2) and status.image!=null,"The atlas status reports the replacement and its size")
	expect(Mods.remove_texture("deep") and Mods.texture_path("data/textures/deep.bmp").is_empty(),"Restoring the original removes the replacement file")
	plain.reload_textures()
	expect(atlas.get_width()==int(original.x),"After the restore the texture is the original again")
	expect(not Mods.texture_status(content.root,Mods.ATLASES[0]).replaced,"The status reports the original")
	expect(Mods.install_texture("skybox",ProjectSettings.globalize_path(folder.path_join("nothing.png")))!="","Installing what is not an image is refused")
	var sample := Image.create(16,16,false,Image.FORMAT_RGBA8);sample.fill(Color(0,1,0,1))
	expect(sample.save_png(ProjectSettings.globalize_path(folder.path_join("sample.png")))==OK,"Sample written")
	expect(Mods.install_texture("skybox",ProjectSettings.globalize_path(folder.path_join("sample.png")))=="" and FileAccess.file_exists(Mods.user_texture_path("skybox")),"Installing a PNG places it in the user mods folder")
	DirAccess.remove_absolute(Mods.user_texture_path("skybox"))
	# A glTF hull: a box, off-centre and twice too long, with a looping animation.
	var scene := Node3D.new();scene.name="Hull"
	var body := MeshInstance3D.new();var box := BoxMesh.new();box.size=Vector3(2,1,8);body.mesh=box;body.position=Vector3(5,0,0);body.name="Body";scene.add_child(body)
	var player := AnimationPlayer.new();scene.add_child(player)
	var animation := Animation.new();animation.length=1.0;var track := animation.add_track(Animation.TYPE_VALUE);animation.track_set_path(track,"Body:position");animation.track_insert_key(track,0.0,Vector3(5,0,0));animation.track_insert_key(track,1.0,Vector3(5,1,0))
	var clips := AnimationLibrary.new();clips.add_animation("bob",animation);player.add_animation_library("",clips)
	root.add_child(scene)
	var document := GLTFDocument.new();var state := GLTFState.new()
	expect(document.append_from_scene(scene,state)==OK and document.write_to_filesystem(state,ProjectSettings.globalize_path(folder.path_join("models/u0.glb")))==OK,"Test glTF written")
	scene.queue_free()
	# A dive starts by forgetting what it did not find (gameplay._ready).
	expect(not Mods.has_model("data/v3d/u0.mbac"),"A missing model is not looked for again within a dive")
	Mods.absent.clear()
	expect(Mods.has_model("data/v3d/u0.mbac") and not Mods.has_model("data/v3d/u1.mbac"),"A replacement is found by the imported model's file name")
	var bounds := AABB(Vector3(-1,-0.5,-3),Vector3(2,1,6))
	var fitted: Node3D=Mods.instance_model("data/v3d/u0.mbac",bounds)
	expect(fitted!=null,"A replacement model instances")
	if fitted!=null:
		root.add_child(fitted)
		var extent: AABB=Mods.mesh_bounds(fitted)
		var placed := AABB(fitted.transform*extent.position,extent.size*fitted.scale)
		expect(absf(placed.get_longest_axis_size()-bounds.get_longest_axis_size())<0.01,"The replacement is scaled to the imported model's longest extent")
		expect(placed.get_center().distance_to(bounds.get_center())<0.01,"The replacement is centred on the imported model")
		var players: Array=fitted.find_children("*","AnimationPlayer",true,false)
		expect(players.size()==1 and players[0].is_playing() and players[0].get_animation(players[0].current_animation).loop_mode==Animation.LOOP_LINEAR,"A replacement's first animation loops")
		fitted.queue_free()
	# Through a Model: the imported figure yields to the replacement.
	var record: Dictionary={}
	for entry in content.registry:
		if int(entry.id)==0: record=entry
	var model=load("res://native/presentation/model.gd").new();model.use_replacement_geometry=true;root.add_child(model)
	model.configure(content.root,record)
	expect(model.replacement!=null and (model.figure==null or not model.figure.visible),"A modded hull replaces the imported figure")
	expect(model.solid_bounds().size.length()>1,"Collision, aim and camera keep the imported extent")
	var compact=load("res://native/presentation/model.gd").new();compact.use_replacement_geometry=false;root.add_child(compact)
	compact.configure(content.root,record)
	expect(compact.replacement==null and compact.figure!=null,"Compact distant models keep the imported figure")
	for node in [model,compact]: node.release_mesh();node.queue_free()
	await process_frame;await process_frame
	check_music(Mods,content,folder)
	for name in ["textures/deep.png","models/u0.glb"]: DirAccess.remove_absolute(folder.path_join(name))
	for sub in ["textures","models",""]: DirAccess.remove_absolute(folder.path_join(sub))
	for template in Mods.templates.values(): template.free()
	Mods.only_root="";Mods.templates.clear();Mods.missing.clear()
	await process_frame
	print("MODS %d failures"%failures)
	quit(1 if failures>0 else 0)

func check_normal_texture(Mods, library, material: ShaderMaterial, folder: String, original: Vector2) -> void:
	var resource := "data/textures/deep.bmp"
	var companion := folder.path_join("textures/deep.normal.png")
	var albedo := folder.path_join("textures/deep.png")
	var normal: Texture2D=material.get_shader_parameter("normal_map")
	expect(normal!=null and normal.get_image().get_pixel(0,0).a==0,"Without a companion normal atlas, existing surface shading remains selected")
	var cached: ShaderMaterial=library.pose_copy(material)
	# Normal maps are linear data, independently sized and not white-keyed.
	var source := Image.create(int(original.x)*4,int(original.y)*4,false,Image.FORMAT_RGB8)
	source.fill(Color(.65,.5,.975));source.set_pixel(0,0,Color.WHITE)
	expect(source.save_png(ProjectSettings.globalize_path(companion))==OK,"Test normal atlas written")
	expect(Mods.normal_texture_path(resource)==companion,"The normal atlas is found alongside the colour atlas")
	library.reload_textures()
	expect(material.get_shader_parameter("normal_map")==normal and cached.get_shader_parameter("normal_map")==normal,"Existing and cached pose materials share the reloaded normal texture")
	expect(normal.get_size()==Vector2(source.get_size()) and normal.get_image().has_mipmaps(),"Normal atlases retain their resolution and receive normalized mipmaps")
	var loaded: Image=library.normal_image(resource)
	expect(loaded.get_pixel(0,0).a==1 and loaded.get_pixel(1,1).is_equal_approx(source.get_pixel(1,1)),"Normal pixels are loaded as linear vector data without the albedo's white cut-out key")
	expect(material.get_shader_parameter("texture_size")==original,"A larger normal atlas keeps the original atlas UV scale")
	DirAccess.remove_absolute(companion);library.reload_textures()
	expect(normal.get_size()==Vector2(2,2) and library.normal_image(resource).get_pixel(0,0).a==0,"Removing the companion returns existing materials to inferred shading")
	source.save_png(ProjectSettings.globalize_path(companion));library.reload_textures()
	expect(normal.get_size()==Vector2(source.get_size()),"Adding the companion again updates the same texture object")
	DirAccess.rename_absolute(albedo,albedo+".saved");library.reload_textures()
	expect(Mods.normal_texture_path(resource)==companion and normal.get_size()==Vector2(source.get_size()),"A normal atlas remains usable independently of the colour replacement")
	DirAccess.rename_absolute(albedo+".saved",albedo)
	DirAccess.remove_absolute(companion);library.reload_textures()

func tone(path: String, seconds: float) -> void:
	"""A short code-made sine as 16-bit PCM WAV, standing in for a player's file."""
	var wave := AudioStreamWAV.new();wave.format=AudioStreamWAV.FORMAT_16_BITS;wave.mix_rate=22050;wave.stereo=false
	var data := PackedByteArray();data.resize(int(22050*seconds)*2)
	for i in int(22050*seconds): data.encode_s16(i*2,int(sin(i*TAU*440.0/22050.0)*8000))
	wave.data=data;wave.save_to_wav(ProjectSettings.globalize_path(path))
func check_music(Mods, content, folder: String) -> void:
	"""A music file replaces a converted track, loops, and restores."""
	DirAccess.make_dir_recursive_absolute(folder.path_join("music"))
	expect(Mods.music_path("station").is_empty(),"No music mod means the converted track plays")
	var audio=load("res://native/presentation/dive_audio.gd").new();root.add_child(audio)
	audio.configure(null,content.root)
	var converted=audio.music_tracks.get("station")
	tone(folder.path_join("music/station.wav"),1.5)
	expect(Mods.music_path("station")==folder.path_join("music/station.wav") and Mods.audio_kind(Mods.music_path("station"))=="wav","A WAV is found under music/ by the track name")
	audio.reload_music(content.root)
	var replaced=audio.music_tracks.get("station")
	expect(replaced is AudioStreamWAV and replaced!=converted and absf(replaced.get_length()-1.5)<.01,"The replacement stands for the station track")
	expect(replaced.loop_mode==AudioStreamWAV.LOOP_FORWARD and replaced.loop_end==roundi(1.5*22050),"The replacement loops over its whole length")
	expect(audio.music_sources.get("station","")==folder.path_join("music/station.wav") and audio.station_music==replaced,"The docked track is the replacement")
	var status: Dictionary=Mods.music_status(content.root,Mods.TRACKS[1])
	expect(status.replaced and status.readable and absf(status.length-1.5)<.01,"The music status reports the replacement and its length")
	var junk := folder.path_join("junk.ogg");var file := FileAccess.open(junk,FileAccess.WRITE);file.store_string("not audio");file.close()
	expect(Mods.audio_kind(junk)=="" and Mods.install_music("intro",ProjectSettings.globalize_path(junk))!="","A file that is not audio is refused whatever its name")
	# A picked file arrives under a staging name, not its own.
	var sample := folder.path_join("sample.bin");tone(folder.path_join("sample.wav"),.5);DirAccess.rename_absolute(folder.path_join("sample.wav"),sample)
	expect(Mods.install_music("intro",ProjectSettings.globalize_path(sample))=="" and FileAccess.file_exists(Mods.user_music_path("intro","wav")),"Installing a WAV places it in the user mods folder by its content")
	# The check reads only its own root, so the installed copy is removed here.
	DirAccess.remove_absolute(Mods.user_music_path("intro","wav"))
	expect(Mods.remove_music("station") and Mods.music_path("station").is_empty(),"Restoring removes the replacement file")
	audio.reload_music(content.root)
	expect(audio.music_tracks.get("station")==converted and not audio.music_sources.has("station"),"After the restore the converted track plays again")
	audio.queue_free()
	for name in ["junk.ogg","sample.bin","music"]: DirAccess.remove_absolute(folder.path_join(name))
