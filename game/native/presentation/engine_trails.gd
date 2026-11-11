extends MeshInstance3D
## Engine trails (an enhanced, optional effect): a ribbon of churned water
## streams from each engine outlet and stays in the water where the hull
## passed, so a turn leaves a curve behind it. Each outlet is sampled thirty
## times a second where it really was, between frames as well, and a sample
## lives two seconds: it widens, rises a little and fades as it ages. Art
## direction only; it never touches the simulation.
##
## Samples are kept in the open world (with the geography anchor added), so a
## shift of the anchor leaves them in place. Every ribbon is rebuilt each
## frame into one mesh, facing the camera, in one draw; the mesh is worked out
## by Accel.trail_mesh, compiled where the platform has it.

const INTERVAL := 1.0/30.0
const LIFE := 2.0
## Samples kept for each outlet: a little over LIFE at INTERVAL.
const SAMPLES := 64
## Neighbouring samples farther apart than this are a jump (a region change,
## a reset), not a path.
const BREAK := 30.0

const Accel = preload("res://native/accel.gd")
const SAMPLE := Accel.TRAIL_SAMPLE

var ribbons := ArrayMesh.new()
var material := ShaderMaterial.new()
## One track per outlet, SAMPLE numbers a sample: x, y, z, born, power and
## stroke.
var tracks: Array[PackedFloat64Array] = []
var previous: Array[Vector3] = []
var timer := 0.0
var clock := 0.0
## A new stroke starts whenever the engines start again, so a trail is never
## joined across the stretch the hull drifted with them stopped.
var stroke := 0
var running := false
var strength := 0.0

func _init() -> void:
	name="EngineTrails"
	top_level=true
	mesh=ribbons
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.shader=preload("res://native/presentation/engine_trails.gdshader")
	# Drawn with the other transparent effects, after the water column.
	material.render_priority=0

func clear() -> void:
	tracks.clear();previous.clear();timer=0.0;running=false
	ribbons.clear_surfaces()

func sample_count() -> int:
	var count := 0
	for track in tracks:count+=track.size()/SAMPLE
	return count

func add_sample(side: int, at: Vector3, born: float) -> void:
	tracks[side].append_array(PackedFloat64Array([at.x,at.y,at.z,born,strength,stroke]))
	if tracks[side].size()>SAMPLES*SAMPLE:tracks[side]=tracks[side].slice(SAMPLE)

func advance(seconds: float, outlets: Array[Vector3], power: float, engines: bool) -> void:
	"""outlets are in the open world; power runs from 0 (idle) to 1 (boost)."""
	clock+=maxf(seconds,0.0)
	if outlets.size()!=tracks.size():
		tracks.clear()
		for outlet in outlets:tracks.append(PackedFloat64Array())
		previous=outlets.duplicate();timer=0.0
	for side in tracks.size():
		var track: PackedFloat64Array=tracks[side]
		var expired := 0
		while expired*SAMPLE<track.size() and clock-track[expired*SAMPLE+3]>LIFE:expired+=1
		if expired>0:tracks[side]=track.slice(expired*SAMPLE)
	if outlets.is_empty():return
	if engines and previous[0].distance_to(outlets[0])>BREAK:
		# A jump: start afresh where the hull now is.
		previous=outlets.duplicate();running=false
	strength=clampf(power,0.0,1.0)
	if engines and seconds>0.0:
		if not running:
			stroke+=1;timer=0.0
			for side in outlets.size():add_sample(side,outlets[side],clock)
		else:
			timer+=seconds
			while timer>=INTERVAL:
				timer-=INTERVAL
				var along := clampf(1.0-timer/seconds,0.0,1.0)
				for side in outlets.size():add_sample(side,previous[side].lerp(outlets[side],along),clock-timer)
	# A paused frame (no time passing) leaves the engines as they were.
	if not engines:running=false
	elif seconds>0.0:running=true
	previous=outlets.duplicate()

func draw(anchor: Vector3, camera: Vector3, outlets: Array[Vector3]) -> void:
	"""Rebuild the ribbons round the camera; anchor is the geography anchor."""
	global_transform=Transform3D.IDENTITY
	ribbons.clear_surfaces()
	# The pattern runs on the samples' birth times; both it and the clock are
	# measured from the last whole turn, so they stay small and seamless.
	var base := floorf(clock/TAU)*TAU
	material.set_shader_parameter("clock",clock-base)
	var samples := PackedFloat64Array()
	var params := PackedFloat64Array([anchor.x,anchor.y,anchor.z,camera.x,camera.y,camera.z,clock,base,LIFE,BREAK,tracks.size()])
	for side in tracks.size():
		var track: PackedFloat64Array=tracks[side]
		params.append(samples.size()/SAMPLE)
		samples.append_array(track)
		# While the engines run, the ribbon reaches right to the outlet.
		if running and side<outlets.size() and track.size()>=SAMPLE and int(track[-1])==stroke and clock-track[-3]>.001:
			var outlet: Vector3=outlets[side]
			samples.append_array(PackedFloat64Array([outlet.x,outlet.y,outlet.z,clock,strength,stroke]))
	params.append(samples.size()/SAMPLE)
	var built: Array=Accel.trail_mesh(samples,params)
	if built[3].is_empty():return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=built[0];arrays[Mesh.ARRAY_COLOR]=built[1];arrays[Mesh.ARRAY_TEX_UV]=built[2];arrays[Mesh.ARRAY_INDEX]=built[3]
	ribbons.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	ribbons.surface_set_material(0,material)
