extends MultiMeshInstance3D
## Small fish: schools, loose groups and single fish swimming through the
## open water round the submarine, each fleeing as the hull comes near. Art
## direction only, in one draw (small_fish.gdshader); they are not actors,
## cannot be caught and never touch the simulation or its random numbers.
##
## Each slot keeps a home in a block of water that repeats round the hull,
## as the distant plankton does round the camera, and wanders slowly about
## it. The blocks are anchored in the open world: fish stay put in the water
## while the hull passes, and turning the camera never brings one in or out
## of being. A block changes only beyond the distance its fish fade out at.
##
## Which fish a block holds follows fishing grounds: a smooth field across
## the open world, some hundreds of metres to a feature, that makes some
## stretches of water rich and others nearly empty, and gives each ground a
## species of its own for most of its schools. The same water always holds
## the same fish, and they thin out or gather gradually along a route
## instead of coming and going at random.
##
## Only the slots that can be seen are drawn: the instances of the others are
## left out of the batch, so empty water costs the GPU nothing. Phones and
## browsers keep fewer, smaller schools. Each frame's swimming and fleeing is
## worked out by Accel.fish_update, compiled where the platform has it.

enum {SCHOOL,GROUP,SINGLE}
## Slots of each kind: schools of tiny to small fish, loose groups whose
## fish swim each their own way, and single fish (at most 128 in all), with
## the smallest and largest school; the second set is for handheld devices.
const KIND_SLOTS := [[40,28,40],[24,16,24]]
const SCHOOL_SIZES := [Vector2i(8,36),Vector2i(6,20)]
## Small fish are seen only close by, so the smaller kinds repeat in smaller
## blocks of water and fade out sooner (REACH, in metres from the hull). The
## blocks are wide enough that even a single fish fades in some way off.
const PERIODS := [Vector3(220.0,64.0,220.0),Vector3(140.0,48.0,140.0),Vector3(100.0,40.0,100.0)]
const WANDERS := [Vector3(18.0,3.0,18.0),Vector3(10.0,2.5,10.0),Vector3(5.0,2.0,5.0)]
const REACH := [76.0,50.0,36.0]
## Species (small_fish.gdshader): 0 sardine, 1 bream, 2 needlefish,
## 3 grouper, 4 bannerfish, 5 redfish, 6 neon, 7 lanternfish. Each kind
## draws from its own list; redfish and lanternfish grow commoner deeper.
const SPECIES := [[0,0,0,1,1,6,6,2],[1,1,2,4,4,6,3,0],[2,3,3,4,4,1,0,6]]
const DEEP_SPECIES := [[5,7,7],[5,5,7],[5,5,3]]
## Fishing grounds: the size of a ground in metres, the share of a ground's
## slots of each kind that take its own species, and the fewest fish a
## barren stretch keeps.
const GROUND := 480.0
const LOCAL_SPECIES := .7
const BARREN := .15
## Station modules the fish keep clear of, refreshed this often in seconds,
## and only those this near the camera.
const OBSTACLE_REFRESH := .5
const OBSTACLE_MARGIN := 4.0
const OBSTACLE_RANGE := 140.0
## Floats per instance in the MultiMesh buffer: a 3x4 transform, then the
## custom data.
const STRIDE := 16
const Accel = preload("res://native/accel.gd")

var material := ShaderMaterial.new()
var data := Image.create_empty(4,128,false,Image.FORMAT_RGBAF)
var data_texture := ImageTexture.create_from_image(data)
var kinds := PackedInt32Array()
var counts := PackedInt32Array()
## Every slot's numbers in one array, as Accel.fish_update reads and returns
## them (layout at Accel.FISH_SLOT): how its fish swim and flee, which block
## it is in and where it was last drawn.
var state := PackedFloat64Array()
## The tables below, as Accel.fish_update reads them.
var tables := PackedFloat64Array()
## Each slot's instances, ready to copy into the batch.
var chunks: Array[PackedFloat32Array] = []
var obstacles: Array[AABB] = []
## The same boxes as their corners, as Accel.fish_update reads them.
var obstacle_corners := PackedFloat64Array()
var obstacles_at := -INF
## Each station root's module boxes, kept while the root stays where it is.
var root_boxes := {}
var last_hull := Vector3.INF
var hull_motion := Vector3.ZERO
const TURN_RATE := 2.4 # radians per second
var headings := PackedVector3Array()

func _init() -> void:
	var handheld := OS.has_feature("mobile") or OS.has_feature("web")
	name="SmallFish"
	top_level=true;visible=false
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material.shader=preload("res://native/presentation/small_fish.gdshader")
	material.set_shader_parameter("school_data",data_texture)
	var body := fish_mesh();body.surface_set_material(0,material)
	var rng := RandomNumberGenerator.new();rng.seed=731149
	var slots: Array=KIND_SLOTS[1 if handheld else 0]
	var sizes: Vector2i=SCHOOL_SIZES[1 if handheld else 0]
	var total := 0
	for kind in slots.size():
		for i in slots[kind]:
			var slot := kinds.size()
			var count := 1;var length := rng.randf_range(.15,.7);var spread := 0.0
			if kind==SCHOOL:
				count=rng.randi_range(sizes.x,sizes.y)
				# Bigger schools are of smaller fish.
				length=lerpf(.4,.14,float(count-sizes.x)/(sizes.y-sizes.x))*rng.randf_range(.85,1.15);spread=.15
			elif kind==GROUP:
				count=rng.randi_range(3,7);length=rng.randf_range(.25,.6);spread=.3
			kinds.append(kind);counts.append(count)
			var home: Vector3=Vector3(rng.randf(),rng.randf(),rng.randf())*PERIODS[kind]
			var rate: Vector3=Vector3(rng.randf_range(.035,.065),rng.randf_range(.05,.09),rng.randf_range(.035,.065))*(.7 if kind==SINGLE else 1.0)
			var phase: Vector3=Vector3(rng.randf(),rng.randf(),rng.randf())*TAU
			var radius: float=(.9+.55*sqrt(count))*length*2.0 if kind==SCHOOL else (rng.randf_range(4.0,9.0) if kind==GROUP else 0.0)
			# Small fish dart slower than large ones, never as fast as a hull.
			var dash: float=clampf(3.0+10.0*length,3.5,9.0)*rng.randf_range(.85,1.15)
			var numbers := PackedFloat64Array([kind,count,home.x,home.y,home.z,rate.x,rate.y,rate.z,phase.x,phase.y,phase.z,radius,dash])
			numbers.resize(Accel.FISH_SLOT)
			for axis in 3:numbers[21+axis]=Accel.FISH_UNKNOWN
			state.append_array(numbers)
			var chunk := PackedFloat32Array()
			for f in count:
				# An identity transform, then the slot, seed, length in metres
				# and whether the fish swims its own way.
				chunk.append_array(PackedFloat32Array([1,0,0,0,0,1,0,0,0,0,1,0,slot,rng.randf(),length*rng.randf_range(1.0-spread,1.0+spread),0.0 if kind==SCHOOL else 1.0]))
			chunks.append(chunk);total+=count
	headings.resize(kinds.size())
	for period: Vector3 in PERIODS:tables.append_array(PackedFloat64Array([period.x,period.y,period.z]))
	for wander: Vector3 in WANDERS:tables.append_array(PackedFloat64Array([wander.x,wander.y,wander.z]))
	for reach: float in REACH:tables.append(reach)
	for list: Array in SPECIES:
		for species: int in list:tables.append(species)
	for list: Array in DEEP_SPECIES:
		for species: int in list:tables.append(species)
	tables.append_array(PackedFloat64Array([GROUND,LOCAL_SPECIES,BARREN]))
	var school := MultiMesh.new()
	school.transform_format=MultiMesh.TRANSFORM_3D;school.use_custom_data=true;school.mesh=body
	school.instance_count=total
	multimesh=school
	redraw()
	# The vertex shader places every fish within reach of the hull.
	custom_aabb=AABB(-Vector3(140,140,140),Vector3(280,280,280))

static func fish_mesh() -> ArrayMesh:
	"""A one-metre fish along +z, snout forward: a laterally flattened body,
	a forked tail and a dorsal fin. COLOR.r runs from the snout (0) to the
	tail's tip (1), which the shader bends; COLOR.g marks the fins."""
	var stations := [0.0,.06,.16,.3,.45,.6,.72,.78]
	var heights := [0.0,.07,.11,.125,.115,.085,.05,.03]
	var sides := 8
	var points := PackedVector3Array();var normals := PackedVector3Array();var colors := PackedColorArray();var faces := PackedInt32Array()
	for ring in stations.size():
		var z: float=.5-stations[ring]
		var h: float=heights[ring];var w: float=h*.45
		var before: float=heights[maxi(ring-1,0)];var after: float=heights[mini(ring+1,stations.size()-1)]
		var slope: float=(after-before)/maxf(stations[mini(ring+1,stations.size()-1)]-stations[maxi(ring-1,0)],.001)
		for side in sides:
			var angle := TAU*side/sides
			points.append(Vector3(cos(angle)*w,sin(angle)*h,z))
			normals.append(Vector3(cos(angle)/.45,sin(angle),slope).normalized())
			colors.append(Color(stations[ring],0,0))
	for ring in stations.size()-1:
		for side in sides:
			var a: int=ring*sides+side;var b: int=ring*sides+(side+1)%sides
			faces.append_array([a,b,a+sides,b,b+sides,a+sides])
	# The peduncle's open end is hidden by the tail fin.
	var fin := func(corners: Array) -> void:
		for corner in corners:
			faces.append(points.size())
			points.append(corner);normals.append(Vector3.RIGHT);colors.append(Color(.5-corner.z,1,0))
	var root: float=.5-stations[-1]
	fin.call([Vector3(0,.035,root),Vector3(0,.17,-.5),Vector3(0,0,-.41)])
	fin.call([Vector3(0,.035,root),Vector3(0,0,-.41),Vector3(0,-.035,root)])
	fin.call([Vector3(0,-.035,root),Vector3(0,0,-.41),Vector3(0,-.17,-.5)])
	fin.call([Vector3(0,.118,.18),Vector3(0,.2,.02),Vector3(0,.085,-.12)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func richness(x: float, z: float) -> float:
	"""How full of fish the open water is at (x, z) in metres, from BARREN to
	1: smooth value noise over GROUND-sized cells, so neighbouring blocks
	hold much the same and a route passes from rich water to poor gradually."""
	return Accel.richness(x,z,GROUND,BARREN)

## A slot as last drawn: its centre round the camera and its presence.
func place(slot: int) -> Vector4:
	var s := slot*Accel.FISH_SLOT
	return Vector4(state[s+26],state[s+27],state[s+28],state[s+29])
## Whether the slot's block holds fish, and whether its fish are drawn.
func holds_fish(slot: int) -> bool:return state[slot*Accel.FISH_SLOT+24]==1.0
func is_drawn(slot: int) -> bool:return state[slot*Accel.FISH_SLOT+25]==1.0
func flight_offset(slot: int) -> Vector3:
	var s := slot*Accel.FISH_SLOT
	return Vector3(state[s+15],state[s+16],state[s+17])
func drawn_slots() -> PackedByteArray:
	var result := PackedByteArray()
	for slot in kinds.size():result.append(1 if is_drawn(slot) else 0)
	return result
func forget_block(slot: int) -> void:
	"""The slot is placed afresh on the next update, as on entering a block."""
	state[slot*Accel.FISH_SLOT+21]=Accel.FISH_UNKNOWN
	headings[slot]=Vector3.ZERO

func set_obstacles(boxes: Array) -> void:
	obstacles.assign(boxes);obstacle_corners.clear()
	for box: AABB in obstacles:obstacle_corners.append_array(PackedFloat64Array([box.position.x,box.position.y,box.position.z,box.end.x,box.end.y,box.end.z]))

func refresh_obstacles(roots: Array, clock: float, near := Vector3.INF) -> void:
	"""The station modules close enough to matter, as world boxes."""
	if absf(clock-obstacles_at)<OBSTACLE_REFRESH:return
	obstacles_at=clock
	var near_boxes: Array[AABB]=[]
	var seen := {}
	for root in roots:
		if not (root is Node3D and is_instance_valid(root)):continue
		var id: int=root.get_instance_id();seen[id]=true
		var kept: Array=root_boxes.get(id,[])
		# A station stands still; walk its modules again only if it moves.
		if kept.is_empty() or kept[0]!=root.global_transform:
			var boxes: Array[AABB]=[]
			collect_boxes(root,boxes)
			kept=[root.global_transform,boxes];root_boxes[id]=kept
		for box: AABB in kept[1]:
			if not near.is_finite() or box.grow(OBSTACLE_RANGE).has_point(near):near_boxes.append(box)
	for id in root_boxes.keys():
		if not seen.has(id):root_boxes.erase(id)
	set_obstacles(near_boxes)

func collect_boxes(node: Node, boxes: Array[AABB]) -> void:
	if node is MeshInstance3D and node.is_visible_in_tree():
		var box: AABB=node.global_transform*node.get_aabb()
		boxes.append(box.grow(OBSTACLE_MARGIN))
	for child in node.get_children():collect_boxes(child,boxes)

func redraw() -> void:
	"""The batch holds the drawn slots' fish, first to last; the rest of it
	stays empty and is not drawn."""
	var buffer := PackedFloat32Array()
	var count := 0
	for slot in kinds.size():
		if is_drawn(slot):buffer.append_array(chunks[slot]);count+=counts[slot]
	buffer.resize(multimesh.instance_count*STRIDE)
	multimesh.buffer=buffer
	multimesh.visible_instance_count=count

func steer_schools(rows: PackedFloat32Array, seconds: float) -> void:
	# Both accelerators supply instantaneous velocities. Keep the formation's
	# frame stable through stops and reversals without changing its path.
	var limit := TURN_RATE*minf(seconds,.1)
	for slot in kinds.size():
		if kinds[slot]!=SCHOOL:break
		if not is_drawn(slot):
			headings[slot]=Vector3.ZERO
			continue
		var r := slot*16+4
		var velocity := Vector3(rows[r],rows[r+1],rows[r+2])
		var flat := Vector3(velocity.x,0,velocity.z)
		var heading := headings[slot]
		if heading.is_zero_approx():
			heading=flat.normalized() if flat.length()>.05 else Vector3.FORWARD
		elif flat.length()>.05:
			var angle := heading.signed_angle_to(flat,Vector3.UP)
			heading=heading.rotated(Vector3.UP,clampf(angle,-limit,limit)).normalized()
		headings[slot]=heading
		# Keep a forward component even when the school is drifting vertically.
		var speed := maxf(flat.length(),.45)
		rows[r]=heading.x*speed
		rows[r+1]=clampf(velocity.y,-.5*speed,.5*speed)
		rows[r+2]=heading.z*speed

func update(seconds: float, clock: float, eye: Array, drift: Vector3, current: Vector3, camera_position: Vector3, hull: Vector3, depth: float) -> void:
	"""eye is the camera in the open world as doubles (abyss.absolute_eye)."""
	global_transform=Transform3D(Basis.IDENTITY,camera_position)
	# The hull's velocity, eased; a region change moves it by far more.
	if seconds>0.0:
		var moved: Vector3=(hull-last_hull)/seconds if last_hull.is_finite() else Vector3.ZERO
		if moved.length()>400.0:moved=hull_motion
		hull_motion=hull_motion.lerp(moved,1.0-exp(-seconds*6.0))
		last_hull=hull
	var near_hull := hull-camera_position
	# The hull in the open world: the blocks repeat round it, not round the
	# camera, so a camera swinging round the hull shows the same fish.
	var anchor := [float(eye[0])+near_hull.x,float(eye[1])+near_hull.y,float(eye[2])+near_hull.z]
	var pace := hull_motion.length()
	var path := hull_motion/pace if pace>.5 else Vector3.ZERO
	# Fewer fish in the deep, and more of them red or dark.
	var deep := clampf((depth-15000.0)/15000.0,0.0,1.0)
	var density := lerpf(1.0,.7,deep)
	var params := PackedFloat64Array([seconds,clock,anchor[0],anchor[1],anchor[2],drift.x,drift.y,drift.z,current.x,current.y,current.z,
		near_hull.x,near_hull.y,near_hull.z,pace,path.x,path.y,path.z,deep,density,camera_position.x,camera_position.y,camera_position.z,kinds.size()])
	params.append_array(tables)
	params.append(obstacles.size());params.append_array(obstacle_corners)
	var result: Array=Accel.fish_update(state,params)
	state=result[0]
	steer_schools(result[1],seconds)
	if result[2][0]>0.0:redraw()
	data.set_data(data.get_width(),data.get_height(),false,Image.FORMAT_RGBAF,result[1].to_byte_array())
	data_texture.update(data)
	material.set_shader_parameter("hull",near_hull)
	material.set_shader_parameter("hull_motion",hull_motion)
	material.set_shader_parameter("clock",clock)
