extends RefCounted
## Geometry is decoded from the supplied JAR, never generated as replacement art.

const UNIT := 0.01
const CabinWindows = preload("res://native/presentation/cabin_windows.gd")
const Accel = preload("res://native/accel.gd")
var root := ""
var models: Dictionary = {}
var meshes: Dictionary = {}
var station_shadow_meshes: Dictionary = {}
var station_shadow_shaders: Dictionary = {}
var textures: Dictionary = {}
## The same atlases with the cut-out key made transparent; see texture().
var keyed_textures: Dictionary = {}
var texture_resources: Dictionary = {}
var texture_sizes: Dictionary = {}
var surface_maps: Dictionary = {}
var normal_maps: Dictionary = {}
var shaders: Dictionary = {}
var opaque_station_shaders: Dictionary = {}
var station_depth_shaders: Dictionary = {}
var native_pose_cache: Dictionary = {}
var native_bones_cache: Dictionary = {}
## What Model works out from a hull's posed geometry (its headlights, lens and
## stern faces, solid bounds and engine outlets), kept for every instance of
## that hull in that pose: the shader bake alone builds each hull five times.
var hull_analysis: Dictionary = {}
var native_animations: Dictionary = {}
var enhanced := true
var cabin_lights := true
var blue_headlights := false
var headlight_mode := preload("res://native/presentation/headlight_options.gd").DEFAULT
var bioluminescence := true
var station_smoothing := false
var ship_smoothing := false
var surface_roughness := 0.62
var surface_specular := 0.35
var water_to_world := Transform3D.IDENTITY
var ocean_strength := 0.0
var effect_glow := 1.6
## Graphics shadow quality, 0 (off) to 3 (high); see graphics_quality.gd.
var shadow_level := 3
## A view that chooses which lamps cast shadows (world_view.gd) builds them unshadowed.
var shadow_budgeted := false

## The game's frame to Godot's: y and z the other way. A turn expressed in
## the game's units becomes S*R*S in Godot.
const SIM_FLIP := Basis(Vector3(1,0,0),Vector3(0,-1,0),Vector3(0,0,-1))

static func point(v: Array, offset: int = 0) -> Vector3:
	return Vector3(float(v[offset]), -float(v[offset+1]), -float(v[offset+2])) * UNIT

static func matrix(v: Array, fixed: bool = false) -> Transform3D:
	var d := 4096.0 if fixed else 1.0
	var b := Basis(Vector3(v[0], -v[4], -v[8])/d, Vector3(-v[1], v[5], v[9])/d, Vector3(-v[2], v[6], v[10])/d)
	return Transform3D(b, Vector3(v[3], -v[7], -v[11]) * UNIT)

func texture(resource: String, alpha: bool = false) -> Texture2D:
	"""The atlas, one image whichever polygons ask for it. The cut-out
	polygons key out its pure white, which is what the phone's palette index
	0 was, so a replacement need only keep its see-through areas white (or
	transparent). They sample a keyed copy (keyed_image) so that filtering
	cannot carry the key's white into the art beside it."""
	var path := root.path_join(resource)
	if resource.ends_with(".bmp"): path += ".png"
	if not textures.has(path):
		var img := source_image(path,resource)
		if img == null: return null
		texture_resources[path]=resource
		var keyed := keyed_image(img)
		img.generate_mipmaps()
		textures[path] = ImageTexture.create_from_image(img)
		keyed_textures[path] = ImageTexture.create_from_image(keyed)
	return keyed_textures[path] if alpha else textures[path]

func source_image(path: String, resource: String) -> Image:
	var img := Image.load_from_file(path)
	if img == null:
		push_error("Missing imported texture: " + path)
		return null
	if not texture_sizes.has(path): texture_sizes[path]=Vector2(img.get_width(),img.get_height())
	# A player's own atlas stands in for the imported one at any size; the
	# art keeps addressing it by the original's texels (texture_size).
	var replacement := preload("res://native/presentation/mods.gd").texture_path(resource)
	if replacement.is_empty():replacement=preload("res://native/textures/reconstructed_textures.gd").texture_path(root,resource)
	if not replacement.is_empty():
		var own := Image.load_from_file(replacement)
		if own!=null: img=own
		else: push_warning("Could not read replacement texture: "+replacement)
	img.convert(Image.FORMAT_RGBA8)
	return img

static func keyed_image(source: Image) -> Image:
	"""The atlas with its key made transparent, every keyed texel taking the
	colour of the art next to it, then mipmapped. Sampled smoothly, a white
	key bled into the texels around it and, a few mip levels down, into whole
	tiles: the algae grew pale fringes and pale squares that no longer read as
	the key, so they were drawn instead of cut out."""
	var keyed := source.duplicate() as Image
	var bytes := keyed.get_data()
	for i in range(0,bytes.size(),4):
		if bytes[i+3]<128 or (bytes[i]>=247 and bytes[i+1]>=247 and bytes[i+2]>=247): bytes[i+3]=0
	keyed.set_data(keyed.get_width(),keyed.get_height(),false,Image.FORMAT_RGBA8,bytes)
	keyed.fix_alpha_edges()
	keyed.generate_mipmaps()
	return keyed

func reload_textures() -> void:
	"""Reads every atlas again, replacement or original, into the textures
	the materials already hold, so a mod added or removed shows at once."""
	# Headlight tints are read from the atlas.
	hull_analysis.clear()
	for path in textures.keys():
		if not texture_resources.has(path): continue
		var img := source_image(path,texture_resources[path])
		if img==null: continue
		keyed_textures[path].set_image(keyed_image(img))
		img.generate_mipmaps()
		textures[path].set_image(img)
		var surface_key := root.path_join(texture_resources[path])
		if surface_maps.has(surface_key):
			surface_maps[surface_key].set_image(preload("res://native/presentation/imported_surface.gd").derive(img,texture_sizes[path]))
		if normal_maps.has(surface_key):
			normal_maps[surface_key].set_image(normal_image(texture_resources[path]))

func texture_size(resource: String, alpha: bool = false) -> Vector2:
	"""The imported atlas's size in texels, which is what the geometry's
	texture coordinates count in, whatever size is actually drawn."""
	var path := root.path_join(resource)
	if resource.ends_with(".bmp"): path += ".png"
	if not texture_sizes.has(path): texture(resource,alpha)
	return texture_sizes.get(path,Vector2.ONE)

func data(resource: String) -> Dictionary:
	if not models.has(resource):
		var path := root.path_join(resource + ".json")
		models[resource] = JSON.parse_string(FileAccess.get_file_as_string(path))
		var source: Dictionary = numbered(models[resource])
		var counts: PackedFloat64Array = source.bone_counts
		var boxes: PackedFloat64Array = Accel.bone_bounds(source.vertex_array,counts)[0]
		var bounds: Array = []
		for b in counts.size():
			var at := b*7
			bounds.append(AABB(Vector3(boxes[at+1],boxes[at+2],boxes[at+3]),Vector3(boxes[at+4],boxes[at+5],boxes[at+6])) if boxes[at] > 0.0 else null)
		source["segment_bounds"] = bounds
		if resource.get_file() in ["station_engine.mbac","station_bridge_02.mbac"]:seal_station_sockets(models[resource])
	return models[resource]

static func numbered(source: Dictionary) -> Dictionary:
	"""The model's vertices, normals and bones' vertex counts once more as
	numbers in a row, which Accel reads; kept with the model."""
	if not source.has("bone_counts"):
		source["vertex_array"] = PackedFloat64Array(source.vertices)
		source["normal_array"] = PackedFloat64Array(source.get("normals",[]))
		var counts := PackedFloat64Array()
		for bone: Dictionary in source.bones: counts.append(int(bone.vertices))
		source["bone_counts"] = counts
	return source

func seal_station_sockets(source: Dictionary) -> void:
	# Imported connector ends are open triangular sockets. Close their exact
	# boundary, reusing the owner's vertices/UVs; leave the rotor aperture alone.
	var edges: Dictionary={};var points: Array=[];var transforms: Array=[];var cursor:=0
	for bone in source.bones:
		var pose:=matrix(bone.matrix)
		if int(bone.parent)>=0:pose=transforms[int(bone.parent)]*pose
		transforms.append(pose)
		for i in int(bone.vertices):
			points.append((pose*point(source.vertices,cursor*3)).snapped(Vector3.ONE*.001));cursor+=1
	for poly in source.polygons:
		if int(poly.blend)!=0:continue
		for offset in range(0,poly.indices.size(),3):
			for corner in 3:
				var a:int=poly.indices[offset+corner];var b:int=poly.indices[offset+(corner+1)%3]
				var pa:Vector3=points[a];var pb:Vector3=points[b]
				if pa.is_equal_approx(pb):continue
				var key:=str([pa,pb] if str(pa)<str(pb) else [pb,pa])
				if edges.has(key):edges[key].count+=1
				else:edges[key]={"count":1,"a":a,"b":b,"poly":poly}
	var boundary: Array=edges.values().filter(func(e):return e.count==1)
	var caps: Array=[]
	for edge in boundary:
		for next in boundary:
			if points[edge.b]!=points[next.a]:continue
			for last in boundary:
				if points[next.b]!=points[last.a] or points[last.b]!=points[edge.a]:continue
				var ids: Array=[edge.a,edge.b,next.b]
				# Each loop is visited three times; emit only its lowest index start.
				if edge.a!=ids.min():continue
				var cap:Dictionary=edge.poly.duplicate(true);cap.indices=[ids[2],ids[1],ids[0]];cap.double_sided=true;cap.attributes=[]
				for e in [next,edge,last]:
					var index:=0
					for j in e.poly.indices.size():
						if int(e.poly.indices[j])==int(e.a):index=j;break
					cap.attributes.append_array(e.poly.attributes.slice(index*5,index*5+5))
				caps.append(cap)
	source.polygons.append_array(caps)
	source["socket_caps"]=caps.size()

func surface_map(resource: String) -> Texture2D:
	var key := root.path_join(resource)
	if not surface_maps.has(key):
		var source := texture(resource).get_image()
		surface_maps[key]=ImageTexture.create_from_image(preload("res://native/presentation/imported_surface.gd").derive(source,texture_size(resource)))
	return surface_maps[key]

func normal_image(resource: String) -> Image:
	var path := preload("res://native/presentation/mods.gd").normal_texture_path(resource)
	# A custom colour atlas keeps its own surface treatment; the generated
	# normal map belongs only to the generated colour atlas.
	if path.is_empty() and preload("res://native/presentation/mods.gd").texture_path(resource).is_empty():
		path=preload("res://native/textures/reconstructed_textures.gd").texture_path(root,resource,true)
	if not path.is_empty():
		var image := Image.load_from_file(path)
		if image!=null:
			image.convert(Image.FORMAT_RGBA8)
			image.generate_mipmaps(true)
			return image
		push_warning("Could not read replacement normal texture: "+path)
	# Alpha zero selects the existing shading exactly. Keep this texture
	# object alive across reloads so cached pose materials update with it.
	var neutral := Image.create(2,2,false,Image.FORMAT_RGBA8)
	neutral.fill(Color(0.5,0.5,1.0,0.0));neutral.generate_mipmaps(true)
	return neutral

func normal_map(resource: String) -> Texture2D:
	var key := root.path_join(resource)
	if not normal_maps.has(key):normal_maps[key]=ImageTexture.create_from_image(normal_image(resource))
	return normal_maps[key]

## The lamp sprites of the original, additive quads that carry a whole
## radial glow from an atlas: the main atlas has two thirty-two texel ones at
## its top left, red then blue, and the effects atlas eight sixteen texel
## ones along its bottom, red, orange, yellow, green, cyan, blue, deep blue
## and magenta. Enhanced graphics give each a light of its own.
## Station and mine lamps keep their sprites, where they were, and only gain
## a light; a creature's lure is drawn as a point instead of its sprite.
const LAMP_SHEETS := {
	"deep.bmp":{"cell":32,"origin":Vector2i(0,0),"columns":2,"rows":1,"halo":false,"tints":[Color(1.0,0.27,0.3),Color(0.36,0.62,1.0)]},
	"fx.bmp":{"cell":16,"origin":Vector2i(0,96),"columns":4,"rows":2,"halo":true,"tints":[Color(1.0,0.25,0.25),Color(1.0,0.6,0.2),Color(1.0,0.95,0.3),Color(0.3,1.0,0.4),Color(0.3,1.0,1.0),Color(0.35,0.65,1.0),Color(0.3,0.4,1.0),Color(1.0,0.35,1.0)]}}
const LAMP_ENERGY := 18.0

static func lamp_sheet(atlas: String) -> Dictionary:
	var name := atlas.get_file()
	for suffix in [".png",".bmp"]:
		if name.ends_with(suffix) and LAMP_SHEETS.has(name.trim_suffix(suffix)):return LAMP_SHEETS[name.trim_suffix(suffix)]
	return LAMP_SHEETS.get(name,{})

static func lamp_tint(polygon: Dictionary, sheet: Dictionary) -> Color:
	"""The lamp colour of a face that carries a whole glow sprite; a
	transparent black for an ordinary face, a slice of a sprite (a laser beam
	or a mine's tail glow), or a face that is not additive."""
	if sheet.is_empty() or int(polygon.blend)!=4 or int(polygon.texture)!=0:return Color(0,0,0,0)
	var a: Array=polygon.attributes
	var low := Vector2(1e9,1e9);var high := Vector2(-1e9,-1e9)
	for j in polygon.indices.size():
		var uv := Vector2(float(a[j*5]),float(a[j*5+1]))
		low=low.min(uv);high=high.max(uv)
	var cell: int=sheet.cell;var origin: Vector2i=sheet.origin
	var column := int(floor((low.x-origin.x)/cell));var row := int(floor((low.y-origin.y)/cell))
	if column<0 or row<0 or column>=int(sheet.columns) or row>=int(sheet.rows):return Color(0,0,0,0)
	var left: float=origin.x+column*cell;var top: float=origin.y+row*cell
	if high.x>left+cell-1 or high.y>top+cell-1:return Color(0,0,0,0)
	if high.x-low.x<cell*.75 or high.y-low.y<cell*.75:return Color(0,0,0,0)
	return sheet.tints[row*int(sheet.columns)+column]

func lamps_for(resource: String, pattern: int, atlas: String) -> Array:
	return mesh_for(resource,pattern,atlas)[2]

func mesh_for(resource: String, pattern: int, atlas: String = "", lenses: Dictionary={}, headlights: Dictionary={}, hull: bool=false, tails: Dictionary={}) -> Array:
	var sheet := lamp_sheet(atlas) if enhanced else {}
	var key := resource + ":" + str(pattern) + (":lamps:"+atlas if not sheet.is_empty() else "")+(":hull" if hull else "")
	if not lenses.is_empty():key+=":lenses:"+str(lenses)
	if not headlights.is_empty():key+=":headlights:"+str(headlights)
	if not tails.is_empty():key+=":tails:"+str(tails)
	if meshes.has(key):
		return meshes[key]
	var source := data(resource)
	# Each vertex's bone, needed only for lamps.
	var vertex_bones: Array[int] = []
	var groups: Dictionary = {}
	# The crossed quads of one lamp share a centre; each centre is one light.
	var lamps: Array = [];var lamp_index: Dictionary = {}
	for polygon_index in source.polygons.size():
		var polygon: Dictionary=source.polygons[polygon_index]
		if int(polygon.pattern) != 0 and (int(polygon.pattern) & pattern) == 0:
			continue
		var tint := lamp_tint(polygon,sheet)
		if tint.a>0:
			var box := AABB()
			for j in polygon.indices.size():
				var vertex := point(source.vertices,int(polygon.indices[j])*3)
				box=AABB(vertex,Vector3.ZERO) if j==0 else box.expand(vertex)
			var centre := box.get_center()
			# A hangar's berth lamps all sit at their own bone's origin: the
			# bone is what tells them apart.
			if vertex_bones.is_empty():
				for i in source.bones.size():
					for j in int(source.bones[i].vertices): vertex_bones.append(i)
			var bone: int=vertex_bones[int(polygon.indices[0])]
			var slot := str([tint,bone,centre.snapped(Vector3.ONE*0.05)])
			if not lamp_index.has(slot):
				lamp_index[slot]=lamps.size()
				lamps.append({"centre":centre,"radius":0.0,"tint":tint,"bone":bone,"halo":bool(sheet.halo),"shadow":resource.get_file().begins_with("station_")})
			var entry: Dictionary=lamps[lamp_index[slot]]
			entry.radius=maxf(entry.radius,box.size[box.size.max_axis_index()]*.5)
			# A sprite that becomes a point leaves the mesh; the others stay.
			if entry.halo:continue
		var a: Array = polygon.attributes
		var is_textured := int(polygon.texture) >= 0
		var lit := int(a[2 if is_textured else 3]) != 0
		var alpha := is_textured and int(a[4]) != 0
		var door:bool=is_hangar_door(resource,polygon)
		var two_sided:bool=polygon.double_sided or (resource.get_file().begins_with("station_") and int(polygon.blend)==0)
		var lens: int=lenses.get(polygon_index,0)
		var headlight: bool=headlights.has(polygon_index)
		# A lens keeps its own surface; a lamp listed for it only adds light.
		var tail: int=0 if lens>0 else int(tails.get(polygon_index,0))
		# On a hull only a real pane is glass. Anything else that samples the
		# pane's black (a slice of it, or a face mapped just over the tile's
		# edge) is paint.
		var painted: bool=(hull and lens==0 and tail==0 and not CabinWindows.is_pane(source,polygon)) or tail==CabinWindows.STERN_PAINT
		if painted:tail=0
		# Compared by value: an array key needs no text built for every face.
		var group_key := [int(polygon.texture), int(polygon.blend), two_sided, lit, alpha,door,lens,headlight,painted,tail]
		if not groups.has(group_key):
			groups[group_key] = {"texture": int(polygon.texture), "blend": int(polygon.blend), "double": two_sided, "door":door, "lens":lens, "headlight":headlight, "painted":painted, "tail":tail, "lit": lit, "alpha": alpha, "faces": []}
		groups[group_key].faces.append(polygon)
	var mesh := ArrayMesh.new()
	var surfaces: Array = []
	numbered(source)
	var counts: PackedFloat64Array = source.bone_counts
	var normal_array: PackedFloat64Array = source.normal_array
	for g: Dictionary in groups.values():
		# The group's corners, a polygon at a time; Accel turns them into the
		# vertex arrays, a corner at a time.
		var indices := PackedFloat64Array()
		var attributes := PackedFloat64Array()
		for poly: Dictionary in g.faces:
			indices.append_array(PackedFloat64Array(poly.indices))
			attributes.append_array(PackedFloat64Array(poly.attributes.slice(0,poly.indices.size()*5)))
		var params := PackedFloat64Array([source.vertex_array.size()/3,normal_array.size(),indices.size(),counts.size()])
		params.append_array(counts);params.append_array(normal_array);params.append_array(indices);params.append_array(attributes)
		var built: Array = Accel.mesh_arrays(source.vertex_array,params)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = built[0]
		arrays[Mesh.ARRAY_NORMAL] = built[1]
		arrays[Mesh.ARRAY_TEX_UV] = built[2]
		arrays[Mesh.ARRAY_TEX_UV2] = built[3]
		arrays[Mesh.ARRAY_COLOR] = built[4]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		surfaces.append(g)
	meshes[key] = [mesh, surfaces, lamps]
	return meshes[key]

static func is_hull_call(call: Dictionary) -> bool:
	return bool(call.get("hull_coating",false)) and not bool(call.get("station_coating",false))

static func is_hangar_door(resource: String, polygon: Dictionary) -> bool:
	"""The berth door of either hangar: the panel between the blue lamps is
	the one face of each that is painted with the door's texels."""
	if not resource.get_file().begins_with("station_hangar_"):return false
	var a: Array=polygon.attributes
	for j in polygon.indices.size():
		var u := float(a[j*5]);var v := float(a[j*5+1])
		if u<48 or u>61 or v<98 or v>109:return false
	return true

func figure(call: Dictionary) -> Node3D:
	var node := Node3D.new()
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	node.add_child(instance)
	var mesh_data := mesh_for(call.resource, int(call.pattern), call_atlas(call),call.get("headlight_lenses",{}),call.get("source_headlights",{}),is_hull_call(call),call.get("tail_lamps",{}))
	instance.mesh = mesh_data[0]
	# Light added or taken from the water throws no shadow: an explosion, a
	# shot or the depth-limit panel would otherwise darken the fog below it.
	if not mesh_data[1].is_empty() and mesh_data[1].all(func(g): return int(g.blend) in [4,6]):
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	apply_figure_materials(node,call)
	if bool(call.get("station_coating",false)):
		var shadow := preload("res://native/presentation/station_shadow.gd").new()
		node.add_child(shadow);shadow.configure(self,call,mesh_data)
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var points: Array=[]
	if sky_pass_for_call(call)==0 and bool(call.get("source_glow_visible",true)) and call.effect.get("transparency",true):
		for lamp in mesh_data[2]:points.append({"node":add_lamp(node,lamp),"lamp":lamp})
	# Keep the small lamps attached even when switched off, so cached poses
	# and animation variants can restore them without rebuilding the hull.
	if bool(call.get("cabin_lamps",call.get("cabin_windows",false))):
		for lamp in CabinWindows.lamps(data(call.resource),int(call.pattern),call.get("headlight_lenses",{}),call.get("tail_lamps",{})):
			lamp.cabin=true
			points.append({"node":add_lamp(node,lamp),"lamp":lamp})
	for lamp in CabinWindows.tail_lamps(data(call.resource),int(call.pattern),call.get("tail_lamps",{})):
		points.append({"node":add_lamp(node,lamp),"lamp":lamp})
	node.set_meta("lamps",points)
	return node

func add_lamp(node: Node3D, lamp: Dictionary) -> Node3D:
	"""One of the original's lamp sprites as a light: a point
	light at the sprite's centre that reaches a few sprite-widths and lights
	whatever the lamp is near, and, for a lure drawn as a point, a halo
	billboard the size of the sprite in its place."""
	var holder := Node3D.new();holder.name="Lamp";node.add_child(holder)
	if lamp.halo:
		var halo := MeshInstance3D.new();var quad := QuadMesh.new();quad.size=Vector2.ONE
		var material := ShaderMaterial.new();material.shader=preload("res://native/presentation/lamp_point.gdshader")
		material.set_shader_parameter("tint",lamp.tint);material.set_shader_parameter("radius",lamp.radius)
		quad.material=material;halo.mesh=quad;halo.name="Halo"
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.custom_aabb=AABB(Vector3.ONE*-lamp.radius,Vector3.ONE*lamp.radius*2)
		holder.add_child(halo)
	var light := OmniLight3D.new();light.name="Light";holder.add_child(light)
	light.light_color=lamp.tint;light.light_energy=float(lamp.get("energy",LAMP_ENERGY));light.light_size=0.0
	light.light_specular=float(lamp.get("specular",0.5))
	# The hangar's animated berth lamps blink at their fixtures. A broad point
	# light reached the adjoining modules, making unrelated roofs pulse with
	# each frame of the berth animation despite the shadow map. Keep the glow
	# local while the imported sprite still shows at its authored size.
	light.omni_range=clampf(lamp.radius*(3.0 if lamp.get("shadow",false) else 10.0),8.0 if lamp.get("shadow",false) else 15.0,20.0 if lamp.get("shadow",false) else 90.0)
	if lamp.has("range"):light.omni_range=lamp.range
	light.omni_attenuation=1.0
	# Station lamps must stop at the surrounding geometry. An unshadowed
	# blinking lamp recoloured walls behind unrelated modules. Mines and
	# moving creature lures retain their cheaper unshadowed point lights.
	light.set_meta("wanted_shadow",bool(lamp.get("shadow",false)))
	if lamp.get("shadow",false):light.add_to_group("shadow_lamps")
	preload("res://native/presentation/graphics_quality.gd").sprite_lamp_shadow(light,bool(lamp.get("shadow",false)),shadow_level,shadow_budgeted);light.shadow_bias=.08;light.shadow_normal_bias=float(lamp.get("shadow_normal_bias",.6))
	light.light_volumetric_fog_energy=float(lamp.get("fog_energy",.6))
	light.distance_fade_enabled=true;light.distance_fade_begin=float(lamp.get("fade_begin",420));light.distance_fade_length=float(lamp.get("fade_length",180))
	holder.position=lamp.centre
	return holder

## How far from the join, along the part's Z, the hinge bend reaches its full
## angle; the pose shader's hinge_reach.
const HINGE_REACH := 1.5

static func bend_lamp(rest: Transform3D, axis: int, bend: float) -> Transform3D:
	"""The pose shader bends a hinged part's vertices about its local Y (axis
	1) or X by their distance from the join; a lamp on that part - the lure at
	the end of an anglerfish's rod - bends with them, or it hangs beside the
	tip whenever the fish turns its head."""
	if bend==0.0:return rest
	var a: float=bend*smoothstep(0.0,HINGE_REACH,absf(rest.origin.z))
	var turn := Basis(Vector3.UP if axis==1 else Vector3.RIGHT,a)
	return Transform3D(turn*rest.basis,turn*rest.origin)

static func set_lamp_hinge(node: Node3D, axis: int, bend: float) -> void:
	node.set_meta("hinge",[axis,bend])
	for point in node.get_meta("lamps",[]):
		if point.has("rest"):point.node.transform=bend_lamp(point.rest,axis,bend)

static func pulse_cabin_lamps(node: Node3D, value: float) -> void:
	"""The cabin lamps' share of the windows' slow rise and fall."""
	for point in node.get_meta("lamps",[]):
		if not point.lamp.get("cabin",false):continue
		var light := (point.node as Node3D).get_node_or_null("Light") as OmniLight3D
		if light!=null and light.visible:
			light.light_energy=float(point.lamp.energy)*value*CabinWindows.pulse(CabinWindows.clock,point.lamp.get("window",point.lamp.centre))

static func set_lamp_visibility(node: Node3D, value: float, cabins: bool=true) -> void:
	for point in node.get_meta("lamps",[]):
		var holder: Node3D=point.node
		var halo := holder.get_node_or_null("Halo") as MeshInstance3D
		if halo!=null:halo.mesh.material.set_shader_parameter("visibility",value)
		var light := holder.get_node_or_null("Light") as OmniLight3D
		if light!=null:
			light.visible=cabins or not point.lamp.get("cabin",false)
			light.light_energy=float(point.lamp.get("energy",LAMP_ENERGY))*value if light.visible else 0.0

func apply_figure_materials(node: Node3D, call: Dictionary) -> void:
	var instance := node.get_node("Mesh") as MeshInstance3D
	var mesh_data := mesh_for(call.resource, int(call.pattern), call_atlas(call),call.get("headlight_lenses",{}),call.get("source_headlights",{}),is_hull_call(call),call.get("tail_lamps",{}))
	for i in mesh_data[1].size():
		var g: Dictionary = mesh_data[1][i]
		var resource_name := ""
		if g.texture >= 0 and g.texture < call.textures.size():
			resource_name = call.textures[g.texture]
		var blend: int = g.blend if call.effect.get("transparency",true) else 0
		var look: Dictionary = call.get("replacement",{})
		var pixelated: bool=call.get("pixelated_station",false) or (blend==0 and call.get("pixelated_ship",false))
		var smoothed: bool=call.get("smoothed_station",false) or (blend==0 and call.get("smoothed_ship",false))
		var mat := affine_material(resource_name,blend,g.double,(g.lit or not look.is_empty()) and call.effect.lit,g.alpha,int(call.get("sky_pass",0)),pixelated,smoothed,g.headlight,bool(call.get("station_coating",false)) and look.is_empty())
		mat.set_meta("source_headlight",g.headlight)
		if not look.is_empty() and blend==0 and sky_pass_for_call(call)==0:
			mat.set_shader_parameter("replacement_enabled",true)
			mat.set_shader_parameter("replacement_albedo",call.replacement_texture)
			mat.set_shader_parameter("replacement_tint",Color(look.color))
			mat.set_shader_parameter("replacement_roughness",float(look.roughness))
			mat.set_shader_parameter("replacement_metallic",float(look.metallic))
			mat.set_shader_parameter("replacement_scale",float(look.scale))
			mat.set_shader_parameter("replacement_relief",float(look.get("relief",0.0)))
			mat.set_shader_parameter("replacement_panels",bool(look.get("panels",true)))
			mat.set_shader_parameter("architecture_enabled",bool(look.get("architecture",false)))
			var biology: Dictionary = call.get("biology",{})
			if not biology.is_empty():
				mat.set_shader_parameter("biology_enabled",true)
				mat.set_shader_parameter("biology_dorsal",biology.dorsal)
				mat.set_shader_parameter("biology_ventral",biology.ventral)
				mat.set_shader_parameter("biology_height",Vector2(biology.low,biology.high))
				if biology.eyes.size()==2:
					mat.set_shader_parameter("biology_eye_left",biology.eyes[0])
					mat.set_shader_parameter("biology_eye_right",biology.eyes[1])
		mat.set_shader_parameter("hangar_door",g.get("door",false))
		mat.set_shader_parameter("painted_glass",g.get("painted",false))
		mat.set_shader_parameter("tail_lamp",g.get("tail",0))
		var lens: int=g.get("lens",0)
		mat.set_shader_parameter("headlight_lens",lens)
		if lens>0:mat.set_shader_parameter("headlight_lens_color",call.headlight_tints[lens-1])
		instance.set_surface_override_material(i, mat)
	node.set_meta("station_smoothing",station_smoothing)
	node.set_meta("ship_smoothing",ship_smoothing)
	var shadow := node.get_node_or_null("StationShadow")
	if shadow!=null:shadow.set_coverage("smoothed",bool(call.get("smoothed_station",false)))

static func call_atlas(call: Dictionary) -> String:
	var textures: Array=call.get("textures",[])
	return str(textures[0]) if textures.size()>0 else ""

static func sky_pass_for_call(call: Dictionary) -> int:
	return int(call.get("sky_pass",0))

func pose(node: Node3D, call: Dictionary) -> void:
	node.transform = matrix(call.layout.transform, true)
	var mesh := node.get_node("Mesh") as MeshInstance3D
	var pose_key: String = call.get("native_pose_key","")
	var transforms: Array[Transform3D] = []
	for values: Array in call.bones:
		transforms.append(matrix(values))
	while transforms.size() < 64:
		transforms.append(Transform3D.IDENTITY)
	var shadow := node.get_node_or_null("StationShadow")
	if shadow!=null:shadow.pose(transforms)
	# The lamps ride their own bone, as the sprites did, and a station's
	# animation blinks its lamps by shrinking their bones to nothing: a lamp
	# whose bone is shrunk away is dark, light and all.
	var hinge: Array=node.get_meta("hinge",[1,0.0])
	for point in node.get_meta("lamps",[]):
		var bone: Transform3D=transforms[int(point.lamp.bone)]
		point.rest=Transform3D(bone.basis.orthonormalized(),bone*point.lamp.centre)
		point.node.transform=bend_lamp(point.rest,int(hinge[0]),float(hinge[1]))
		point.node.visible=bone.basis.get_scale().length_squared()>0.75
	if not pose_key.is_empty() and native_pose_cache.has(pose_key):
		var cached: Dictionary = native_pose_cache[pose_key]
		mesh.custom_aabb=cached.bounds
		for i in cached.materials.size(): mesh.set_surface_override_material(i,cached.materials[i])
		return
	mesh.custom_aabb = pose_bounds(call.resource,transforms)
	var pose_materials: Array = []
	for i in mesh.mesh.get_surface_count():
		var mat := mesh.get_surface_override_material(i) as ShaderMaterial
		if not pose_key.is_empty():
			mat=pose_copy(mat); mesh.set_surface_override_material(i,mat)
			pose_materials.append(mat)
		mat.set_shader_parameter("source_bones",transforms)
		mat.set_shader_parameter("water_to_world",water_to_world)
		mat.set_shader_parameter("ocean_strength",ocean_strength)
		mat.set_shader_parameter("distance_haze",float(call.get("distance_haze",0.0)))
		var source_headlight: bool=mat.get_meta("source_headlight",false)
		var source_visible: bool=bool(call.get("source_glow_visible",true)) or (source_headlight and bool(call.get("classic_headlights",false)))
		if source_headlight and not bool(call.get("headlights_powered",true)):source_visible=false
		mat.set_shader_parameter("source_glow_visible",source_visible)
		mat.set_shader_parameter("source_ambient",float(1800 if source_headlight else call.effect.ambient)/4096.0)
		mat.set_shader_parameter("source_intensity",float(2200 if source_headlight else call.effect.intensity)/4096.0)
		mat.set_shader_parameter("source_light",point(call.effect.direction).normalized())
		mat.set_shader_parameter("station_coating",bool(call.get("station_coating",false)))
		mat.set_shader_parameter("hull_coating",bool(call.get("hull_coating",false)))
		mat.set_shader_parameter("cabin_windows",bool(call.get("cabin_windows",false)))
		var lens: int=mat.get_shader_parameter("headlight_lens")
		if lens>0:mat.set_shader_parameter("headlight_lens_color",call.headlight_tints[lens-1])
		mat.set_shader_parameter("bioluminescence",float(call.get("bioluminescence",0.0)))
		mat.set_shader_parameter("alga_pigment",float(call.get("alga_pigment",0.0)))
		mat.set_shader_parameter("surface_roughness",surface_roughness)
		mat.set_shader_parameter("surface_specular",surface_specular)
		mat.set_shader_parameter("effect_glow",(maxf(effect_glow,1.1) if bool(call.get("station_coating",false)) else effect_glow)+float(call.get("effect_boost",0.0)))
	if not pose_key.is_empty():
		if native_pose_cache.size()>=512: native_pose_cache.erase(native_pose_cache.keys()[0])
		native_pose_cache[pose_key]={"materials":pose_materials,"bounds":mesh.custom_aabb}

static func pose_copy(material: ShaderMaterial) -> ShaderMaterial:
	"""A pose material for the shared cache, taken from whatever the mesh is
	wearing. That may be one model's own fade, portal-clip or hangar-door
	instance, and a duplicate carries the instance's state and metadata:
	a station part first posed while its station was fading in was cached
	half dithered, and every part sharing the pose then flickered into a
	see-through box whenever its animation reached that frame."""
	while material.has_meta("stream_original") or material.has_meta("portal_original") or material.has_meta("hinge_original") or material.has_meta("opaque_original") or material.has_meta("weapon_original"):
		if material.has_meta("weapon_original"):material=material.get_meta("weapon_original")
		elif material.has_meta("opaque_original"):material=material.get_meta("opaque_original")
		elif material.has_meta("stream_original"):material=material.get_meta("stream_original")
		elif material.has_meta("portal_original"):material=material.get_meta("portal_original")
		else:material=material.get_meta("hinge_original")
	var copy := material.duplicate() as ShaderMaterial
	for name in ["stream_original","portal_original","hangar_instance","hinge_original"]:
		if copy.has_meta(name): copy.remove_meta(name)
	copy.set_shader_parameter("stream_visibility",1.0)
	copy.set_shader_parameter("portal_clip_enabled",false)
	copy.set_shader_parameter("hangar_open",0.0)
	copy.set_shader_parameter("hinge_bend",0.0)
	copy.set_shader_parameter("hinge_axis",1)
	# Lamp enablement belongs to a vessel, never to a shared animation pose.
	copy.set_shader_parameter("headlight_lens_enabled",true)
	return copy

func pose_bounds(resource: String, transforms: Array[Transform3D]) -> AABB:
	var bounds: Array = data(resource).segment_bounds
	var result := AABB()
	var first := true
	for i in bounds.size():
		if bounds[i] == null:
			continue
		var moved: AABB = transforms[i] * bounds[i]
		result = moved if first else result.merge(moved)
		first = false
	# Keep zero-thickness faces and float-rounding at the boundary visible.
	return result.grow(0.001)

func affine_material(resource: String, blend: int, double_sided: bool, lit: bool, alpha: bool, sky_pass: int = 0, pixelated: bool = false, smoothed: bool = false, classic: bool = false, station_surface: bool = false) -> ShaderMaterial:
	var use_enhanced := enhanced and not classic
	var modern := use_enhanced and sky_pass == 0
	station_surface=station_surface and modern and lit and blend==0
	var key := str([blend,double_sided,lit,alpha,use_enhanced,resource != "",sky_pass,pixelated,smoothed,station_surface])
	if not shaders.has(key):
		var modes := ["cull_disabled" if double_sided else "cull_back"]
		if not lit or not modern:
			modes.append("unshaded")
		if sky_pass == 0:
			if blend == 4:
				modes.append("blend_add")
				modes.append("fog_disabled")
			elif blend == 6:
				modes.append("blend_sub")
				modes.append("fog_disabled")
		# Sky ramps must never share mip levels with the neighboring ramp.
		var filtering := "filter_linear" if sky_pass != 0 and use_enhanced else ("filter_linear_mipmap_anisotropic" if modern else "filter_nearest")
		if smoothed:filtering="filter_linear_mipmap_anisotropic"
		elif pixelated:filtering="filter_nearest_mipmap"
		var code := "shader_type spatial;\nrender_mode %s;\n" % ", ".join(modes)
		code += '#include "res://native/presentation/ocean_background.gdshaderinc"\nglobal uniform float ocean_visual_time;\nuniform float distance_haze=0.0;\n'
		# Set each frame by abyss.gd: the depth-dimmed ambient and directional
		# scale of the classic light, and the station window warmth choice.
		code += "global uniform vec2 ocean_model_light;\nglobal uniform float ocean_station_warmth;\nglobal uniform float ocean_material_response;\n"
		# Sky samples are numeric byte-color data. Avoid losing dark ramp values
		# in Compatibility's 8-bit linear intermediate target.
		code += "uniform sampler2D albedo : %s%s, repeat_disable;\n" % ["source_color, " if sky_pass == 0 else "",filtering]
		if pixelated and resource!="":
			# The original atlas keeps nearest sampling. A larger replacement
			# needs its own texel grid and filtered minification, even when the
			# player keeps crisp magnified texels. Both samplers share one image.
			code += "uniform sampler2D albedo_filtered : %sfilter_linear_mipmap_anisotropic, repeat_disable;\n" % ("source_color, " if sky_pass == 0 else "")
		code += """
uniform bool replacement_enabled=false;
uniform bool replacement_panels=true;
uniform bool architecture_enabled=false;
uniform bool biology_enabled=false;
uniform vec4 biology_dorsal : source_color=vec4(0.3,0.5,0.5,1.0);
uniform vec4 biology_ventral : source_color=vec4(0.8,0.85,0.8,1.0);
uniform vec2 biology_height=vec2(-1.0,1.0);
uniform vec4 biology_eye_left=vec4(0.0);
uniform vec4 biology_eye_right=vec4(0.0);
uniform sampler2D replacement_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 replacement_tint : source_color=vec4(1.0);
uniform float replacement_roughness=0.55;
uniform float replacement_metallic=0.4;
uniform float replacement_scale=0.1;
uniform bool hangar_door=false;
uniform float hangar_open=0.0;
uniform float stream_visibility=1.0;
uniform bool source_glow_visible=true;
uniform float replacement_relief=0.0;
varying vec3 material_position;
varying vec3 material_normal;
varying vec3 architecture_position;
varying vec3 architecture_normal;
uniform mat4 source_bones[64];
// A creature's second part bends at its join with the body instead of
// turning whole: the angle, its axis (0 pitch, 1 yaw) and how far from
// the join the bend reaches before the part is carried rigidly.
uniform float hinge_bend = 0.0;
uniform int hinge_axis = 1;
const float hinge_reach = 1.5;
uniform vec2 texture_size = vec2(1.0);
uniform float source_ambient = 1.0;
uniform float source_intensity = 0.0;
uniform vec3 source_light = vec3(0.0,1.0,0.0);
uniform bool portal_clip_enabled = false;
uniform vec4 portal_clip_plane = vec4(0.0);
uniform bool station_coating = false;
uniform bool hull_coating = false;
uniform bool painted_glass = false;
uniform int tail_lamp = 0;
uniform bool cabin_windows = false;
uniform int headlight_lens = 0;
uniform bool headlight_lens_enabled = true;
uniform vec3 headlight_lens_color : source_color = vec3(.72,.9,1.0);
uniform float bioluminescence = 0.0;
uniform float alga_pigment = 0.0;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float normal_strength = 0.65;
uniform float surface_roughness = 0.62;
uniform float surface_specular = 0.35;
uniform float effect_glow = 1.6;
uniform mat4 water_to_world;
uniform float ocean_strength = 0.0;
varying vec3 water_position;
varying vec3 water_normal;
varying vec3 original_normal;
float caustic(vec2 p) {
	vec2 cell=floor(p),f=fract(p); float nearest=2.0,second=2.0;
	for(int y=-1;y<=1;y++){for(int x=-1;x<=1;x++){vec2 g=vec2(float(x),float(y)); vec2 id=cell+g; vec2 seed=fract(sin(vec2(dot(id,vec2(127.1,311.7)),dot(id,vec2(269.5,183.3))))*43758.5453); vec2 r=g+0.5+0.36*sin(TIME*0.48+6.2831*seed)-f; float d=dot(r,r); if(d<nearest){second=nearest;nearest=d;}else{second=min(second,d);}}}
	return pow(max(0.0,1.0-(second-nearest)*9.0),4.0);
}
vec3 to_linear(vec3 c) {
	return mix(c/12.92,pow((c+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),c));
}
vec3 to_srgb(vec3 c) {
	return mix(c*12.92,1.055*pow(max(c,vec3(0.0)),vec3(1.0/2.4))-0.055,step(vec3(0.0031308),c));
}
void vertex() {
	// Coatings follow the undeformed surface through both bone and world poses.
	material_position=VERTEX;
	material_normal=NORMAL;
	mat4 bone = source_bones[int(UV2.x+0.5)];
	VERTEX = (bone*vec4(VERTEX,1.0)).xyz;
	vec3 n = mat3(bone)*NORMAL;
	if(hinge_bend!=0.0){
		float a=hinge_bend*smoothstep(0.0,hinge_reach,abs(VERTEX.z));
		float c=cos(a);float s=sin(a);
		if(hinge_axis==1){VERTEX=vec3(c*VERTEX.x+s*VERTEX.z,VERTEX.y,c*VERTEX.z-s*VERTEX.x);n=vec3(c*n.x+s*n.z,n.y,c*n.z-s*n.x);}
		else{VERTEX=vec3(VERTEX.x,c*VERTEX.y-s*VERTEX.z,s*VERTEX.y+c*VERTEX.z);n=vec3(n.x,c*n.y-s*n.z,s*n.y+c*n.z);}
	}
	original_normal = mat3(MODEL_MATRIX)*n;
	water_position = (water_to_world*MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	water_normal = mat3(water_to_world)*original_normal;
""".replace("\n+","\n")
		if modern:
			# Enhanced lighting uses the geometric normal even for sheared poses.
			code += "if(abs(determinant(mat3(bone)))>0.000001){n=transpose(inverse(mat3(bone)))*NORMAL;}\n"
		code += "NORMAL=length(n)>0.00001?normalize(n):vec3(0.0,1.0,0.0); architecture_position=VERTEX; architecture_normal=NORMAL; }\n"
		# Station paint never uses vessel glazing, biological emission or
		# replacement materials. Compile those paths out instead of making every
		# wall pixel carry the full material's branches and temporary registers.
		# Keep the uniform declarations for the shared pose/material interface.
		if station_surface:
			# The station relief clamps its normal slope to 0.16. Engines that
			# support bounded-normal light rejection can skip lights behind it.
			code+="uniform float normal_deviation_limit=0.161;\n"
			var features := {"station_coating":"true","hull_coating":"true","replacement_enabled":"false","biology_enabled":"false","architecture_enabled":"false","painted_glass":"false","tail_lamp":"0","cabin_windows":"false","headlight_lens":"0","bioluminescence":"0.0"}
			for feature in features:code+="#define %s %s\n"%[feature,features[feature]]
		code += "void fragment(){\nfloat glazing=0.0;\n"
		# Both imported hangars map U along the door's height and V across
		# its width. Slide sideways, keeping the painted frame outside the cut.
		code += "bool door_panel=hangar_door && UV.x>49.5 && UV.x<59.5 && UV.y>98.5 && UV.y<108.5;\n#ifdef SURFACE_CUTOUT\nif(door_panel && hangar_open>0.0 && abs(UV.y-103.5)<5.0*hangar_open){discard;}\n#endif\nvec2 surface_uv=UV; if(door_panel){surface_uv.y-=sign(UV.y-103.5)*5.0*hangar_open;}\n"
		if sky_pass == 0:
			# Dither keeps opaque depth ordering; imported alpha/additive faces fade too.
			code += "#ifdef SURFACE_CUTOUT\nif(portal_clip_enabled && dot(portal_clip_plane,INV_VIEW_MATRIX*vec4(VERTEX,1.0))<0.0){discard;}\n"
			code += "float far_visibility=1.0-smoothstep(7000.0,9600.0,length(VERTEX));float coverage=stream_visibility*(IN_SHADOW_PASS?1.0:far_visibility);float threshold=fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));if(coverage<=threshold){discard;}\n#endif\n"
		if blend == 4 or blend == 6:
			code += "if(IN_SHADOW_PASS){discard;}\n"
			if sky_pass==0:code += "if(!source_glow_visible){discard;}\n"
		if sky_pass != 0 and sky_pass != blend:
			code += "discard;\n"
		# Perspective interpolation can turn a constant integer U=4 into 3.999999.
		# Stabilize the source's integer texel convention at sub-texel precision.
		# The door's end coordinates name the centers of its border texels.
		# Rounding there keeps both edges visible in crisp mode, centered on
		# the same aperture as the filtered texture and the departure path.
		var coords := "(surface_uv+vec2(0.5))/texture_size" if (use_enhanced or smoothed) and not pixelated else "(floor(surface_uv+vec2(hangar_door?0.5:0.0001))+vec2(0.5))/texture_size"
		# Snapping preserves the source's crisp texels, but its zero/jumping
		# derivatives cannot choose a stable mip level. Use the continuous UV
		# footprint so larger atlases do not flicker between full detail and
		# averaged mips as the camera crosses an original texel boundary.
		var sample := "textureGrad(albedo,%s,dFdx(surface_uv)/texture_size,dFdy(surface_uv)/texture_size)"%coords if pixelated else "texture(albedo,%s)"%coords
		if pixelated and resource!="":
			code += """
vec2 atlas_pixels=vec2(textureSize(albedo,0));
vec2 atlas_dx=dFdx(surface_uv)/texture_size,atlas_dy=dFdy(surface_uv)/texture_size;
vec4 color;
if(any(greaterThan(atlas_pixels,texture_size))){
	// Integrate the visible part of a replacement texel at a magnified edge.
	// Away from that one-screen-pixel transition, texel colours stay exact.
	// At minification this becomes continuous UV sampling, with anisotropic
	// mip filtering. Snapping to source texels would skip most replacement
	// detail and jump across it as the camera crosses the old coarse grid.
	vec2 atlas_uv=(surface_uv+vec2(0.5))/texture_size;
	vec2 texel_footprint=(abs(atlas_dx)+abs(atlas_dy))*atlas_pixels;
	vec2 footprint=clamp(texel_footprint,vec2(0.001),vec2(1.0));
	vec2 pixel=atlas_uv*atlas_pixels-0.5*footprint;
	vec2 coverage=clamp((fract(pixel)-(vec2(1.0)-footprint))/footprint,vec2(0.0),vec2(1.0));
	vec2 sampled_uv=(floor(pixel)+vec2(0.5)+coverage)/atlas_pixels;
	// Constant UV axes are paint swatches, not magnified texture edges.
	// Keep them continuous instead of amplifying tiny interpolation errors.
	sampled_uv=mix(atlas_uv,sampled_uv,step(vec2(0.001),texel_footprint));
	color=textureGrad(albedo_filtered,sampled_uv,atlas_dx,atlas_dy);
}else{
"""
			code += "color="+sample+";\n}\n"
		else:
			code += "vec4 color="+(sample if resource != "" else "vec4(OUTPUT_IS_SRGB?COLOR.rgb:to_linear(COLOR.rgb),COLOR.a)")+";\n"
		if alpha:
			# The phone keys palette index 0 on these polygons, and that entry is
			# pure white in every atlas; a replacement may use alpha instead.
			code += "if(color.a<0.5||all(greaterThanEqual(color.rgb,vec3(0.97)))){discard;}\n"
		if lit and not modern:
			# Mascot applies per-fragment Lambert lighting to byte-space colors.
			# The game dims its one light with depth (cy.c); ocean_model_light
			# carries that scale for the ambient and the directional term.
			code += "float brightness=clamp(clamp(source_ambient,0.0,1.0)*ocean_model_light.x+clamp(source_intensity,0.0,4.0)*ocean_model_light.y*max(dot(normalize(original_normal),-source_light),0.0),0.0,1.0);\n"
			code += "color.rgb=OUTPUT_IS_SRGB?color.rgb*brightness:to_linear(to_srgb(color.rgb)*brightness);\n"
		if sky_pass != 0:
			code += "if(OUTPUT_IS_SRGB){color.rgb=to_srgb(color.rgb);}\n"
		code += "ALBEDO=color.rgb; ROUGHNESS=surface_roughness; METALLIC=0.0; SPECULAR=surface_specular;\n"
		if modern and lit and blend == 0:
			code += "vec3 surface_normal=NORMAL;vec4 normal_detail="+("texture(normal_map,(surface_uv+vec2(0.5))/texture_size)" if resource!="" else "vec4(0.5,0.5,1.0,0.0)")+";\n"
			code += """
// Station paint should catch the local work lights, not acquire the blue
// sky's grazing-angle Fresnel reflection. Initialize the other material path
// too, because writing RADIANCE opts the whole shader into this override.
RADIANCE=vec4(0.0);
if(station_coating){
 RADIANCE=vec4(0.0,0.0,0.0,1.0);
	// Preserve imported paint and panels. Only warm, bright window texels
	// emit; pale bulkheads must still depend on the scene's actual lights.
	// The original's windows are those pale cream texels; the optional warm
	// look shifts their light to amber.
	vec3 hints=texture(surface_map,(UV+vec2(0.5))/texture_size).rgb;
	EMISSION=color.rgb*mix(vec3(1.0),vec3(1.0,0.83,0.56),ocean_station_warmth)*hints.b*2.2;
	ROUGHNESS=hints.g; SPECULAR=0.38; METALLIC=0.08;
}
if(hull_coating && !replacement_enabled){
	vec4 hints=texture(surface_map,(UV+vec2(0.5))/texture_size);
	// Station doors and some hull panels share these texels too, but are
	// painted panels, not glass.
	if(station_coating || painted_glass){hints.a=0.0;}
	// An engine's pane keeps the hull's own surface; only its glow is added.
	float pane_mask=hints.a;
	if(tail_lamp==2){hints.a=0.0;}
	ROUGHNESS=hints.g;
	// Clear glazing has a smooth reflection, without the painted hull's relief.
	vec3 glass_tint=vec3(0.006,0.012,0.017);
	ALBEDO=mix(ALBEDO,OUTPUT_IS_SRGB?to_srgb(glass_tint):glass_tint,hints.a*0.75);
	ROUGHNESS=mix(ROUGHNESS,0.16,hints.a);
	SPECULAR=mix(SPECULAR,0.5,hints.a);
	glazing=hints.a;
	if(tail_lamp>0){
		// A stern pane is a tail lamp (1): steady red behind the glass,
		// brightest in the middle of the frame; or an engine's dim glow (2).
		vec2 pane=(UV-vec2(54.5,103.5))/vec2(4.5);
		float inset=1.0-smoothstep(0.5,1.1,max(abs(pane.x),abs(pane.y)));
		vec3 tint=vec3(0.75,0.035,0.015);
		if(tail_lamp==2){
			// An engine: a soft round glow in the middle of the nozzle, not a
			// lit pane, breathing slowly between faint and dim blue.
			float phase=dot(material_position,vec3(0.35,0.25,0.3));
			tint=vec3(0.018,0.04,0.065)*(0.35+0.65*(0.5+0.5*sin(ocean_visual_time*1.4+phase)));
			inset=exp(-dot(pane,pane)*2.2)*1.4-0.3;
		}
		vec3 tail_radiance=tint*pane_mask*(0.3+0.7*inset);
		EMISSION+=OUTPUT_IS_SRGB?to_srgb(tail_radiance):tail_radiance;
	}
	else if(cabin_windows && headlight_lens==0){
		// Amber light sits inside the frame, with a dark recess around each
		// pane. A slight view shift separates it from the glass reflection.
		vec2 pane=(UV-vec2(54.5,103.5))/vec2(4.5);
		vec2 room=pane+vec2(VIEW.x,-VIEW.y)*0.18;
		vec2 source=(room-vec2(0.0,0.20))*vec2(1.05,0.8);
		float centre=exp(-dot(source,source));
		float edge=1.0-smoothstep(0.55,1.1,max(abs(pane.x),abs(pane.y)));
		float cabin_light=(0.035+0.965*centre*edge)*mix(0.45,1.0,smoothstep(0.0,0.7,dot(NORMAL,VIEW)));
		// cabin_windows.gd pulse(): the lamp outside the pane follows the same curve.
		float phase=dot(material_position,vec3(0.35,0.25,0.3));
		cabin_light*=0.7+0.3*(0.65*sin(ocean_visual_time*0.9+phase)+0.35*sin(ocean_visual_time*2.1+phase*1.6));
		vec3 interior_radiance=vec3(0.18,0.09,0.020)*hints.a*cabin_light;
		// Compatibility shades in sRGB; a linear constant would disappear
		// in its low-precision target before the tone mapper can expose it.
		EMISSION+=OUTPUT_IS_SRGB?to_srgb(interior_radiance):interior_radiance;
	}
	if(headlight_lens>0 && headlight_lens_enabled){
		vec2 pane=(UV-vec2(54.5,103.5))/vec2(4.5);
		float inset=1.0-smoothstep(0.65,1.1,max(abs(pane.x),abs(pane.y)));
		// Ino's work lamps use the separate framed grille below the glazing.
		// Illuminate only its dark openings, preserving bars, frame and plate.
		vec2 cover=(UV-vec2(54.5,119.5))/vec2(4.5);
		float cover_edge=1.0-smoothstep(0.8,1.12,max(abs(cover.x),abs(cover.y)));
		vec3 cover_texel=OUTPUT_IS_SRGB?color.rgb:to_srgb(color.rgb);
		float cover_mask=cover_edge*(1.0-smoothstep(0.05,0.17,max(cover_texel.r,max(cover_texel.g,cover_texel.b))));
		vec3 lamp_color=OUTPUT_IS_SRGB?to_linear(headlight_lens_color):headlight_lens_color;
		vec3 lens_radiance=lamp_color*(hints.a*(0.12+0.8*inset)+cover_mask*0.8);
		EMISSION+=OUTPUT_IS_SRGB?to_srgb(lens_radiance):lens_radiance;
	}
	// Tiny relief follows the imported panels through the deformed geometry.
	// Clamp the slope and fade it at distance to keep low-resolution art stable.
	float height=hints.r*(1.0-hints.a)*0.14*(1.0-smoothstep(80.0,500.0,length(VERTEX)));
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX),r1=cross(dy,NORMAL),r2=cross(NORMAL,dx);
	float det=dot(dx,r1);
	if(abs(det)>0.00000001){
		vec3 gradient=(dFdx(height)*r1+dFdy(height)*r2)/det;
		gradient*=min(1.0,0.16/max(0.00001,length(gradient)));
		NORMAL=normalize(NORMAL-gradient);
	}
}
if(!replacement_enabled && normal_detail.a>0.0){
	// OpenGL tangent normals use +Y toward the top of the atlas. The
	// imported UVs count downward; derive the frame from the posed surface
	// with V reversed so bones, hinges and mirrored UVs keep their lighting.
	vec2 normal_uv=vec2(surface_uv.x,-surface_uv.y);
	vec2 ux=dFdx(normal_uv),uy=dFdy(normal_uv);
	vec3 px=dFdx(VERTEX),py=dFdy(VERTEX);
	float uv_det=ux.x*uy.y-ux.y*uy.x;
	if(abs(uv_det)>0.00000001){
		vec3 base=normalize(surface_normal);
		vec3 tangent=(px*uy.y-py*ux.y)/uv_det;
		vec3 bitangent=(py*ux.x-px*uy.x)/uv_det;
		tangent-=base*dot(base,tangent);
		if(dot(tangent,tangent)>0.00000001){
			tangent=normalize(tangent);
			bitangent=normalize(cross(base,tangent))*sign(dot(cross(base,tangent),bitangent));
			vec3 detail=normal_detail.rgb*2.0-1.0;
			vec2 slope=detail.xy/max(0.1,detail.z)*normal_strength;
			slope*=1.0-smoothstep(80.0,500.0,length(VERTEX));
			// Stay inside the station shader's bounded-normal light rejection.
			slope*=min(1.0,0.16/max(0.00001,length(slope)));
			NORMAL=normalize(mix(NORMAL,normalize(base+tangent*slope.x+bitangent*slope.y),normal_detail.a));
		}
	}
}
if(bioluminescence>0.0){
	// The imported jelly's pale markings provide the luminous tissue mask.
	// A slow pulse follows the existing luminous tissue, preserving the art.
	float tissue=smoothstep(0.12,0.55,max(color.r,max(color.g,color.b)));
	float pulse=0.86+0.14*sin(ocean_visual_time*1.15+material_position.y*0.16);
	EMISSION+=color.rgb*vec3(0.32,0.8,1.0)*tissue*bioluminescence*pulse;
}
if(replacement_enabled){
	vec3 w=pow(abs(normalize(material_normal)),vec3(4.0)); w/=max(0.001,w.x+w.y+w.z);
	vec3 p=material_position*replacement_scale;
	vec3 t=texture(replacement_albedo,p.yz).rgb*w.x+texture(replacement_albedo,p.xz).rgb*w.y+texture(replacement_albedo,p.xy).rgb*w.z;
	float panel=replacement_panels?step(0.04,fract(p.x*0.4))*step(0.025,fract(p.z*0.25)):1.0;
	ALBEDO=t*replacement_tint.rgb*(0.68+panel*0.32); ROUGHNESS=replacement_roughness; METALLIC=replacement_metallic;
	float seam=step(0.94,fract(p.y*0.7))*step(0.64,fract(p.x*0.5)); EMISSION=vec3(0.12,0.42,0.38)*seam*replacement_metallic*float(replacement_panels);
	// The sampled new albedo supplies a shallow surface gradient. Work in the
	// deformed geometric frame so the relief follows animated and sheared parts.
	if(replacement_relief>0.0){
		float height=dot(t,vec3(0.333333))*replacement_relief;
		vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX),r1=cross(dy,NORMAL),r2=cross(NORMAL,dx);
		float det=dot(dx,r1);
		if(abs(det)>0.00000001){
			vec3 gradient=(dFdx(height)*r1+dFdy(height)*r2)/det;
			gradient*=min(1.0,0.45/max(0.00001,length(gradient)));
			NORMAL=normalize(NORMAL-gradient);
		}
	}
}
"""
		if modern and lit and blend == 0:
			code += "float facing=max(normalize(water_normal).y,0.0); float sunlit=clamp(source_intensity/2.0,0.0,1.0); if(facing>0.0001 && sunlit>0.0 && ocean_strength>0.0){float light_net=caustic(water_position.xz*0.13+vec2(TIME*0.014,0.0)); ALBEDO*=1.0+light_net*facing*sunlit*ocean_strength*0.65;} ROUGHNESS=clamp(ROUGHNESS+(sin(water_position.x*29.0)*sin(water_position.z*31.0))*0.045*ocean_strength,0.0,1.0);\n"
		if modern and lit and blend == 0:
			code += """
if(replacement_enabled && biology_enabled){
	float height=clamp((material_position.y-biology_height.x)/max(0.01,biology_height.y-biology_height.x),0.0,1.0);
	vec3 pigment=mix(biology_ventral.rgb,biology_dorsal.rgb,smoothstep(0.18,0.7,height));
	ALBEDO*=pigment/max(replacement_tint.rgb,vec3(0.001));
	if(biology_eye_left.w>0.0 && biology_eye_right.w>0.0){
		float eye=min(length(material_position-biology_eye_left.xyz)/biology_eye_left.w,length(material_position-biology_eye_right.xyz)/biology_eye_right.w);
		float border=1.0-smoothstep(0.85,1.05,eye);
		float pupil=1.0-smoothstep(0.38,0.6,eye);
		vec3 iris=mix(vec3(0.24,0.19,0.095),vec3(0.006,0.011,0.018),pupil);
		ALBEDO=mix(ALBEDO,iris,border); ROUGHNESS=mix(ROUGHNESS,0.08,border); SPECULAR=mix(SPECULAR,0.65,border);
	}
}
"""
		if modern and lit and blend == 0:
			code += """
if(replacement_enabled && architecture_enabled){
	// New modular observation strips. Coordinates stay attached to each part.
	vec3 facing=abs(normalize(architecture_normal));
	vec2 wall=facing.x>facing.z?architecture_position.zy:architecture_position.xy;
	vec2 grid=wall/vec2(12.0,8.0),cell=floor(grid),f=fract(grid);
	vec2 aa=max(fwidth(grid)*1.3,vec2(0.001));
	float horizontal=smoothstep(0.18-aa.x,0.18+aa.x,f.x)*(1.0-smoothstep(0.80-aa.x,0.80+aa.x,f.x));
	float vertical=smoothstep(0.43-aa.y,0.43+aa.y,f.y)*(1.0-smoothstep(0.61-aa.y,0.61+aa.y,f.y));
	float window=horizontal*vertical*(1.0-smoothstep(0.15,0.45,facing.y));
	float occupied=step(0.28,fract(sin(dot(cell,vec2(12.9898,78.233)))*43758.5453));
	ALBEDO=mix(ALBEDO,vec3(0.018,0.035,0.042),window);
	ROUGHNESS=mix(ROUGHNESS,0.22,window); METALLIC=mix(METALLIC,0.05,window);
	EMISSION+=mix(vec3(0.45,0.43,0.36),vec3(0.75,0.36,0.12),ocean_station_warmth)*window*occupied;
}
"""
		if modern and blend == 4:
			# Only a source additive surface receives bloom; no guessed light masks.
			code += "ALBEDO=color.rgb*effect_glow;\n" if not lit else "ALBEDO=vec3(0.0); EMISSION=color.rgb*effect_glow;\n"
		if modern and lit and blend == 2:
			# Algae are half transparent. Lit by the blue water light and the
			# headlights, a golden one read lime; most of an alga's colour is its
			# own pigment instead, at the classic light's brightness, which
			# scales and never tints, so each keeps its hue in any water.
			code += "if(alga_pigment>0.0){float pigment_light=clamp(clamp(source_ambient,0.0,1.0)*ocean_model_light.x+clamp(source_intensity,0.0,4.0)*ocean_model_light.y*max(dot(normalize(original_normal),-source_light),0.0),0.0,1.0);EMISSION+=ALBEDO*alga_pigment*pigment_light;ALBEDO*=1.0-alga_pigment;}\n"
		if sky_pass == 0:
			if blend == 2:
				# A half-blended alga over the cyan headlight glow or blue water
				# turns green, so an alga's pigment also covers more of it.
				code += "ALPHA=0.5+0.5*alga_pigment;\n" if modern and lit else "ALPHA=0.5;\n"
			elif blend == 4 or blend == 6:
				code += "ALPHA=1.0;\n"
		if modern and lit and blend == 0 and sky_pass == 0:
			# Calibrated materials: the phone-era paint is very dark (median
			# linear albedo about 0.08), so lights barely bounce off it. Lift it
			# toward plausible paint, give station panels and hulls a smoother
			# metallic finish for screen-space reflections; glazing keeps its own.
			code += "if(ocean_material_response>0.5){vec3 paint=OUTPUT_IS_SRGB?to_linear(ALBEDO):ALBEDO;paint=vec3(1.0)-pow(vec3(1.0)-clamp(paint,0.0,1.0),vec3(2.5));ALBEDO=OUTPUT_IS_SRGB?to_srgb(paint):paint;if(station_coating){ROUGHNESS*=0.75;METALLIC=0.25;}else if(hull_coating&&!replacement_enabled){METALLIC=0.3*(1.0-glazing);ROUGHNESS*=0.8;}}\n"
		if sky_pass==0 and blend in [4,6]:
			# Add/subtract surfaces must attenuate toward zero. Their fog-disabled
			# blend path ignores FOG; otherwise distant effects keep full brightness.
			code += "float transmission=exp(-length(VERTEX)*max(distance_haze,0.0));ALBEDO*=transmission;EMISSION*=transmission;\n"
		elif sky_pass==0:
			# The water haze is folded into the surface itself rather than written
			# to FOG. A shader that writes FOG is excluded from the volumetric fog
			# the scene renders in front of it, so a hull or a station module two
			# kilometres off stood as a black cut-out in the lit water ahead of the
			# submarine: the water glowed, the thing in it did not. Attenuating the
			# surface and adding the scattered radiance as emission is the same
			# blend, and leaves the volumetric fog to fall on it like everything else.
			# Near station haze still absorbs light without lifting shadows into
			# blue, so the scattered radiance is held back over docking distances;
			# it has to be the full water colour by a kilometre, well before the
			# haze is opaque, or a station one to two kilometres off is a dark box
			# against brighter water at the very range where the whole structure
			# is in view.
			# Compatibility has no volumetric fog, and its sky feeds the same water
			# through the fog input, so there the haze stays on FOG, whose colour
			# handling matches that sky's; an unwritten FOG there would be black.
			code += "vec4 haze=vec4(0.0);if(distance_haze>0.0){float fog_distance=length(VERTEX);float scatter=station_coating?smoothstep(250.0,900.0,fog_distance):1.0;haze.a=1.0-exp(-max(fog_distance,0.0)*distance_haze*ocean_haze_gain);if(scatter>0.0){vec3 ray=normalize((INV_VIEW_MATRIX*vec4(VERTEX,0.0)).xyz);haze.rgb=ocean_radiance(ray)*scatter;}}\n"
			code += "#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\nFOG=haze;\n#else\n"
			if lit and modern:
				code += "ALBEDO*=1.0-haze.a;SPECULAR*=1.0-haze.a;EMISSION=EMISSION*(1.0-haze.a)+haze.rgb*haze.a;\n"
			else:
				code += "ALBEDO=mix(ALBEDO,haze.rgb,haze.a);\n"
			code += "#endif\n"
		else:
			code += "FOG=vec4(0.0);\n"
		code += "}\n"
		var shader := Shader.new()
		shader.code = "#define SURFACE_CUTOUT\n"+code
		shaders[key] = shader
		if station_surface and not alpha:
			var opaque := Shader.new();opaque.code=code
			opaque_station_shaders[key]=opaque
			# Mobile and Compatibility have no automatic opaque depth prepass.
			# The same vertex stage gives the inexpensive pass identical depth.
			var depth := Shader.new()
			var vertex_code: String=code.substr(0,code.find("void fragment()"))
			vertex_code=vertex_code.replace("render_mode %s;"%", ".join(modes),"render_mode unshaded, cull_disabled;")
			depth.code=vertex_code+"void fragment(){ALBEDO=vec3(0.0);}";station_depth_shaders[key]=depth
	var mat := ShaderMaterial.new()
	mat.shader = shaders[key]
	if opaque_station_shaders.has(key):mat.set_meta("opaque_shader",opaque_station_shaders[key]);mat.set_meta("station_depth_shader",station_depth_shaders[key])
	mat.set_shader_parameter("hinge_bend",0.0)
	mat.set_shader_parameter("hinge_axis",1)
	if resource != "":
		var tex := texture(resource,alpha)
		mat.set_shader_parameter("albedo",tex)
		if pixelated:mat.set_shader_parameter("albedo_filtered",tex)
		mat.set_shader_parameter("texture_size",texture_size(resource,alpha))
		if modern and lit and blend==0:
			mat.set_shader_parameter("surface_map",surface_map(resource))
			mat.set_shader_parameter("normal_map",normal_map(resource))
	return mat
