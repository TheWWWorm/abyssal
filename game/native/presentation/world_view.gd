extends Node3D
const FrameProfile = preload("res://native/presentation/frame_profile.gd")
const EngineLanguage = preload("res://native/presentation/engine_language.gd")
const Headlights = preload("res://native/presentation/headlight_options.gd")
const SpecialActor = preload("res://native/simulation/special_actor.gd")
const DRAW_DISTANCE := 10000.0
const DETAIL_DISTANCE := 2200.0
const DETAIL_RELEASE_DISTANCE := 2600.0
const STREAM_RELEASE_DISTANCE := 10500.0
const GATE_EFFECT_BOOST := 2.6
const STREAM_FADE_SECONDS := 1.2
const RETIRED_GATE_HOLD_SECONDS := 3.0
const RETIRED_GATE_FADE_SECONDS := 1.2
## A creature set down anew comes in out of the haze over this long.
const CREATURE_FADE_SECONDS := 2.5

static func far_visibility(distance: float) -> float:
	return 1.0-smoothstep(7000.0,9600.0,distance)

const Model = preload("res://native/presentation/model.gd")
const StationShadow = preload("res://native/presentation/station_shadow.gd")
const StationSeparation = preload("res://native/presentation/station_separation.gd")
const StationGlow = preload("res://native/presentation/station_glow.gd")
const GraphicsQuality = preload("res://native/presentation/graphics_quality.gd")
const Abyss = preload("res://native/presentation/abyss.gd")
const Library = preload("res://scripts/model_library.gd")
var world
var content
var camera: Camera3D
const COCKPIT := 4
const CAMERA_NAMES := ["Chase","Front","Starboard","Port","Cockpit"]
static func camera_names() -> Array:
	"""CAMERA_NAMES in the engine's language."""
	return [EngineLanguage.translate("Chase"),EngineLanguage.translate("Front"),EngineLanguage.translate("Starboard"),EngineLanguage.translate("Port"),EngineLanguage.translate("Cockpit")]
var camera_mode := 0
var interior: Node3D
const CockpitLayout = preload("res://native/presentation/cockpit_layout.gd")
func in_cockpit() -> bool:
	return camera_mode==COCKPIT and world!=null and world.session.ship.id>=0 and world.session.ship.id<CockpitLayout.EYES.size() and not world.session.docked \
		and world.region!=null and world.region.player.health.hull>0 and not world.region.cinematic() \
		and world.region.cinematic_camera.is_empty() and not cinematic_override and not gate_preview \
		and transit_progress<0 and departure_progress<0

func forward_view() -> bool:
	return camera_mode==0 or in_cockpit()
var boost_fov := true
const CRUISE_FOV := 65.0
const BOOST_FOV := 90.0
## A thumb can hold yaw and pitch together long enough to accumulate a large
## simulation roll. Keep the touch chase view level during ordinary steering;
## the hull still banks and the actual flight pose is unchanged.
var stabilize_touch_horizon := false
var previous_camera_mode := -1
# Free look: the chase camera swung around the hull by the mouse while a
# modifier is held (yaw, pitch in radians), easing back when it is released.
var look_offset := Vector2.ZERO
var look_held := false
var library := Library.new()
var pack := preload("res://native/presentation/material_pack.gd").new()
var objects: Dictionary = {}
var station_nodes: Array = []
var gate_nodes: Array = []
var registry: Dictionary = {}
var modern_graphics := true
var revision := -1
var rendered_map_scale := 0
var rendered_station := -1
var rendered_anchor := Vector3.ZERO
var rendered_modern := true
var rendered_pack := false
var neighbors: Dictionary = {}
var neighbor_clock := 0.0
## The station being built or promoted, a few modules a frame: whole stations
## took up to 40 ms of a single frame on a phone.
var pending_station := {}
const STREAM_BUDGET_USEC := 2000
## The title's backdrop close to the station, for the graphics measurement.
var backdrop_close := false
var player_model
## The depth-limit barriers, after bb's two limiter panels (models 9993 and
## 9997) that ride with the submarine at its shallowest and deepest safe
## depth: here a drawn, hatched panel that fades in over the last stretch
## before each limit. Off unless asked for; the instruments show the limits.
var depth_limits := true
var depth_limits_always := false
var limit_nodes: Array = []
## pfeil (bb): past a depth limit, an arrow 42 m ahead of the camera, on
## the view's axis, points the way back, drawn over everything. The original
## shows it only more than 200 past the limit and aims it at the limit's
## panel under the hull; here it stays until the hull is back inside, where
## the water stops doing damage, and points straight up or down, so it cannot
## turn about as the camera, ahead of and above the hull, passes the limit
## first. Drawn rather than imported, like the panels: the phone's is a dim
## grey patch added to near-black water, and would vanish in the headlight
## glow. Same size and four-finned head, in the colour of that limit's panel.
const ARROW_REACH := 42.0
var limit_arrow: Node3D
## The panel's half width: a patch about the hull's size, over or under it,
## which is all of the limit that matters, rather than a sheet across the view.
const LIMIT_EXTENT := 16.0
## Metres of water, in the view's units, over which the panel fades in.
## A hundred and twenty metres gives four times the former warning distance,
## leaving time to turn away before radiation or pressure begins to bite.
const LIMIT_FADE := 120.0
## Always on: the panels keep this much of their strength at any distance,
## even beyond the near-limit warning range.
const LIMIT_ALWAYS := .55
const LIMIT_ALWAYS_FADE := 30.0
## Keep near-limit absorption on the same fourfold reach as its fade. Merely
## extending the fade leaves the earlier warning hidden by the old haze.
const LIMIT_HAZE := .004
## Radiation waits above the shallow limit, pressure below the deep one.
const LIMIT_TINTS := [Color(1.0,0.82,0.25),Color(0.3,0.62,1.0)]
var banking := preload("res://native/simulation/ship_transform.gd").new()
var gate_preview := false
## A shot scripted from outside the view: its transform, and how far it has
## already given way to the ordinary camera (0 all its own, 1 all the chase's).
var cinematic_override := false
var cinematic_transform := Transform3D.IDENTITY
var cinematic_blend := 0.0
var departure_hangar
var departure_frame := Transform3D.IDENTITY
var departure_progress := -1.0
## The STREAM passage, framed from outside the submarine. Negative when no
## crossing is under way. Driven by how far the submarine has actually
## travelled rather than by a clock, so it cannot run ahead of the dive.
var transit_progress := -1.0
var transit_frame := Transform3D.IDENTITY
var transit_side := 1.0
## True once the submarine is on the far side, where the shot has to sit much
## closer to the aperture to keep it and the emerging hull in the same frame.
var transit_emerging := false
var departure_start := Vector3.ZERO
var departure_end := Vector3.ZERO
var portal_materials: Array=[]
var dock_orbit := .65
## The title menu's backdrop: the station circled as the phone game's ck path does.
var menu_backdrop := false
var previous_time := 0
var previous_particle_fraction := 0.0
var combat := preload("res://native/presentation/combat_effects.gd").new()
## An offscreen viewport that draws every model and effect surface once, so
## their shaders are compiled while the scene is being built rather than the
## first time each one swims into view. See bake_shaders().
var oven: SubViewport
var oven_frames := 0
func _ready() -> void:
	combat.owner_view=self; add_child(combat)
	library.shadow_budgeted=true
func configure(owner_world, owner_content, eye: Camera3D) -> void:
	world=owner_world; world.render_interpolation_enabled=true; content=owner_content; camera=eye; library.root=content.root; library.ocean_strength=0.12; library.effect_glow=0.65
	pack.enabled=false
	for record in content.registry: registry[int(record.id)]=record
	preload("res://native/presentation/replacement_geometry.gd").prefetch()
func model(id: int, frame_ms: int=32, parent: Node=null, full_detail: bool=true):
	if not registry.has(id): return null
	var visual := Model.new(); visual.library=library; visual.pack=pack;visual.use_replacement_geometry=full_detail; (self if parent==null else parent).add_child(visual); configure_model(visual,id,frame_ms)
	return visual
func configure_model(visual, id: int, frame_ms: int) -> void:
	if pack.enabled and preload("res://native/presentation/replacement_geometry.gd").entry_for(id).get("assembled_creature",false) and registry.has(id+1):
		visual.companion_resource=registry[id+1].model
	visual.modern_graphics=modern_graphics
	visual.set_headlight_lenses(modern_graphics and Headlights.casts_light(library.headlight_mode))
	visual.configure(content.root,registry[id],frame_ms)
func release_object(entry: Dictionary) -> void:
	entry.visual.queue_free()
	if entry.secondary!=null: entry.secondary.queue_free()
func set_station_smoothing(value: bool) -> void:
	if library.station_smoothing==value:return
	library.station_smoothing=value
	refresh_station_filtering(self)

func set_ship_smoothing(value: bool) -> void:
	if library.ship_smoothing==value:return
	library.ship_smoothing=value
	refresh_ship_filtering(self)

func refresh_ship_filtering(parent: Node) -> void:
	for child in parent.get_children():
		if child is Model:child.refresh_ship_filtering()
		else:refresh_ship_filtering(child)

func refresh_station_filtering(parent: Node) -> void:
	for child in parent.get_children():
		if child is Model:child.refresh_station_filtering()
		else:refresh_station_filtering(child)

func set_atmosphere(choices: Dictionary) -> void:
	var cabins: bool=choices.get("cabin_lights",true)
	var living: bool=choices.get("bioluminescence",true)
	var blue: bool=choices.get("blue_headlights",false)
	if library.cabin_lights!=cabins or library.bioluminescence!=living or library.blue_headlights!=blue:
		library.cabin_lights=cabins;library.bioluminescence=living;library.blue_headlights=blue
		refresh_atmosphere(self)
		for entry in actor_beams:
			if not is_instance_valid(entry.lamp) or not is_instance_valid(entry.beam):continue
			var tint: Color=preload("res://native/presentation/headlight_rig.gd").display_tint(entry.tint,blue)
			entry.lamp.light_color=tint;entry.beam.material_override.set_shader_parameter("tint",tint)
	combat.set_aftermath(bool(choices.get("explosion_aftermath",true)))
	combat.set_engine_trails(bool(choices.get("engine_trails",true)))

func refresh_atmosphere(parent: Node) -> void:
	for child in parent.get_children():
		if child is Model:child.refresh()
		else:refresh_atmosphere(child)

signal preparation_progress(done: int, total: int)
var rebuilding := false
func rebuild() -> void:
	rebuilding=true
	clear_player_clip()
	shadow_clock=SHADOW_INTERVAL
	var keep_scene: bool=revision>=0 and rendered_modern==modern_graphics and rendered_pack==pack.enabled and rendered_map_scale==world.map_scale()
	var keep_player: bool=keep_scene and player_model!=null and int(player_model.record.id)==world.session.ship.id
	combat.reset(keep_player and not world.session.docked)
	previous_particle_fraction=world.accumulator
	if keep_scene:
		var shift: Vector3=rendered_anchor-world.geography.anchor
		if not pending_station.is_empty():
			# Entering the station still being streamed: complete it first.
			if pending_station.id==world.session.station_id:advance_pending_station()
			elif not neighbors.has(pending_station.id):pending_station.root.position+=shift
		for entry in neighbors.values():entry.root.position+=shift
		if rendered_station!=world.session.station_id:
			# Keep both the old station and its gate at their world positions.
			# Region entry changes the active gate, but a portal already in view
			# must not vanish and reappear on the other side of the station.
			var old_root:=Node3D.new();add_child(old_root);old_root.position=shift
			for node in station_nodes:node.reparent(old_root,false)
			var separate: bool=gate_nodes.filter(func(node):return node.visible).size()>1
			for slot in gate_nodes.size():
				var node=gate_nodes[slot]
				if node.visible:
					node.reparent(old_root,false);node.set_meta("neighbor_gate",rendered_station)
					node.set_meta("gate_title","S.T.R.E.A.M. "+("OUT" if slot==0 else "IN") if separate else "S.T.R.E.A.M.")
					node.clock.frame=0;node.refresh()
					if node.has_meta("gate_surface"):
						node.get_meta("gate_surface").set_shader_parameter("opening",0.0)
						node.get_meta("gate_light").light_energy=0.0
				else:node.queue_free()
			gate_nodes=[]
			neighbors[rendered_station]={"root":old_root,"detail":true,"age":STREAM_FADE_SECONDS,"gate_age":0.0}
			station_nodes=[]
			if neighbors.has(world.session.station_id):
				var incoming: Dictionary=neighbors[world.session.station_id]
				for node in incoming.root.get_children():
					if not node is Model:continue
					if int(node.record.id)==15:node.queue_free();continue
					node.reparent(self,false);node.set_stream_visibility(1.0);station_nodes.append(node)
					node.set_full_detail(true)
					if not incoming.detail:
						add_station_collision(node);add_station_lights(node)
				incoming.root.queue_free();neighbors.erase(world.session.station_id)
	else:
		if not pending_station.is_empty():pending_station.root.queue_free();pending_station={}
		for entry in neighbors.values(): entry.root.queue_free()
		neighbors={}
		for node in station_nodes: node.queue_free()
		station_nodes=[]
	for node in gate_nodes: node.queue_free()
	gate_nodes=[]
	for entry in objects.values(): release_object(entry)
	objects={}
	if not keep_player:
		if player_model!=null: player_model.queue_free()
		player_model=model(world.session.ship.id)
		if player_model!=null: player_occluder=add_beam_occluder(player_model)
	for node in limit_nodes: node.queue_free()
	limit_nodes=[]
	for i in 2:
		var panel := MeshInstance3D.new();var plane := PlaneMesh.new()
		plane.size=Vector2.ONE*LIMIT_EXTENT*2;panel.mesh=plane
		var surface := ShaderMaterial.new();surface.shader=preload("res://native/presentation/depth_limit.gdshader")
		surface.set_shader_parameter("half_extent",LIMIT_EXTENT);surface.set_shader_parameter("tint",LIMIT_TINTS[i]);panel.material_override=surface
		panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;panel.visible=false
		add_child(panel);limit_nodes.append(panel)
	if not is_instance_valid(limit_arrow): limit_arrow=build_limit_arrow()
	if player_model!=null: player_model.apply_range(Model.ship_animation_range(world.session.ship.id,int(world.session.ship.upgraded)))
	var parts: Array=[] if not station_nodes.is_empty() else world.region.station.parts
	var prepared:=0;var frame_started:=Time.get_ticks_usec()
	var separation:=StationSeparation.new()
	for part in parts:
		var visual=model(int(part.model_id),part.frame_ms)
		if visual==null: continue
		var pose=preload("res://native/simulation/ship_transform.gd").new(); pose.math.sine_table=world.region.sine; pose.origin=part.origin; pose.set_euler(0,part.yaw,0)
		visual.transform=Model.station_transform(pose.godot_transform())
		# Drawn a fraction smaller, so overlapping modules share no plane.
		visual.transform=separation.place(visual.source,visual.transform);visual.set_meta("station_shift",separation.shifts[-1])
		visual.configure_station(part)
		if modern_graphics:StationGlow.attach(visual)
		station_nodes.append(visual)
		add_station_collision(visual)
		if int(part.model_id)>=3300: add_station_lights(visual)
		prepared+=1
		if menu_backdrop and (prepared%4==0 or Time.get_ticks_usec()-frame_started>=6000):
			preparation_progress.emit(prepared,parts.size())
			await get_tree().process_frame
			frame_started=Time.get_ticks_usec()
	for i in 2:
		var visual=model(15)
		if visual==null: continue
		var pose=preload("res://native/simulation/ship_transform.gd").new(); pose.math.sine_table=world.region.sine
		pose.origin=world.region.gates[i]; pose.set_euler(0,world.region.gate_yaw(i),0)
		visual.transform=pose.godot_transform(); gate_nodes.append(visual)
		visual.set_meta("gate_rest",visual.transform);visual.set_meta("gate_roll",0.0)
		build_gate_field(visual)
		visual.visible=world.region.gate_index(i)==i
	previous_time=world.region.elapsed_ms
	rendered_station=world.session.station_id;rendered_anchor=world.geography.anchor
	rendered_modern=modern_graphics;rendered_pack=pack.enabled
	rendered_map_scale=world.map_scale()
	revision=world.revision
	# A menu needs only its station. Baking the entire catalogue five times
	# here blocks first-run dialogs and can exhaust a mobile browser's memory.
	if not keep_scene and not menu_backdrop: bake_shaders()
	rebuilding=false

## Room between the oven's lighting groups: wider than the largest station
## module, so no light reaches the next group.
const OVEN_SPACING := 400.0
func bake_shaders() -> void:
	"""Every material variant the imported content can produce is compiled the
	first time something wearing it is drawn, and on a fresh install that is a
	stall of a tenth of a second to a second, paid mid-flight whenever a new
	kind of creature, shot or station module first turns up in view: it is the
	lag reported while looking around. Drawing the whole catalogue once, into a
	viewport nobody sees, moves all of that to the moment the scene is built.
	The lighting mode chooses the variants, so a mode change bakes again."""
	if oven!=null: oven.queue_free()
	# Mobile glow needs enough mip levels even in the hidden compilation view.
	oven=SubViewport.new();oven.size=Vector2i(128,128);oven.own_world_3d=true
	oven.render_target_update_mode=SubViewport.UPDATE_ALWAYS;oven.positional_shadow_atlas_size=256
	add_child(oven)
	var eye := Camera3D.new();oven.add_child(eye);eye.current=true;eye.fov=90;eye.far=6000;eye.position=Vector3(0,0,OVEN_SPACING*3.2)
	var surroundings := WorldEnvironment.new();surroundings.environment=get_viewport().find_world_3d().environment;oven.add_child(surroundings)
	var sun := DirectionalLight3D.new();sun.shadow_enabled=library.shadow_level>0;oven.add_child(sun)
	# The Compatibility renderer compiles each material again for the lights
	# on it: with or without unshadowed point lights and spotlights in its
	# main pass, and a pass of its own per shadowed light. Flight meets every
	# combination - a station's unshadowed lamps, the few nearest ones
	# shadowed, the headlights, open water with none - so the catalogue is
	# drawn once under each, side by side, out of each other's reach.
	var groups := [[false,false,false],[true,false,false],[false,true,false],[true,true,false],[true,true,true]]
	for g in groups.size():
		var centre := Vector3((g-(groups.size()-1)*.5)*OVEN_SPACING,0,0)
		var group := Node3D.new();group.position=centre;oven.add_child(group)
		if groups[g][0]:
			var lamp := OmniLight3D.new();lamp.shadow_enabled=groups[g][2];lamp.omni_range=OVEN_SPACING*.45;lamp.position=Vector3(0,40,60);group.add_child(lamp)
		if groups[g][1]:
			var spot := SpotLight3D.new();spot.shadow_enabled=groups[g][2];spot.spot_range=OVEN_SPACING*.45;spot.spot_angle=60;spot.position=Vector3(0,0,120);group.add_child(spot)
		for record in content.registry: model(int(record.id),32,group,false)
	# The effect surfaces: shot trails and bursts, bubbles, the gate aperture,
	# lamp halos, the hull wake and the water's refraction are drawn from pools
	# that stay empty until the first shot or the first station, and would
	# compile then.
	var tube := CylinderMesh.new();tube.radial_segments=6;tube.rings=1
	var cone := CylinderMesh.new();cone.top_radius=0;cone.radial_segments=6;cone.rings=1
	for entry in [[tube,"combat_line"],[QuadMesh.new(),"combat_sprite"],[QuadMesh.new(),"bubble"],[QuadMesh.new(),"gate_field"],[QuadMesh.new(),"vessel_wake"],[QuadMesh.new(),"particulate"],[QuadMesh.new(),"distortion"],[cone,"headlight_beam"]]:
		var surface := MeshInstance3D.new();surface.mesh=entry[0]
		var material := ShaderMaterial.new();material.shader=load("res://native/presentation/%s.gdshader"%entry[1]);surface.material_override=material
		surface.custom_aabb=AABB(Vector3.ONE*-50,Vector3.ONE*100);oven.add_child(surface)
	var instanced := MultiMeshInstance3D.new();var pool := MultiMesh.new();pool.transform_format=MultiMesh.TRANSFORM_3D;pool.use_colors=true;pool.use_custom_data=true
	var quad := QuadMesh.new();var sprite := ShaderMaterial.new();sprite.shader=preload("res://native/presentation/combat_sprite.gdshader");quad.material=sprite;pool.mesh=quad
	pool.instance_count=1;instanced.multimesh=pool;instanced.custom_aabb=AABB(Vector3.ONE*-50,Vector3.ONE*100);oven.add_child(instanced)
	oven_frames=3

static func touch_chase_basis(ship_basis: Basis) -> Basis:
	var ship := ship_basis.orthonormalized()
	var aft := ship.z.normalized()
	var upright := Vector3.UP-aft*Vector3.UP.dot(aft)
	if upright.length_squared()<0.0001:return ship
	var up := upright.normalized()
	var right := up.cross(aft).normalized()
	var level := Basis(right,aft.cross(right),aft)
	# World-up has no useful projection at the poles. Give the ship frame back
	# smoothly before a vertical loop can reverse the projected up direction.
	var amount := 1.0-smoothstep(0.65,0.90,absf(aft.y))
	return ship.slerp(level,amount).orthonormalized()

static func gate_idle_transform(rest: Transform3D, units: float) -> Transform3D:
	# The JAR's gate spins around source +Z. Source-to-Godot conjugation turns
	# that into local -Z; the triangle's normal stays on its resting axis.
	return Transform3D(rest.basis*Basis(Vector3.FORWARD,units*TAU/4096.0),rest.origin)

func _process(delta: float) -> void:
	var since := FrameProfile.begin()
	view_frame(delta)
	FrameProfile.add("World view",since)

func view_frame(delta: float) -> void:
	if rebuilding:return
	if oven!=null:
		oven_frames-=1
		if oven_frames<=0: oven.queue_free();oven=null
	if world==null or world.region==null: return
	preload("res://native/presentation/replacement_geometry.gd").collect_ready()
	if revision!=world.revision: rebuild()
	if rebuilding:return
	var region=world.region
	var boosting: bool=boost_fov and region.player.boost_active and region.player.health.hull>0 and not world.session.docked and not region.cinematic() and transit_progress<0
	var inside := in_cockpit()
	var framed: float=preload("res://native/presentation/display_settings.gd").framed_fov(89.0 if inside else (BOOST_FOV if boosting else CRUISE_FOV),camera.get_viewport().get_visible_rect().size)
	camera.fov=lerpf(camera.fov,framed,1-exp(-delta*(7.0 if boosting else 4.0)))
	neighbor_clock+=delta
	shade_actor_beams()
	var ms: int = maxi(0,region.elapsed_ms-previous_time)
	previous_time=region.elapsed_ms
	camera.h_offset=0
	# A hull that has exploded is gone; its debris is the explosion's own.
	if player_model!=null: player_model.visible=not inside and not world.session.docked and region.player.health.hull>0
	var player_pose: Transform3D = world.render_pose(region.player)
	if player_model!=null:
		# Brief steering bank is cosmetic; the camera uses the simulation attitude.
		banking.math.sine_table=region.sine; banking.set_euler(0,0,roundi(lerpf(world.previous_render_bank,region.player.visual_bank,clampf(world.accumulator/world.STEP_MS,0,1))))
		player_model.transform=player_pose*banking.godot_transform()
		animate_model(player_model,delta,region.player.throttle/100.0)
	place_depth_limits(player_pose.origin)
	var hull_size: Vector3=player_model.solid_bounds().size if player_model!=null else Vector3(24,10,30)
	var camera_scale: float=clampf(hull_size.x/24.0,.48,1.25)
	# Tall fins and long tails also need room below the centred firing point.
	if camera_mode==0:camera_scale=maxf(camera_scale,maxf(hull_size.y/10.0,hull_size.z/30.0))
	var camera_frame := player_pose
	if camera_mode==0:
		camera_frame.basis=touch_chase_basis(player_pose.basis) if stabilize_touch_horizon else player_pose.basis.orthonormalized()
		if player_model!=null:camera_frame.origin=player_model.global_transform*player_model.solid_bounds().get_center()
	if not look_held: look_offset=look_offset.lerp(Vector2.ZERO,1-exp(-delta*7))
	if look_offset.length_squared()>1e-6:
		camera_frame.basis=camera_frame.basis*Basis(Vector3.UP,look_offset.x)*Basis(Vector3.RIGHT,look_offset.y)
	# A lower chase eye keeps the hull clear of the bottom HUD while looking
	# along the firing line rather than down below the submarine.
	var mode := 0 if camera_mode==COCKPIT else camera_mode
	var desired: Vector3 = camera_frame*([Vector3(0,9,45),Vector3(0,3,-56),Vector3(60,5,0),Vector3(-60,5,0)][mode]*camera_scale)
	# Looking around turns the pilot's head without orbiting the hull.
	if interior!=null:interior.visible=inside
	if inside:
		var frame:=player_pose.orthonormalized().translated_local(CockpitLayout.EYES[world.session.ship.id])
		var seat:=Vector3.ZERO
		if interior!=null:
			frame.basis=frame.basis*Basis(Vector3.BACK,interior.heel)
			var fit: float=CockpitLayout.FIT[world.session.ship.id]
			interior.global_transform=frame.scaled_local(Vector3.ONE*fit)
			seat=interior.pilot_offset()
			camera_frame.basis=frame.basis*Basis(Vector3.BACK,-interior.heel*.38)*Basis(Vector3.UP,look_offset.x)*Basis(Vector3.RIGHT,look_offset.y)
		# Rotate around the neck. Turning to check a side console leans
		# the eye toward it, well clear of the seat and headrest.
		var shoulder:=smoothstep(1.05,2.4,absf(look_offset.x))
		desired=frame*(CockpitLayout.FIT[world.session.ship.id]*(seat+Vector3(-sin(look_offset.x)*.14-signf(look_offset.x)*shoulder*.19,sin(look_offset.y)*.055+shoulder*.115,shoulder*.047)))
		camera.near=.045
	elif previous_camera_mode==COCKPIT:camera.near=.5
	camera.global_position=desired
	# Centre the chase view on the hull's firing point. Looking below it made
	# a centred reticle aim downwards, and projecting that point moved it up.
	var sight: Vector3=player_pose.origin-camera_frame.basis.z.normalized()*RETICLE_RANGE if mode==0 else camera_frame*(Vector3(0,3 if mode==1 else 5,0)*camera_scale)
	camera.look_at(sight,camera_frame.basis.y.normalized())
	if not region.cinematic_camera.is_empty():
		camera.global_position=Library.point(region.cinematic_camera)
		var target: Vector3 = player_pose.origin
		match region.cinematic_target:
			"capsule": target=Library.point(region.enemies[-1].pose.origin)
			"station": target=Library.point(preload("res://native/simulation/fixed_math.gd").added(region.station.parts[0].origin,region.finale_station_offset))
			"friend0": target=Library.point(region.friends[0].pose.origin)
			"friend1": target=Library.point(region.friends[1].pose.origin)
		if camera.global_position.distance_squared_to(target)>0.01: camera.look_at(target,Vector3.UP)
	place_limit_arrow(player_pose.origin)
	for i in station_nodes.size():
		# With the move that keeps its faces clear of the modules it overlaps.
		var position: Vector3=Library.point(preload("res://native/simulation/fixed_math.gd").added(region.station.parts[i].origin,region.finale_station_offset))+station_nodes[i].get_meta("station_shift",Vector3.ZERO)
		# Avoid propagating a stationary pose through meshes, lights and bodies.
		if station_nodes[i].position!=position:station_nodes[i].position=position
		animate_model(station_nodes[i],delta,1.0)
	for i in gate_nodes.size():
		if not gate_nodes[i].visible:continue
		# at.a: a gate that is not open turns about its own axis, half a unit a
		# millisecond, a turn every eight seconds; it holds still while open.
		if world.gate_time[i]==0:
			var roll: float=fmod(float(gate_nodes[i].get_meta("gate_roll",0.0))+delta*512.0,4096.0)
			gate_nodes[i].set_meta("gate_roll",roll)
			var rest: Transform3D=gate_nodes[i].get_meta("gate_rest",gate_nodes[i].transform)
			gate_nodes[i].transform=gate_idle_transform(rest,roll)
		if gate_nodes[i].has_meta("gate_surface"):
			var distance: float=player_pose.origin.distance_to(gate_nodes[i].position)
			var opening := maxf(clampf(float(world.gate_frame(i))/20.0,0,1),clampf(1.0-distance/550.0,0,1)*.65)
			gate_nodes[i].get_meta("gate_surface").set_shader_parameter("opening",opening)
			gate_nodes[i].get_meta("gate_light").light_energy=opening*14.0
			gate_nodes[i].get_meta("gate_field_mesh").scale=Vector3.ONE*(1.0+opening*.45)
			place_gate_field(gate_nodes[i])
			# The gate carries the original's own effects: a flare at the aperture
			# and the trails that stream off the arms as they swing out. They are
			# drawn at the level the rest of the game's effects are toned to, which
			# leaves them invisible here, and the gate is the one place they are
			# the whole point. Set before the pose, and stepped, because a pose is
			# built once per key and cached under it.
			gate_nodes[i].effect_boost=snappedf(opening,.1)*GATE_EFFECT_BOOST
		gate_nodes[i].clock.frame=world.gate_frame(i); gate_nodes[i].refresh()
	for neighbor in neighbors.values():
		for node in neighbor.root.get_children():
			if not node is Model or not node.has_meta("neighbor_gate"):continue
			var roll: float=fmod(float(node.get_meta("gate_roll",0.0))+delta*512.0,4096.0)
			node.set_meta("gate_roll",roll)
			var rest: Transform3D=node.get_meta("gate_rest",node.transform)
			node.transform=gate_idle_transform(rest,roll)
			node.advance(ms)
	for neighbor in neighbors.values():
		neighbor.age=minf(STREAM_FADE_SECONDS,neighbor.age+delta)
		if neighbor.has("gate_age"):neighbor.gate_age+=delta
		for part in neighbor.root.get_children():
			if not part is Model:continue
			if part.has_meta("neighbor_gate"):
				# Keep the gate just crossed through the handoff, then retire it
				# once the new region owns transit. Otherwise visited stations can
				# leave a growing set of obsolete portals around the player.
				var remaining: float=1.0-smoothstep(RETIRED_GATE_HOLD_SECONDS,RETIRED_GATE_HOLD_SECONDS+RETIRED_GATE_FADE_SECONDS,neighbor.gate_age)
				part.set_stream_visibility(remaining)
				if remaining<=0.0:part.queue_free()
			else:part.set_stream_visibility(smoothstep(0.0,STREAM_FADE_SECONDS,neighbor.age))
		if not neighbor.detail:continue
		for part in neighbor.root.get_children():
			if part is Model:
				animate_model(part,delta,1.0)
				if ms>0:part.advance(ms)
	if world.session.docked: update_docked_camera(delta)
	elif gate_preview and not gate_nodes.is_empty():
		var gate: Node3D=gate_nodes[world.departure_gate]
		# Framed on the gate at rest: its idle roll is the arms', not the shot's.
		var frame: Transform3D=gate.get_meta("gate_rest",gate.global_transform)
		camera.global_position=frame*Vector3(35,18,194)
		camera.look_at(frame.origin,Vector3.UP)
	if departure_progress>=0:
		var chase:=camera.global_transform
		camera.global_position=player_model.global_position+departure_frame.basis*Vector3(35,12,48)
		camera.look_at(player_pose.origin,Vector3.UP)
		camera.global_transform=camera.global_transform.interpolate_with(chase,smoothstep(.65,1.0,departure_progress))
	if transit_progress>=0 and player_model!=null:
		# Stand off to the side of the aperture so the submarine is seen entering
		# it, then hand the frame back to the ordinary chase once it is through.
		var following:=camera.global_transform
		# Coming out, start in front of the aperture so the submarine emerges
		# towards the viewer, then drift back beside the gate so it is seen
		# leaving for the station, which is where the chase camera takes over.
		var stand: Vector3=Vector3(96,28,transit_side*205)
		if transit_emerging:
			stand=Vector3(26,10,transit_side*105).lerp(Vector3(78,24,transit_side*40),smoothstep(0,.62,transit_progress))
			# A submarine thrown out of the aperture outruns a camera pinned to it
			# within a second, and the gate leaves frame while the shot is still
			# meant to be about it. Give up ground more slowly than the hull does,
			# so both stay in view for as long as the shot lasts.
			stand.z+=transit_side*absf((transit_frame.affine_inverse()*player_pose.origin).z)*.55
		camera.global_position=transit_frame.origin+transit_frame.basis*stand
		var subject: Vector3=player_pose.origin if transit_emerging else transit_frame.origin.lerp(player_pose.origin,.5)
		camera.look_at(subject,Vector3.UP)
		camera.global_transform=camera.global_transform.interpolate_with(following,smoothstep(.62,1.0,transit_progress))
	# A scripted shot (the opening) is laid over whatever the frame would have
	# been, and hands back to it by its blend, so the chase is where it lands.
	if cinematic_override:camera.global_transform=cinematic_transform.interpolate_with(camera.global_transform,cinematic_blend)
	# A hit jolts the view. The offsets move the rendered eye only, never the
	# camera node, so the chase smoothing and the aim ray are left alone.
	camera.v_offset=0.0
	if jolt_strength>0.0 and not world.session.docked:
		jolt_strength=maxf(0.0,jolt_strength-delta*JOLT_DECAY)
		var swing: float=jolt_strength*jolt_strength*(.018 if inside else JOLT_METRES)
		var t: float=Time.get_ticks_msec()*.001
		camera.h_offset+=sin(t*71.0)*swing
		camera.v_offset=sin(t*59.0+1.3)*swing*.8
	previous_camera_mode=camera_mode
	# Region entry rebases local coordinates. Measure streaming distances only
	# after the camera has moved into the new frame, including transit shots.
	if not pending_station.is_empty() or neighbor_clock>0.1: neighbor_clock=0; stream_neighbors(STREAM_BUDGET_USEC)
	update_berth()
	shadow_clock+=delta
	if shadow_clock>=SHADOW_INTERVAL: shadow_clock=0; choose_shadowed_lamps()
	var frustum: Array[Plane] = camera.get_frustum()
	choose_actor_beam_passes()
	# A model only stops a beam while it is shown for an actor still here: a
	# detonated mine or a collected wreck keeps its node but not its shadow.
	var present := {}
	for actor in region.creatures+region.enemies+region.friends:
		var id: int = actor.get_instance_id()
		# aw.e disables combat while a vessel waits for someone to approach;
		# cf.c and bl.c still draw it. Its hull and lights already exist in the
		# water, rather than appearing at the 500 m AI activation threshold.
		var powered_vessel: bool=not actor.is_creature and actor.health.hull>0 and (actor.state<3 and actor.health.enabled or actor.state==5) and (not (actor is SpecialActor) or actor.kind=="freighter")
		if not objects.has(id) or objects[id].model_id!=actor.model_id:
			if objects.has(id): release_object(objects[id]); objects.erase(id)
			var visual=model(actor.model_id)
			if visual==null: continue
			objects[id]={"visual":visual,"model_id":actor.model_id,"secondary":null,"secondary_id":-1,"lamps":[],"reveal":0.0 if actor.is_creature else 1.0}
			# Headlights belong to vessels under way: a mine, a capsule, or the
			# wreck a ship becomes has nobody aboard to switch them on.
			var occluder=add_beam_occluder(visual)
			objects[id].occluder=occluder
			if powered_vessel:
				objects[id].lamps=add_actor_lights(visual,occluder)
		var secondary_id: int = actor.secondary_model if actor.is_creature else -1
		if objects[id].visual.replacement!=null: secondary_id=-1
		if objects[id].secondary_id!=secondary_id:
			if objects[id].secondary!=null: objects[id].secondary.queue_free()
			objects[id].secondary=model(secondary_id) if secondary_id>=0 else null
			objects[id].secondary_id=secondary_id
		var node=objects[id].visual
		node.apply_actor_animation(actor)
		node.visible=actor.health.enabled or (actor.state==5 and powered_vessel) or (actor.state==3 and not (actor is SpecialActor and actor.kind=="mine"))
		# bl.c keeps a destroyed ship only as salvage, or during a multi-burst
		# explosion. The Aquarian (19) has neither: its burst replaces its body.
		if not actor.is_creature and not (actor is SpecialActor) and actor.state in [3,4] and not actor.capturable and actor.explosion_delays.size()<=1:node.visible=false
		if Model.is_hull_id(actor.model_id):node.set_headlight_power(powered_vessel)
		for lamp in objects[id].lamps:lamp.visible=powered_vessel and Headlights.casts_light(library.headlight_mode)
		# Collected wildlife has zero render scale. Keep its hidden nodes at
		# their last valid transforms instead of inverting a collapsed basis.
		if actor.is_creature and not node.visible:
			if objects[id].secondary!=null:objects[id].secondary.hide()
			present[id]=true
			continue
		if actor.is_creature:
			# Newly set down, or new to the view, a creature is brought in out
			# of the haze the way a streamed station is, not switched on.
			if actor.fresh:objects[id].reveal=0.0;actor.fresh=false
			if objects[id].reveal<1.0:
				objects[id].reveal=minf(1.0,objects[id].reveal+delta/CREATURE_FADE_SECONDS)
				node.set_stream_visibility(smoothstep(0.0,1.0,objects[id].reveal))
				if objects[id].secondary!=null:objects[id].secondary.set_stream_visibility(smoothstep(0.0,1.0,objects[id].reveal))
		var pose: Transform3D = world.render_pose(actor)
		var rendered_body: Transform3D = pose
		if actor.is_creature and not actor.render_tilt.all(func(v):return v==0):
			# The swing is a turn in the game's own frame, as the second part's
			# is, so the two parts turn together.
			pose.basis=pose.basis*Library.SIM_FLIP*Basis.from_euler(Vector3(actor.render_tilt[0],actor.render_tilt[1],actor.render_tilt[2])*TAU/4096.0,EULER_ORDER_XYZ)*Library.SIM_FLIP
		if not (node.replacement!=null and actor.model_id==4422):
			pose.basis=pose.basis.scaled_local(Vector3(actor.render_scale[0],actor.render_scale[1],actor.render_scale[2])/4096.0)
		var travel_speed: float = node.position.distance_to(pose.origin)/maxf(delta,.001)
		if node.transform!=pose: node.transform=pose
		present[id]=true
		if not actor.is_creature:
			var moving: float=clampf(travel_speed/20.0,0,1) if actor.health.enabled and actor.state<3 else 0.0
			if camera.global_position.distance_to(node.global_position)>600: moving=0.0
			animate_model(node,delta,moving)
		var secondary=objects[id].secondary
		if secondary!=null:
			secondary.visible=node.visible
			# Enhanced graphics bend the part at the join rather than turning
			# it whole, which opened a wedge between a head and its body. The
			# game's yaw unit is a turn about -Y in Godot space, pitch about +X.
			var bent: bool=modern_graphics and actor.hinge_axis!=""
			# The part is placed from the body as rendered - interpolated
			# between steps like the body - by its turn relative to the body's
			# own pose, or a swimming fish's head lagged a step behind it.
			var body: Transform3D=actor.pose.godot_transform()
			var relative: Basis=body.basis.orthonormalized().inverse()*(actor.hinge_pose if bent else actor.secondary_pose).godot_transform().basis
			var secondary_pose := Transform3D(rendered_body.basis.orthonormalized()*relative,rendered_body.origin)
			secondary_pose.basis=secondary_pose.basis.scaled_local(Vector3(actor.secondary_scale[0],actor.secondary_scale[1],actor.secondary_scale[2])/4096.0)
			secondary.transform=secondary_pose
			if bent:secondary.set_hinge(1 if actor.hinge_axis=="yaw" else 0,(-1.0 if actor.hinge_axis=="yaw" else 1.0)*actor.hinge_angle*TAU/4096.0)
			else:secondary.set_hinge(1,0.0)
		if ms>0:
			var distance: float = camera.global_position.distance_to(node.global_position)
			var on_screen: bool = distance<150 or frustum.all(func(plane): return plane.distance_to(node.global_position)<150)
			# Clocks and movement stay exact. Small distant fin/thruster poses use
			# staggered 80 ms visual samples; nearby interaction poses use 40 ms.
			var sample_pose: bool = distance<250 or (region.elapsed_ms/40+id)%2==0
			node.advance(ms,node.visible and distance<1500 and on_screen and sample_pose)
			if secondary!=null: secondary.advance(ms,secondary.visible and distance<1500 and on_screen and sample_pose)
	for id in objects:
		var occluder=objects[id].get("occluder")
		if occluder==null: continue
		var layer: int=BEAM_OCCLUDER_LAYER if present.has(id) and objects[id].visual.visible else 0
		if occluder.collision_layer!=layer: occluder.collision_layer=layer
	if ms>0:
		for node in station_nodes: node.advance(ms)
		if player_model!=null: player_model.advance(ms)
	# The camera interpolates between fixed ticks; the wake must use the same
	# fractional clock or it stands still then jumps relative to the ship.
	var particle_ms := maxf(0,float(ms)+world.accumulator-previous_particle_fraction)
	previous_particle_fraction=world.accumulator
	combat.update(region,ms,delta*1000 if departure_progress>=0 else particle_ms)

func set_depth_limits(on: bool, always := false) -> void:
	depth_limits=on;depth_limits_always=on and always
	for node in limit_nodes: node.visible=false

func place_depth_limits(under: Vector3) -> void:
	"""As bb keeps its panels: at the submarine's own x and z, at the height
	where its depth reads the ship's limit. Shallower is up, so the panel for
	the minimum depth rides above the hull and the maximum's below it, and
	each shows only as the hull comes within the last stretch of water."""
	if limit_nodes.size()<2: return
	var player=world.region.player
	var limits: Array=[player.stats.minimum_depth,player.stats.maximum_depth]
	for i in 2:
		var node: MeshInstance3D=limit_nodes[i]
		var height: float=float(player.station_depth-limits[i])*8.0*Library.UNIT
		var fade: float=LIMIT_ALWAYS_FADE if depth_limits_always else LIMIT_FADE
		var strength: float=clampf(1.0-absf(height-under.y)/fade,0.0,1.0)
		if depth_limits_always: strength=maxf(strength,LIMIT_ALWAYS)
		node.visible=depth_limits and not world.session.docked and strength>0.0
		if not node.visible: continue
		node.position=Vector3(under.x,height,under.z)
		# Always on, a distant limit grows with its distance so it keeps
		# about the size on screen it has close by.
		node.scale=Vector3.ONE*(maxf(1.0,absf(height-under.y)/LIMIT_EXTENT) if depth_limits_always else 1.0)
		node.material_override.set_shader_parameter("strength",strength)
		node.material_override.set_shader_parameter("haze_rate",LIMIT_HAZE)

func build_limit_arrow() -> Node3D:
	var arrow:=Node3D.new();arrow.name="LimitArrow";arrow.visible=false;add_child(arrow)
	var surface:=StandardMaterial3D.new()
	surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;surface.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	surface.no_depth_test=true;surface.disable_fog=true;surface.cull_mode=BaseMaterial3D.CULL_DISABLED
	surface.render_priority=Material.RENDER_PRIORITY_MAX
	# The tip leads along -Z, so look_at aims it: a shaft and two crossed fins.
	var shaft:=BoxMesh.new();shaft.size=Vector3(.32,.32,3.4)
	var fin:=PrismMesh.new();fin.size=Vector3(2.2,2.2,.06)
	for part in [[shaft,Transform3D(Basis(),Vector3(0,0,1.1))],[fin,Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(0,0,-1.7))],[fin,Transform3D(Basis(Vector3.BACK,PI*.5)*Basis(Vector3.RIGHT,-PI*.5),Vector3(0,0,-1.7))]]:
		var piece:=MeshInstance3D.new();piece.mesh=part[0];piece.transform=part[1];piece.material_override=surface
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;arrow.add_child(piece)
	arrow.set_meta("surface",surface)
	return arrow

func place_limit_arrow(_under: Vector3) -> void:
	if not is_instance_valid(limit_arrow): return
	var region=world.region;var player=region.player
	var outside: bool=player.depth>player.stats.maximum_depth or player.depth<player.stats.minimum_depth
	limit_arrow.visible=outside and not world.session.docked and player.health.hull>0 and region.cinematic_camera.is_empty() and not region.cinematic()
	if not limit_arrow.visible: return
	# Too deep it points up towards the deepest limit, too shallow down.
	var deep: bool=player.depth>player.stats.maximum_depth
	limit_arrow.global_position=camera.global_position-camera.global_basis.z*ARROW_REACH
	var tint: Color=LIMIT_TINTS[int(deep)];limit_arrow.get_meta("surface").albedo_color=Color(tint.r,tint.g,tint.b)*.85+Color(0,0,0,.15)
	# The roll is free: the head has four fins. The camera's own axis serves
	# as "up" unless it too is vertical, looking straight up or down.
	var heading:=Vector3.UP if deep else Vector3.DOWN
	var side: Vector3=camera.global_basis.z if absf(camera.global_basis.z.dot(heading))<.95 else camera.global_basis.x
	limit_arrow.look_at(limit_arrow.global_position+heading,side)

func build_gate_field(node: Node3D) -> void:
	"""The lit aperture inside the gate frame. gate_field.gdshader has been in the
	tree since preview.2 with nothing to draw it on, which is why a gate has been
	a dark hole: the energy in the middle and the glow around it both come from
	here. The sheet lies in the gate's own plane, so it foreshortens with the
	frame; a camera-facing one keeps its full width when the gate is edge-on and
	stands out beside the aperture instead of inside it."""
	# Sized from the frame that is actually modelled; the crossing radius is a
	# generous gameplay tolerance, several times the visible opening. The opening
	# is centred on the model origin, which is what the arms turn about. Its
	# bounding box is not: housing hangs below the triangle and pulls the box
	# centre a half-radius low, which is where the glow was sitting.
	var span: AABB=node.solid_bounds()
	var reach: float=maxf(maxf(absf(span.position.x),absf(span.end.x)),maxf(absf(span.position.y),absf(span.end.y)))
	var radius: float=maxf(6.0,reach*.5)
	var mesh := QuadMesh.new()
	mesh.size=Vector2.ONE*radius*2.4
	var surface := MeshInstance3D.new()
	surface.mesh=mesh
	var material := ShaderMaterial.new()
	material.shader=preload("res://native/presentation/gate_field.gdshader")
	surface.material_override=material
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(surface)
	var light := OmniLight3D.new()
	light.light_color=Color("a9ecff")
	light.omni_range=460.0
	light.light_energy=0.0
	node.add_child(light)
	node.set_meta("gate_surface",material)
	node.set_meta("gate_light",light)
	node.set_meta("gate_field_mesh",surface)
	place_gate_field(node)
## How far in front of the root bone the gate's glow sits, in model units:
## the frame's triangles are 866 deep about that bone, so their front face,
## where the arms join, is 433 forward, and the glow clears it a little.
const GATE_FIELD_FORWARD := 560
static func place_gate_field(node) -> void:
	"""Puts the aperture just in front of the frame. The frame's triangles hang
	on the root bone, which the model sets 2048 units back along its axis; the
	arms reach forward from there. At the model origin the glow floated out
	among the arms; on the bone itself the frame cut through it."""
	if node.current_bones.is_empty():return
	var Library=preload("res://scripts/model_library.gd")
	var front: Vector3=Library.matrix(node.current_bones[0])*Library.point([0,0,GATE_FIELD_FORWARD])
	node.get_meta("gate_field_mesh").position=front
	node.get_meta("gate_light").position=front
func animate_model(node,delta: float,power: float,opening: float=0.0) -> void:
	if node.replacement!=null and node.replacement.has_meta("motion"):
		node.replacement.get_meta("motion").animate(delta,power,opening)

func stream_neighbors(budget_usec: int=0) -> void:
	"""Loads, promotes or drops one station. With a budget the work is spread
	over the following calls; without one it is complete on return."""
	if not pending_station.is_empty():
		advance_pending_station(budget_usec)
		if budget_usec>0:return
	var global_eye: Vector3 = camera.global_position+world.geography.anchor
	var wanted: Array = []
	var distances := {}
	for station in world.session.stations:
		if station.id==world.session.station_id: continue
		var distance := Library.point(world.station_origin(station.id)).distance_to(global_eye)
		distances[station.id]=distance
		if distance<=DRAW_DISTANCE or (neighbors.has(station.id) and distance<STREAM_RELEASE_DISTANCE):wanted.append(station.id)
	for id in neighbors.keys():
		if not id in wanted:neighbors[id].root.queue_free();neighbors.erase(id)
	# No four-station cap. Fill nearest-first, one station per update, and keep
	# detail changes outside a hysteresis band to avoid rebuilding on every turn.
	wanted.sort_custom(func(a,b):return distances[a]<distances[b])
	for id in wanted:
		var detailed: bool=distances[id]<DETAIL_DISTANCE or (neighbors.has(id) and neighbors[id].detail and distances[id]<DETAIL_RELEASE_DISTANCE)
		if neighbors.has(id):
			if neighbors[id].detail==detailed:continue
			# Retain the same imported mesh and animation on both sides of the band.
			# Only lighting/collision changes; no silhouette or material swap.
			if detailed:
				pending_station={"id":id,"root":neighbors[id].root,"visuals":neighbors[id].root.get_children().filter(func(node):return node is Model and int(node.record.id)!=15),"next":0}
				advance_pending_station(budget_usec)
				break
			for visual in neighbors[id].root.get_children():
				if visual is Model and int(visual.record.id)==15:continue
				# The lamp points keep their lights: those fade out with
				# distance on their own, and come back with the band.
				for detail in visual.find_children("*","StaticBody3D",true,false)+visual.find_children("*","Light3D",true,false):
					if detail.get_parent().name!="Lamp":detail.queue_free()
				visual.remove_meta("station_lights")
			neighbors[id].detail=false
			break
		# Hidden until every module stands; it then fades in as one.
		var root := Node3D.new();root.visible=false;add_child(root)
		root.position=Library.point(world.station_origin(id))-world.geography.anchor
		var body=preload("res://native/simulation/station_body.gd").new();body.configure(world.session.stations[id],world.session.is_colonist_station(id),world.region.sine,world.session.data.get("station_geometry",{}))
		pending_station={"id":id,"root":root,"parts":body.parts,"separation":StationSeparation.new(),"detail":detailed,"next":0}
		advance_pending_station(budget_usec)
		break

func advance_pending_station(budget_usec: int=0) -> void:
	"""Continues the pending station by at least one module, until the budget is
	spent; without a budget, to the end."""
	var started := Time.get_ticks_usec()
	var pending := pending_station
	var promoting: bool=pending.has("visuals")
	var work: Array=pending.visuals if promoting else pending.parts
	while pending.next<work.size():
		var item=work[pending.next]
		pending.next+=1
		if promoting:promote_station_module(item)
		else:build_station_module(item,pending)
		if budget_usec>0 and pending.next<work.size() and Time.get_ticks_usec()-started>=budget_usec:return
	pending_station={}
	if promoting:
		if neighbors.has(pending.id):neighbors[pending.id].detail=true
		return
	# Nearby stations are landmarks, not active transit destinations. Their
	# gates used to pop in and out at the station stream boundary, sometimes
	# putting several portals beside one station. Only the current region's
	# gate (and the one retained briefly through a transfer) is drawn.
	pending.root.visible=true
	neighbors[pending.id]={"root":pending.root,"detail":pending.detail,"age":0.0}

func promote_station_module(visual) -> void:
	visual.set_full_detail(true)
	add_station_collision(visual)
	if int(visual.record.id)>=3300:add_station_lights(visual)

func build_station_module(part: Dictionary, pending: Dictionary) -> void:
	# Distant stations reuse the compact source mesh with the selected
	# material pack. Full models, light rigs and triangle colliders are near-only.
	var visual=model(int(part.model_id),part.frame_ms,pending.root,pending.detail)
	if visual==null:return
	var pose=preload("res://native/simulation/ship_transform.gd").new();pose.math.sine_table=world.region.sine;pose.set_euler(0,part.yaw,0);pose.origin=part.origin
	# Trimmed as rebuild() trims the current station, module for module:
	# arriving over open water promotes these nodes to the current station.
	visual.transform=pending.separation.place(visual.source,Model.station_transform(pose.godot_transform()));visual.set_meta("station_shift",pending.separation.shifts[-1])
	visual.set_stream_visibility(0.0)
	if pending.detail:
		add_station_collision(visual)
		if int(part.model_id)>=3300:add_station_lights(visual)
	visual.configure_station(part)
	# Far stations are seen by their windows and lamps (Enhanced).
	if modern_graphics:StationGlow.attach(visual)

func add_station_lights(visual) -> void:
	if not modern_graphics or visual.has_meta("station_lights"):return
	visual.set_meta("station_lights",true)
	# Habitats light the adjoining bridges as one structure. Avoid a pair of
	# overlapping lights on every small connector (especially on WebGL).
	if int(visual.record.id) not in [3305,3306,3307,3308,3309,3310]:return
	var box: AABB=visual.solid_bounds()
	var center := box.get_center()
	var reach := clampf(box.size.length()*.8,100.0,155.0)
	for side in [-1,1]:
		var lamp := OmniLight3D.new();visual.add_child(lamp)
		# One overhead work lamp, one lower service lamp: light the walls and
		# adjoining bridges instead of pooling both highlights on the roof.
		# Local space is the rolled module's: overhead in the world is local -y.
		lamp.position=center+Model.STATION_ROLL.basis*Vector3(side*box.size.x*.32,box.size.y*(.62 if side==-1 else -.12),side*box.size.z*.64)
		# Pale cream like the original's window texels, or the optional warm
		# amber pair; abyss.gd recolours the group when the choice changes.
		var options=preload("res://native/presentation/ocean_options.gd")
		lamp.light_color=options.station_lamp_color(side==-1,options.warm_station)
		lamp.set_meta("overhead",side==-1);lamp.add_to_group("station_work_lamps")
		lamp.light_energy=8.0 if side==-1 else 6.0
		# No light size: a size turns on contact-hardening (PCSS) shadows, which
		# add a blocker search per pixel for every lamp covering it. With a
		# dozen habitats in range that was a fifth of the frame at 5K, and the
		# plain soft filter is indistinguishable on these walls.
		lamp.light_size=0.0
		lamp.omni_range=reach;lamp.omni_attenuation=.85
		lamp.set_meta("work_lamp",true);lamp.shadow_enabled=false;lamp.add_to_group("shadow_lamps")
		GraphicsQuality.work_lamp_shadow(lamp,library.shadow_level);lamp.shadow_bias=.08;lamp.shadow_normal_bias=.6
		lamp.light_volumetric_fog_energy=.3
		lamp.distance_fade_enabled=true;lamp.distance_fade_begin=650;lamp.distance_fade_length=300
		# These lamps stand in the open water beside the module, where no
		# fixture of the original's is; only their light shows, not a glow.

func set_shadow_level(level: int) -> void:
	"""Station lamps follow the shadow quality setting, built or yet to be."""
	if library.shadow_level==level:return
	library.shadow_level=level
	for light in find_children("*","OmniLight3D",true,false):
		if light.has_meta("work_lamp"):GraphicsQuality.work_lamp_shadow(light,level)
		elif light.has_meta("wanted_shadow"):GraphicsQuality.sprite_lamp_shadow(light,light.get_meta("wanted_shadow"),level,true)
	shadow_clock=SHADOW_INTERVAL

## How often the shadowed lamps are chosen again, and how much nearer a lamp
## must be than one already shadowed to take its place, so two lamps at
## about the same distance do not trade the shadow back and forth.
const SHADOW_INTERVAL := .25
const SHADOW_HYSTERESIS := 1.25
var shadow_clock := SHADOW_INTERVAL
func choose_shadowed_lamps() -> void:
	"""Shadows go to the lamps whose light the camera is deepest inside, on
	screen: the few whose shadows are seen. A lamp further out, or off
	screen, lights without one; at that distance the difference is not seen,
	and on the Compatibility renderer each shadowed lamp redraws all it reaches."""
	var budget: Vector2i=GraphicsQuality.shadow_budget(library.shadow_level) if modern_graphics else Vector2i.ZERO
	var eye: Vector3=camera.global_position
	var frustum: Array[Plane]=camera.get_frustum()
	var ranked: Array=[[],[]]
	for light: OmniLight3D in get_tree().get_nodes_in_group("shadow_lamps"):
		if not is_ancestor_of(light):continue
		var sprite: bool=not light.has_meta("work_lamp")
		var reach: float=light.omni_range
		var centre: Vector3=light.global_position
		var distance: float=eye.distance_to(centre)
		var wanted: bool=light.is_visible_in_tree() and light.light_energy>0.0 and distance<reach*2.0+60.0 and (not sprite or light.get_meta("wanted_shadow",false))
		if wanted:
			for plane in frustum:
				if plane.distance_to(centre)>reach:wanted=false;break
		if not wanted:
			if light.shadow_enabled:light.shadow_enabled=false
			continue
		# Deeper inside the light's reach first; a lamp keeping its shadow
		# counts as a little nearer than it is.
		var score: float=distance/maxf(reach,1.0)/(SHADOW_HYSTERESIS if light.shadow_enabled else 1.0)
		ranked[1 if sprite else 0].append([score,light])
	for kind in 2:
		var lamps: Array=ranked[kind]
		lamps.sort_custom(func(a,b):return a[0]<b[0])
		var allowed: int=budget.x if kind==0 else budget.y
		for i in lamps.size():
			var on: bool=i<allowed
			if lamps[i][1].shadow_enabled!=on:lamps[i][1].shadow_enabled=on

# Other vessels carry the same lamps and beams as the player's hull. Their
# beams are shadowed one per frame in turn, which keeps the raycasts cheap.
var actor_beams: Array = []
var actor_beams_enabled := true
var headlight_strength := 1.0
var actor_beam_phase := 0
func set_headlight_mode(mode: int) -> void:
	library.headlight_mode=mode
	refresh_headlights(self)
	set_actor_beams(modern_graphics and mode==Headlights.Mode.LIGHT_BEAMS)
	for entry in actor_beams:entry.lamp.visible=modern_graphics and Headlights.casts_light(mode) and entry.lamp.get_parent().headlights_powered

func refresh_headlights(parent: Node) -> void:
	for child in parent.get_children():
		if child is Model:
			child.set_headlight_lenses(child.headlights_powered and modern_graphics and Headlights.casts_light(library.headlight_mode))
			child.refresh()
		else:refresh_headlights(child)

func add_actor_lights(visual, occluder=null) -> Array:
	var lamps: Array=[]
	if not modern_graphics:return lamps
	var rig: Array=visual.headlight_rig()
	for i in rig.size():
		var lamp: SpotLight3D=Abyss.create_headlight(0.0);visual.add_child(lamp)
		lamp.visible=visual.headlights_powered and Headlights.casts_light(library.headlight_mode)
		lamp.transform=rig[i].frame;lamp.light_color=visual.headlight_tint(rig[i].tint)
		lamp.light_energy=Abyss.HEADLIGHT_ENERGY*headlight_strength
		lamp.shadow_enabled=false
		lamp.distance_fade_enabled=true;lamp.distance_fade_begin=400;lamp.distance_fade_length=200
		var beam: MeshInstance3D=Abyss.create_beam();lamp.add_child(beam)
		beam.material_override.set_shader_parameter("tint",lamp.light_color)
		beam.material_override.set_shader_parameter("energy",Abyss.BEAM_ENERGY*headlight_strength)
		beam.material_override.set_shader_parameter("fade_begin",400.0);beam.material_override.set_shader_parameter("fade_length",200.0)
		beam.material_override.set_shader_parameter("clearance",Abyss.BEAM_CLEARANCE)
		beam.visible=actor_beams_enabled
		var own: Array[RID]=[]
		if occluder!=null: own.append(occluder.get_rid())
		actor_beams.append({"lamp":lamp,"beam":beam,"exclude":own,"tint":rig[i].tint});lamps.append(lamp)
	return lamps

func set_headlight_strength(value: float) -> void:
	headlight_strength=value
	actor_beams=actor_beams.filter(func(entry):return is_instance_valid(entry.lamp) and is_instance_valid(entry.beam))
	for entry in actor_beams:
		entry.lamp.light_energy=Abyss.HEADLIGHT_ENERGY*value
		entry.beam.material_override.set_shader_parameter("energy",Abyss.BEAM_ENERGY*value)

func set_actor_beams(on: bool) -> void:
	actor_beams_enabled=on
	actor_beams=actor_beams.filter(func(entry):return is_instance_valid(entry.lamp) and is_instance_valid(entry.beam))
	for entry in actor_beams: entry.beam.visible=on

func choose_actor_beam_passes() -> void:
	"""Other vessels' beams are drawn depth tested unless the camera is in
	one, so they stay behind the player's hull wherever the hull is nearer."""
	for entry in actor_beams:
		if not is_instance_valid(entry.beam) or not entry.beam.is_visible_in_tree():continue
		var shader: Shader=Abyss.beam_shader(not Abyss.camera_near_beam(entry.beam,camera.global_position))
		var material: ShaderMaterial=entry.beam.material_override
		if material.shader!=shader:material.shader=shader
func shade_actor_beams() -> void:
	# One vessel's beam per frame, nearest the camera first would be nicer;
	# in turn is enough, a wall is current within a few frames.
	actor_beams=actor_beams.filter(func(entry):return is_instance_valid(entry.lamp) and is_instance_valid(entry.beam))
	if actor_beams.is_empty() or not actor_beams_enabled:return
	actor_beam_phase+=1
	var entry: Dictionary=actor_beams[actor_beam_phase%actor_beams.size()]
	if not entry.lamp.is_visible_in_tree() or entry.lamp.global_position.distance_to(camera.global_position)>700: return
	Abyss.shade_beam_in(get_world_3d().direct_space_state,entry.lamp,entry.beam,actor_beam_phase/actor_beams.size(),entry.get("exclude",[] as Array[RID]))

func add_station_collision(visual: Node3D) -> void:
	# Actual replacement triangles serve the reticle and light obstruction rays.
	var geometry: Node3D=visual.replacement if visual.replacement!=null else visual.figure
	if geometry==null:return
	for mesh in preload("res://native/presentation/replacement_geometry.gd").all_meshes(geometry):
		if mesh is StationShadow or mesh.get_parent() is StationShadow:continue
		if not mesh.get_parent().has_node("StationShadow"):
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		
		var body := StaticBody3D.new(); body.collision_layer=2; body.collision_mask=0
		var shape := CollisionShape3D.new(); shape.shape=mesh.mesh.create_trimesh_shape();shape.shape.backface_collision=true
		mesh.add_child(body);body.add_child(shape)

## Creatures and vessels stand in the headlight beams on a layer of their
## own, so the reticle and label rays, which look for station walls, still
## pass them.
const BEAM_OCCLUDER_LAYER := 4
var player_occluder: StaticBody3D
func add_beam_occluder(visual: Node3D) -> StaticBody3D:
	"""A box a little inside the model's solid parts: a beam stops at a fish or
	a submarine instead of lighting the water behind it."""
	var bounds: AABB=visual.solid_bounds()
	if bounds.size.x<=0 or bounds.size.y<=0 or bounds.size.z<=0:return null
	var body := StaticBody3D.new(); body.collision_layer=BEAM_OCCLUDER_LAYER; body.collision_mask=0
	var shape := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size=bounds.size*.8
	shape.shape=box; shape.position=bounds.get_center()
	visual.add_child(body);body.add_child(shape)
	return body

func looking_around() -> bool:
	return look_offset.length_squared()>1e-6

func turn_look(relative: Vector2) -> void:
	# Mouse right swings the camera round to the hull's starboard side, mouse
	# up lifts it; the pitch stops short of the poles.
	if in_cockpit():
		# Mouse right turns the head right; the exterior camera orbits the other way.
		look_offset=(look_offset-relative).clamp(Vector2(-2.85,-1.49),Vector2(2.85,1.42))
		return
	look_offset.x=wrapf(look_offset.x+relative.x,-PI,PI)
	look_offset.y=clampf(look_offset.y+relative.y,-1.25,1.25)

## j.a: the phone's crosshair is drawn over the hull origin plus five forward
## axes (5 × 4096 units, 204.8 m), a point on the line the shots fly along.
## The chase camera looks at this point so it also sits at screen centre.
const RETICLE_RANGE := 204.8
## The chase camera sits above and behind the hull, so a point it sees close
## ahead lies well above the launchers' line. Converging on one nearer than
## this sent shots and the harpoon steeply up over whatever was in front of
## the nose; anything that close is on the line of fire anyway.
const MIN_CONVERGENCE := 25.0

## How far the view is thrown at a full-strength hit, and how fast it settles.
const JOLT_METRES := 0.55
const JOLT_DECAY := 3.2
var jolt_strength := 0.0

func jolt(strength: float) -> void:
	jolt_strength=maxf(jolt_strength,clampf(strength,0.0,1.0))

func reticle_point() -> Vector3:
	var pose: Transform3D=world.render_pose(world.region.player)
	return pose.origin-pose.basis.z.normalized()*RETICLE_RANGE

func aim_point(hook: bool=false):
	# Both forward views show the reticle. The front and side views look
	# back at, or across, the submarine; with no aim the weapons fire straight
	# ahead, which is what the original always did.
	if not forward_view() or departure_progress>=0 or transit_progress>=0 or not world.region.cinematic_camera.is_empty() or looking_around(): return null
	var reticle := reticle_point()
	if camera.is_position_behind(reticle): return null
	var origin := camera.global_position
	var direction := (reticle-origin).normalized()
	# Ignore intersections before the launchers and close beyond them,
	# including the near face of a nearby actor's collision bounds.
	var minimum_distance := camera.near
	var reach := 0.0
	for weapon in world.region.loadout.all_weapons():
		var pose=world.region.player.pose
		var muzzle: Vector3=Library.point(preload("res://native/simulation/fixed_math.gd").added(pose.origin,pose.rotate_direction(weapon.mount)))
		minimum_distance=maxf(minimum_distance,(muzzle-origin).dot(direction)+MIN_CONVERGENCE)
		reach=maxf(reach,weapon.speed*weapon.lifetime*.01)
	# With nothing under the reticle the shots converge on it, on the hull's
	# own line of fire. Anything the reticle covers, nearer or out to the
	# longest reach, takes the convergence instead.
	var distance := origin.distance_to(reticle)
	var search := maxf(distance,clampf(reach,200.0,1800.0))
	var nearest := search
	var query := PhysicsRayQueryParameters3D.create(origin,origin+direction*search,2)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and origin.distance_to(hit.position)>=minimum_distance: nearest=origin.distance_to(hit.position)
	# Actors use the exact same capture / damage bounds as the simulation.
	for actor in world.region.creatures+world.region.enemies+world.region.friends:
		if not actor.health.enabled: continue
		# The harpoon takes aim only at what it can reel in: wildlife,
		# cargo and wrecks, never a ship still under way across its line.
		if hook and not (actor.capturable and (actor.is_creature or actor is SpecialActor or actor.state in [3,4])): continue
		var point: Vector3 = world.render_origin(actor)
		var radius: float=maxf(.5,float(actor.radius)*.01)
		var hit_point = AABB(point-Vector3.ONE*radius,Vector3.ONE*radius*2).intersects_ray(origin,direction)
		if hit_point is Vector3:
			var t: float = (hit_point-origin).dot(direction)
			if t>=minimum_distance and t<nearest: nearest=t
	# With nothing under the reticle each launcher fires along the hull, as
	# the original's always did; converging on the empty reticle crossed the
	# shots of guns mounted side by side into an X beyond it.
	if nearest>=search: return null
	distance=nearest
	var point := origin+direction*distance
	return [roundi(point.x*100),roundi(-point.y*100),roundi(-point.z*100)]

func begin_transit(frame: Transform3D, side: float) -> void:
	transit_frame=frame;transit_side=side;transit_progress=0.0;transit_emerging=false
func end_transit() -> void:
	transit_progress=-1.0;transit_emerging=false
func departure_line() -> Dictionary:
	"""The hangar, the door's frame and the line the departure shot runs
	along, from inside the berth to clear water; empty without a hangar."""
	var hangar=null
	for station in station_nodes:
		if station.is_hangar():hangar=station;break
	if hangar==null or player_model==null:return {}
	var aperture:AABB=hangar.hangar_aperture()
	# The door's centre is read through the module's roll; the shot's frame
	# keeps the station's own upright basis, so the camera sits above the berth.
	var frame:=Transform3D((hangar.global_transform*Model.STATION_ROLL).basis,hangar.global_transform*aperture.get_center())
	var direction:=frame.basis.z.normalized()
	var hull:AABB=player_model.solid_bounds()
	# A few of the original's layouts hang a module across the berth's line
	# of exit. Run the shot up to the last clear water before it instead of
	# through it; the hull then starts its dive from there.
	var reach: float=105+hull.size.z
	var probe: float=hull.size.z
	while probe<reach:
		var point: Vector3=frame.origin+direction*(probe+hull.size.z*.5)
		# The hangar's own box reaches past its door; only another module counts.
		if world.region.station.contains([roundi(point.x*100),roundi(-point.y*100),roundi(-point.z*100)]) and world.region.station.contact!=0:
			reach=maxf(hull.size.z,probe-4.0);break
		probe+=2.0
	# The whole hull starts inside the berth, its nose a little behind the
	# door, so the lamps on the nose come on as it crosses the sill, not
	# while the door is still opening.
	return {"hangar":hangar,"frame":frame,"direction":direction,"start":frame.origin-direction*hull.size.z*1.1,"end":frame.origin+direction*reach}
## How far out along the door's line autopilot lines up before docking, m.
const BERTH_LEAD := 60.0
func update_berth() -> void:
	"""Tell the simulation where the berth's water is, once per station drawn."""
	if world.berth!=null or world.region==null or station_nodes.is_empty() or rendered_station!=world.session.station_id:return
	var line:=departure_line()
	if line.is_empty():return
	var end: Vector3=line.end
	var lead: Vector3=end+line.direction*BERTH_LEAD
	world.berth=[roundi(end.x*100),roundi(-end.y*100),roundi(-end.z*100)]
	world.berth_lead=[roundi(lead.x*100),roundi(-lead.y*100),roundi(-lead.z*100)]
func begin_departure() -> void:
	departure_hangar=null
	var line:=departure_line()
	if line.is_empty():return
	departure_hangar=line.hangar;departure_frame=line.frame;departure_start=line.start;departure_end=line.end
	var direction: Vector3=line.direction
	world.region.player.pose.face([roundi(direction.x*4096),roundi(-direction.y*4096),roundi(-direction.z*4096)])
	place_departure(0)
func place_departure(progress: float) -> void:
	departure_progress=progress
	if not is_instance_valid(departure_hangar):return
	departure_hangar.set_hangar_open(smoothstep(0,.18,progress)*(1.0-smoothstep(.72,1.0,progress)))
	var travel:=smoothstep(.18,1.0,progress)
	var at:=departure_start.lerp(departure_end,travel)
	world.region.player.pose.origin=[roundi(at.x*100),roundi(-at.y*100),roundi(-at.z*100)]
	# Hide only the portion still inside the hangar, until the stern clears.
	if progress<.72:clip_player_at_gate(departure_frame,1)
	else:clear_player_clip()
	world.previous_render_poses.clear()

func update_docked_camera(delta: float) -> void:
	var bounds := AABB();var first := true
	for station in station_nodes:
		var box: AABB=station.transform*station.solid_bounds()
		bounds=box if first else bounds.merge(box);first=false
	if first: return
	var focus := bounds.get_center()
	var radius := maxf(180,bounds.size.length()*.78)
	var height := radius*.23
	if menu_backdrop and backdrop_close:
		# Choosing graphics settings: the station as it fills the screen in
		# flight, where its lamps and walls cost the most, not the menu's
		# distant view of it.
		dock_orbit+=delta*TAU/20.0
		radius=clampf(bounds.size.length()*.28,70.0,120.0)
		height=radius*.15
	elif menu_backdrop:
		# ck's first path: a circle of the station once a minute, two hundred
		# metres out, climbing and sinking by a quarter of that on the way.
		dock_orbit+=delta*TAU/60.0
		radius=maxf(200,bounds.size.length()*.9)
		height=sin(dock_orbit*2.0)*radius*.25
	else:dock_orbit+=delta*.055
	camera.global_position=focus+Vector3(sin(dock_orbit)*radius,height,cos(dock_orbit)*radius)
	camera.look_at(focus,Vector3.UP)
	# Leave the left side clear for the original-style dock menu.
	camera.h_offset=0.0 if backdrop_close else -radius*(.3 if menu_backdrop else .22)
	if player_model!=null: player_model.hide()

func assign_player_basis(basis: Basis) -> void:
	var pose=world.region.player.pose
	pose.right=[roundi(basis.x.x*4096),roundi(-basis.x.y*4096),roundi(-basis.x.z*4096)]
	pose.up=[roundi(-basis.y.x*4096),roundi(basis.y.y*4096),roundi(basis.y.z*4096)]
	pose.forward=[roundi(-basis.z.x*4096),roundi(basis.z.y*4096),roundi(basis.z.z*4096)]
# The gate or hangar plane the hull is clipped by while it passes through,
# for the headlight beams to be clipped by as well: no light without a lamp.
var player_clip_enabled := false
var player_clip_plane := Vector4.ZERO
func clear_player_clip() -> void:
	player_clip_enabled=false
	if player_model!=null:player_model.set_portal_clip(false)
	for entry in portal_materials:
		if is_instance_valid(entry.mesh):entry.mesh.set_surface_override_material(entry.index,entry.previous)
	portal_materials.clear()
func clip_player_at_gate(frame: Transform3D, side: float) -> void:
	if player_model==null:return
	var clip_normal:=frame.basis.z.normalized()*side
	player_clip_enabled=true;player_clip_plane=Vector4(clip_normal.x,clip_normal.y,clip_normal.z,-clip_normal.dot(frame.origin))
	if player_model.replacement==null:
		var normal:=frame.basis.z.normalized()*side
		player_model.set_portal_clip(true,Vector4(normal.x,normal.y,normal.z,-normal.dot(frame.origin)))
		return
	if portal_materials.is_empty():
		for mesh in preload("res://native/presentation/replacement_geometry.gd").all_meshes(player_model.replacement):
			for index in mesh.mesh.get_surface_count():
				var original=mesh.get_active_material(index)
				var material:=ShaderMaterial.new();material.shader=preload("res://native/presentation/portal_surface.gdshader")
				if original is ShaderMaterial:
					material.set_shader_parameter("tint",original.get_shader_parameter("surface_tint"))
					material.set_shader_parameter("albedo_map",original.get_shader_parameter("surface_albedo"));material.set_shader_parameter("textured",true)
				elif original is StandardMaterial3D:
					material.set_shader_parameter("tint",original.albedo_color);material.set_shader_parameter("textured",original.albedo_texture!=null)
					if original.albedo_texture!=null:material.set_shader_parameter("albedo_map",original.albedo_texture)
					material.set_shader_parameter("metallic_value",original.metallic);material.set_shader_parameter("roughness_value",original.roughness)
					if original.emission_enabled:material.set_shader_parameter("emission_color",original.emission*original.emission_energy_multiplier)
				portal_materials.append({"mesh":mesh,"index":index,"previous":mesh.get_surface_override_material(index),"material":material})
				mesh.set_surface_override_material(index,material)
	var normal:=frame.basis.z.normalized()*side
	for entry in portal_materials:entry.material.set_shader_parameter("clip_plane",Vector4(normal.x,normal.y,normal.z,-normal.dot(frame.origin)))
