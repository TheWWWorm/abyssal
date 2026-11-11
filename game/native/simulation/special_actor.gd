extends "res://native/simulation/npc.gd"
## The water's other things, as the phone game keeps them: mines (d) that
## bob at their moorings and arm when a ship comes within thirty metres,
## going off two seconds later; debris (ci) of random size and set; supply
## capsules (df) that rise toward the surface and launch again from the
## station once they leave the encounter; and freighters (cf), long hulls
## that wake when anyone comes within five hundred metres and blow up in a
## staggered chain when they die.
var kind := "debris"
var moving := false
var timer := 0
var acceleration := 0
var trigger_delta: Array=[0,0,0]
var mine_yaw := 0
var animation_range: Array=[]
## The mine's mooring, and the rise of its bob: the phone game lifted it by
## sin(t)/64 a frame, which over half a cycle at its frame rate comes to
## about thirteen metres.
var mooring: Array=[]
const BOB_RISE := 632
const MINE_TRIGGER := 3000
const MINE_FUSE := 2000
const MINE_BLAST := 25
const CAPSULE_CEILING := -75000

func configure_special(type_name: String,id: int,enemy: bool,location: Array,data: Dictionary,source_rng) -> void:
	kind=type_name;model_id=id;original_model_id=id;hostile=enemy;rng=source_rng
	pose.math.sine_table=data.constants.dt["a:[S"];set_position(location)
	capturable=false
	match kind:
		"debris":
			var size: int=4096+rng.next_int(8096);render_scale.fill(size)
			pose.set_euler(location[0],location[1],location[2])
		"capsule":
			# The original's +Y is up; here +Y is depth. Export capsules
			# start along the ascent, nose up, and relaunch above the station.
			origin[1]-=3000
			pose.origin[1]=-rng.next_int(-CAPSULE_CEILING);render_scale.fill(8192)
			pose.set_euler(1024,0,0)
		"mine":
			state=5;animation_range=[0,0];mooring=location.duplicate()

func set_position(location: Array) -> void:
	super.set_position(location)
	if kind=="mine":mooring=location.duplicate()
	for shape in shapes:shape.origin=location.duplicate()

func reset_capsule() -> void:
	state=0;health.enabled=true;pose.origin=origin.duplicate();acceleration=0
	health.hull=health.max_hull

func detonate() -> void:
	# The blast reaches the ship that set it off if it is still within thirty
	# metres. The phone game compared the signed offsets, so a ship that fled
	# to the mine's far side on every axis was hit from any distance; the
	# cube here is the trigger's own, so outrunning the two-second fuse
	# escapes the blast whichever way the ship turns.
	if target!=null and within(trigger_delta,[0,0,0],MINE_TRIGGER):target.health.damage(MINE_BLAST)
	state=999;health.enabled=false;events.append("killed")

func capture(_session) -> bool:
	if kind=="mine":detonate()
	return true

func advance(delta_ms: int) -> void:
	match kind:
		"mine":advance_mine(delta_ms)
		"capsule":advance_capsule(delta_ms)
		"freighter":advance_freighter(delta_ms)
		"debris":
			if health.hull<=0 and state not in [3,4]:
				health.enabled=false;state=3;events.append("debris_destroyed")
			if state==3:
				if not has_explosion or explosion_ms>explosion_duration:state=4
				else:explosion_ms+=delta_ms

func advance_capsule(delta_ms: int) -> void:
	if health.hull<=0 and state not in [3,4]:
		health.enabled=false;state=3;events.append("capsule_destroyed")
	match state:
		0:
			# Accelerate toward shallower water, then launch the next capsule.
			pose.origin[1]-=delta_ms+acceleration;acceleration+=1
			if pose.origin[1]<CAPSULE_CEILING:reset_capsule()
		3:
			if not has_explosion or explosion_ms>explosion_duration:state=4
			else:explosion_ms+=delta_ms
		4:
			# A supply capsule that is lost is replaced by the station's next.
			# A marked capsule (the raid's targets) stays destroyed: the
			# original relaunched it the next frame too, so its "all marked
			# capsules down" test could only pass in that one frame and the
			# raid's count never rose. One that escapes still comes round again.
			if not hostile:reset_capsule()

func advance_freighter(delta_ms: int) -> void:
	if moving and state not in [3,4]:
		pose.advance(delta_ms)
		for shape in shapes:shape.origin=pose.origin.duplicate();shape.basis=pose.basis()
	if health.hull<=0 and state not in [3,4]:
		health.enabled=false;state=3;events.append("killed")
	if state==5:
		target=null
		for actor in targets:
			if actor.health.enabled and within(origin,actor.pose.origin,NOTICE_DISTANCE):
				target=actor;target_position=actor.pose.origin.duplicate();break
		if within(target_position,origin,NOTICE_DISTANCE):activate()
	elif state==3:
		if not has_explosion or explosion_ms>explosion_duration:state=4
		else:explosion_ms+=delta_ms

func advance_mine(delta_ms: int) -> void:
	if state==4:return
	if state not in [3,4,999]:
		if not targets.is_empty():
			var found := 0
			target=null
			for index in targets.size():
				if not targets[index].health.enabled:continue
				trigger_delta=Math.subtracted(pose.origin,targets[index].pose.origin)
				if state==1 or not within(trigger_delta,[0,0,0],MINE_TRIGGER):continue
				state=1;animation_range=[1,1];timer=0;health.hull=health.max_hull;found=index;break
			target=targets[found]
		if health.hull<=0 and state not in [5,3,4]:
			health.enabled=false;state=3;timer=0;events.append("killed")
	timer+=delta_ms
	if not mooring.is_empty():
		pose.origin[0]=mooring[0];pose.origin[2]=mooring[2]
		pose.origin[1]=mooring[1]-roundi(BOB_RISE*(1.0-cos(timer*TAU/4096.0)))
	match state:
		0:state=5
		5:health.hull=health.max_hull
		1:
			# Armed: it spins a full turn over its two-second fuse.
			timer+=delta_ms;mine_yaw+=delta_ms<<1;pose.set_euler(0,-mine_yaw,0)
			if timer>MINE_FUSE:detonate()
		999:
			for axis in 3:render_scale[axis]=Math.product(render_scale[axis],2048)
			mine_yaw+=delta_ms<<1;pose.set_euler(0,-mine_yaw,0)
			if not has_explosion or explosion_ms>explosion_duration:state=4;health.hull=0
			else:explosion_ms+=delta_ms
		3:
			timer+=delta_ms
			if timer>2000:state=4;health.hull=0

func contains(point: Array) -> bool:
	if kind!="freighter" or state==4:return false
	return shapes.any(func(shape):return shape.contains(point))

func avoidance_normal(point: Array) -> Array:
	if kind!="freighter":return super.avoidance_normal(point)
	# cf.b uses dp.a: steer radially away from the hull's centre. bb adds
	# a small world-x bias, giving a hull at the exact centre a way out.
	var away: Vector3=(Math.vector(point)-Math.vector(pose.origin)).normalized()*4096
	return Math.array(away+Vector3(100,0,0))
