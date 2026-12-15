extends SceneTree
const Session = preload("res://native/simulation/session.gd")
const World = preload("res://native/simulation/world.gd")
const Timeline = preload("res://native/simulation/timeline.gd")
var data: Dictionary
var failures := 0
func expect(ok: bool, why: String) -> void:
	if not ok: failures+=1; push_error(why)
func clear_ambient(world) -> void:
	# Controlled travel fixture: terrain, pressure and player movement remain live.
	for actor in world.region.enemies+world.region.friends:
		actor.health.hull=0; actor.health.enabled=false; actor.state=4
func traveler(station_id: int=0, armour: int=-1):
	var session := Session.new(); session.new_game(data,"Sustained travel",91)
	while session.campaign.chapter<48: session.campaign.next_chapter(session.counters)
	if armour>=0:
		for item in session.ship.equipment.duplicate():
			if item!=null and item.kind==4: session.ship.remove(item)
		session.ship.equip(session.make_equipment(armour))
	session.campaign.primary.kind=-1; session.prepare_station(station_id)
	# Retain the compact atlas for the fixed-duration multi-leg regression.
	var world := World.new();world.spacing_meters=400;world.configure(session);world.depart();clear_ambient(world)
	return world
func _initialize() -> void:
	data=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var manual=traveler();manual.region.player.pose.origin=[0,0,60000]
	manual.cycle_speed();var manual_time: int=manual.session.elapsed_ms
	manual.advance(.04,{"yaw":1,"throttle":1})
	expect(manual.speed==2 and manual.session.elapsed_ms-manual_time==80 and not manual.autopilot,"Manual steering and throttle retain two fixed ticks at 2x")
	manual.cycle_speed();expect(manual.speed==1,"Manual time cycles back to 1x")
	var slide=traveler();slide.region.player.pose.origin=[0,0,60000];slide.fly_to([900000,0,900000])
	expect(slide.autopilot,"A plotted course engages before the strafe test")
	slide.advance(.04,{"strafe":1})
	expect(not slide.autopilot,"Sliding sideways counts as manual control and drops the course")
	slide.dispose()
	manual.region.player.pose.origin=manual.region.gates[0].duplicate();manual.fly_to([900000,0,900000]);manual.update_gates(1000)
	expect(manual.gate_time[0]==0,"Passing a gate on an unrelated route does not open it")
	manual.fly_to_gate(0);manual.update_gates(1000)
	expect(manual.gate_time[0]>=manual.GATE_OPEN_MS,"Explicit gate navigation opens the intended gate")
	manual.dispose()
	# Original co.a(III): 150 m along each axis, with strict boundaries.
	var station_body=preload("res://native/simulation/station_body.gd").new()
	for axis in 3:
		for sign in [-1,1]:
			var point: Array=[0,0,0];point[axis]=sign*14999
			expect(station_body.can_dock(point),"A point just inside an original docking face is accepted")
			point[axis]=sign*15000
			expect(not station_body.can_dock(point),"The original docking boundary is strict on every face")
			point[axis]=sign*15500
			expect(not station_body.can_dock(point),"The remake's former 160 m spherical extension is gone")
	expect(station_body.can_dock([14999,14999,14999]),"Original docking cube corners remain usable beyond a 150 m radial distance")
	# After the story station zero has only stationary algae.
	var docking=traveler(1)
	var berth: Array=[]
	for x in [-14000,-7000,0,7000,14000]:
		for z in [-14000,-7000,0,7000,14000]:
			if docking.region.station.can_dock([x,0,z]):berth=[x,0,z];break
		if not berth.is_empty():break
	expect(not berth.is_empty(),"Station has a clear docking point")
	if not berth.is_empty():
		docking.region.player.pose.origin=berth
		var flight=docking.region
		flight.visual_events.append({"duration":1000,"time":flight.elapsed_ms})
		expect(docking.route_to(docking.session.station_id),"Autopilot can target the current station")
		docking.update_autopilot()
		expect(docking.session.docked and not docking.autopilot,"Autopilot docks automatically when the berth is in range")
		expect(docking.region!=flight and docking.region.visual_events.is_empty(),"Docking discards in-flight effects")
		var draws: int=docking.session.rng.state
		var time: int=docking.session.elapsed_ms
		var positions: Array=docking.region.creatures.map(func(c):return c.pose.origin.duplicate())
		for i in 10:docking.advance_docked(.1)
		expect(positions!=docking.region.creatures.map(func(c):return c.pose.origin),"Wildlife swims after a live docking")
		expect(draws==docking.session.rng.state and time==docking.session.elapsed_ms,"Berth time leaves campaign time and random draws alone")
	docking.dispose()
	# Touching the station's hull on docking autopilot docks, as in the
	# original, wherever the hangar door is.
	var bump=traveler()
	expect(bump.route_to(bump.session.station_id),"Docking autopilot engages for the bump test")
	bump.berth=[0,0,900000];bump.berth_lead=[0,0,906000]
	var touching: Array=[]
	for x in range(-60000,60001,1500):
		for z in range(-60000,60001,1500):
			bump.region.player.pose.origin=[x,0,z]
			if bump.touching_station() and not bump.region.station.can_dock([x,0,z]):touching=[x,0,z];break
		if not touching.is_empty():break
	expect(not touching.is_empty(),"The station's hull can be touched outside its docking box")
	if not touching.is_empty():
		bump.region.player.pose.origin=touching;bump.update_autopilot()
		expect(bump.session.docked,"Docking autopilot docks on touching the station's hull")
	bump.dispose()
	# br.a docks a station autopilot on entering the docking box (cy.b), so a
	# ship arriving from behind the hangar is not taken round to its door.
	var behind=traveler()
	var reach: int=behind.region.station.extent
	behind.berth=[0,0,reach];behind.berth_lead=[0,0,reach+6000]
	behind.region.player.pose.origin=[0,0,-reach-30000]
	expect(behind.route_to(behind.session.station_id),"Docking autopilot engages behind the station")
	behind.update_autopilot()
	expect(not behind.approach_path.is_empty() and behind.approach_path[-1]!=behind.berth,"From behind, autopilot runs straight into the docking box")
	var farthest: int=behind.region.player.pose.origin[2]
	for tick in 3000:
		if behind.session.docked or not behind.autopilot:break
		behind.advance(.04);farthest=maxi(farthest,behind.region.player.pose.origin[2])
	expect(behind.session.docked and farthest<0,"Autopilot docks from behind without rounding the station (furthest z %d)"%farthest)
	behind.dispose()
	var ahead=traveler()
	reach=ahead.region.station.extent
	ahead.berth=[0,0,reach];ahead.berth_lead=[0,0,reach+6000]
	ahead.region.player.pose.origin=[0,0,reach+40000]
	ahead.route_to(ahead.session.station_id);ahead.update_autopilot()
	expect(not ahead.approach_path.is_empty() and ahead.approach_path[-1]==ahead.berth,"In front of the hangar, autopilot still lines up on its door")
	ahead.dispose()
	# The fifth chapter flees Gosu and the sixth returns to it (br.a: 292, 291).
	var story=traveler()
	story.session.campaign.chapter=5
	expect(story.dock_denial()==(story.session.text(292) if story.session.station_id==0 else ""),"Chapter five refuses docking only at Gosu")
	story.session.campaign.chapter=6
	expect(story.dock_denial()==("" if story.session.station_id==0 else story.session.text(291)),"Chapter six refuses docking away from Gosu")
	story.dispose()
	# A route outlives manual control so it can be resumed.
	var resume=traveler()
	var away: int=1 if resume.session.station_id!=1 else 2
	expect(resume.route_to(away) and resume.resume_destination==away,"A route records its destination for resuming")
	resume.advance(.04,{"yaw":1})
	expect(not resume.autopilot and resume.resume_destination==away,"Manual control keeps the route on offer")
	expect(resume.route_to(resume.resume_destination) and resume.autopilot and resume.destination==away,"The route resumes")
	resume.region.pressure_hold=true;resume.region.player.depth=resume.session.ship.maximum_depth+2000
	resume.region.pressure(1000)
	expect(resume.region.pressure_ms==0,"Depth exposure waits while a departure shot plays")
	resume.region.pressure_hold=false;resume.region.pressure(1000)
	expect(resume.region.pressure_ms==1000,"Depth exposure counts once control returns")
	resume.dispose()
	var collision=traveler()
	var actor=preload("res://native/simulation/npc.gd").new()
	actor.health.configure(100,0,0);actor.model_id=0;actor.radius=2000;actor.pose.origin=[0,0,70000]
	collision.region.friends.append(actor)
	collision.region.player.pose.origin=[0,0,60000];collision.update_collision_bodies()
	expect(collision.ship_collisions and collision.active_collision_bodies.has(actor),"Vessels turn the player away by default")
	collision.ship_collisions=false;collision.update_collision_bodies()
	expect(not collision.active_collision_bodies.has(actor),"Explicitly disabling ship contact removes vessels from steering")
	collision.region.player.pose.origin=[0,0,80000];collision.resolve_body_contact([0,0,60000])
	expect(collision.region.player.pose.origin==[0,0,80000] and not collision.region.player.contact,"Disabled ship contact cannot stop or carry the player")
	collision.ship_collisions=true;collision.update_collision_bodies()
	expect(not actor.shapes.is_empty() and collision.active_collision_bodies.has(actor),"Enabled ship contact adds a live vessel to steering avoidance")
	collision.region.player.pose.origin=[0,0,70000];collision.region.player.pose.face([0,0,4096])
	var hull_before: int=collision.region.player.health.hull
	collision.region.player.advance(40)
	expect(collision.region.player.contact and collision.region.player.pose.forward[0]!=0,"Enabled ship contact turns the player away as the original does")
	expect(collision.region.player.health.hull==hull_before,"Vessel contact adds no ramming damage")
	# A freighter's avoidance box turns with it: heading along x, its length lies
	# along x, and the water thirty metres off its beam is open. Far below
	# the station, so only the freighter is there to meet.
	var tanker=preload("res://native/simulation/special_actor.gd").new()
	var at:=func(x: int, z: int) -> Array: return [x,150000,z]
	tanker.kind="freighter";tanker.model_id=11;tanker.health.configure(100,0,0);tanker.pose.origin=at.call(0,0);tanker.pose.face([4096,0,0])
	var hull=preload("res://native/simulation/collision_shape.gd").new();hull.half_size=preload("res://native/simulation/region_setup.gd").FREIGHTER_HULL_HALF.duplicate();tanker.shapes=[hull]
	collision.region.friends=[tanker];collision.region.player.pose.origin=at.call(0,3000);collision.update_collision_bodies()
	expect(not collision.collides_station(at.call(0,0)),"The freighter test water is clear of the station")
	expect(tanker.contains(at.call(5000,0)) and not tanker.contains(at.call(0,3000)),"Freighter steering contact follows the vessel's heading")
	var contact_normal: Array=tanker.avoidance_normal(at.call(5000,500))
	expect(contact_normal[0]>4000 and contact_normal[2]>300,"Freighter contact steers away from its centre, not only its nearest face")
	tanker.dormant();collision.update_collision_bodies()
	expect(collision.active_collision_bodies.has(tanker),"An intact dormant freighter keeps its steering contact")
	check_freighter_steering(collision,tanker)
	tanker.activate();collision.region.player.pose.origin=at.call(0,3000)
	collision.region.player.contact=false;collision.resolve_body_contact(at.call(0,3500))
	expect(collision.region.player.pose.origin==at.call(0,3000) and not collision.region.player.contact,"Beside a freighter heading across the world's z axis the water is open")
	collision.region.player.pose.origin=at.call(5000,0);collision.resolve_body_contact(at.call(9000,0))
	expect(collision.region.player.pose.origin==at.call(5000,0) and not collision.region.player.contact,"A moving freighter never causes hard positional correction")
	collision.region.player.pose.origin=at.call(0,1500);collision.resolve_body_contact(at.call(0,1500))
	var caught: Array=collision.region.player.pose.origin
	expect(caught==at.call(0,1500),"An overlapping freighter cannot displace a submarine across its depth limit")
	collision.ship_collisions=false;collision.update_collision_bodies()
	expect(not collision.active_collision_bodies.has(tanker),"Disabling ship contact removes an existing freighter from steering avoidance")
	collision.region.friends=[actor]
	var neighbor_id:=1
	var anchor: Array=collision.station_origin(collision.session.station_id)
	var neighbor_origin: Array=collision.station_origin(neighbor_id)
	collision.region.player.pose.origin=[neighbor_origin[0]-anchor[0],neighbor_origin[1]-anchor[1],neighbor_origin[2]-anchor[2]+10000]
	collision.update_collision_bodies()
	expect(collision.physical_neighbors.has(neighbor_id) and collision.active_collision_bodies.has(collision.physical_neighbors[neighbor_id]),"A streamed neighboring station has simulation collision")
	if collision.physical_neighbors.has(neighbor_id):
		var shape=collision.physical_neighbors[neighbor_id].shapes[0]
		var center: Array=[shape.origin[0]+shape.offset[0],shape.origin[1]+shape.offset[1],shape.origin[2]+shape.offset[2]]
		expect(collision.collides_station(center),"Shots hit the neighboring station's modules")
		var approach: Array=[center[0]+shape.half_size[0]+collision.region.player.radius+2000,center[1],center[2]]
		var crossing: Array=[center[0]-shape.half_size[0]-collision.region.player.radius-2000,center[1],center[2]]
		collision.region.player.pose.origin=crossing
		collision.resolve_body_contact(approach)
		expect(collision.region.player.pose.origin!=crossing and collision.region.player.contact,"A fast step cannot cross a neighboring station")
	var wall=preload("res://native/simulation/collision_shape.gd").new()
	wall.half_size=[1000,1000,1000]
	collision.region.station.shapes=[wall]
	var fish=collision.region.creatures[0];fish.constrained=false;fish.towing=false;fish.stationary=false
	fish.pose.origin=[0,0,0];collision.region.creatures=[fish]
	collision.keep_wildlife_outside_station([[3000,0,0]])
	expect(fish.pose.origin==[3000,0,0],"A fish fleeing into a station wall stays at its last free position")
	collision.dispose()
	var navigation=preload("res://native/simulation/station_navigation.gd")
	var obstruction:=AABB(Vector3(40000,-4000,-10000),Vector3(20000,8000,20000))
	var detour: Array=navigation.cruise_detour(Vector3.ZERO,Vector3(100000,0,0),[obstruction],-20000,20000)
	expect(detour.size()==2,"A station across the cruise route produces a vertical bypass")
	var previous:=Vector3.ZERO
	for point in detour+[Vector3(100000,0,0)]:
		expect(obstruction.intersects_segment(previous,point)==null,"Every cruise bypass segment clears the entire station")
		previous=point
	var below: Array=navigation.cruise_detour(Vector3.ZERO,Vector3(100000,0,0),[obstruction],-1000,20000)
	expect(not below.is_empty() and below[0].y>obstruction.end.y,"Pressure ceiling selects the lower bypass")
	var bypass_slow=traveler();var bypass_fast=traveler()
	for journey in [bypass_slow,bypass_fast]:
		journey.region.player.pose.origin=[0,0,60000];journey.fly_to([0,0,800000])
		var anchor3 := World.Math.vector(journey.station_origin(journey.session.station_id))
		journey.avoidance_path=[anchor3+Vector3(30000,0,150000),anchor3+Vector3(30000,0,250000)]
	bypass_fast.speed=16
	for frame in 24:
		bypass_fast.advance(.04)
		for tick in 16:bypass_slow.advance(.04)
		expect(bypass_fast.speed==16,"An intervening station detour preserves the selected 16x speed")
		expect(bypass_fast.region.player.pose.values()==bypass_slow.region.player.pose.values(),"A station bypass at 16x retains the same collision-checked fixed steps as 1x")
	for journey in [bypass_slow,bypass_fast]:journey.dispose()
	var slow=traveler(); var fast=traveler()
	for world in [slow,fast]:
		world.region.player.pose.origin=[0,0,60000]; world.fly_to([0,0,400000])
	for frame in 40:
		fast.speed=16
		var before: int = fast.session.elapsed_ms
		fast.advance(0.04)
		for tick in (fast.session.elapsed_ms-before)/40: slow.advance(0.04)
		expect(fast.region.player.pose.values()==slow.region.player.pose.values(),"Sustained warp preserves fixed-step flight")
		expect(fast.session.rng.state==slow.session.rng.state and fast.session.elapsed_ms==slow.session.elapsed_ms,"Sustained warp preserves time and random sequence")
	expect(fast.session.elapsed_ms>=16000,"Warp equivalence covers more than sixteen seconds of simulation")
	for world in [slow,fast]: world.dispose()
	var course_slow=traveler(169,23); var course_fast=traveler(169,23)
	for world in [course_slow,course_fast]: expect(world.route_to(6),"Course equivalence route is permitted")
	for frame in 32:
		course_fast.speed=16
		var before: int = course_fast.session.elapsed_ms
		course_fast.advance(0.04)
		for tick in (course_fast.session.elapsed_ms-before)/40: course_slow.advance(0.04)
		expect(course_fast.region.player.pose.values()==course_slow.region.player.pose.values(),"Course following has identical flight at 1x and 16x")
		expect(course_fast.region.player.autopilot_target==course_slow.region.player.autopilot_target and course_fast.session.rng.state==course_slow.session.rng.state,"Accelerated course targets preserve tick order and randomness")
	for world in [course_slow,course_fast]: world.dispose()
	# A transmission appearing inside a long frame is an immediate pause boundary.
	var paused=traveler(); paused.region.player.pose.origin=[0,0,60000]; paused.fly_to([0,0,400000]); paused.speed=16
	var line := Timeline.new(); line.kind=5; line.values=[120]; paused.region.timeline=[line]
	paused.advance(0.24)
	expect(paused.region.active_transmission==line and paused.session.elapsed_ms==120,"Transmission stops all remaining substeps in a long frame")
	var position: Array = paused.global_position()
	paused.advance(0.24)
	expect(paused.session.elapsed_ms==120 and paused.global_position()==position,"Unacknowledged transmission holds the simulation")
	paused.region.acknowledge_transmission(); paused.region.events=[]; paused.advance(0.04)
	expect(paused.session.elapsed_ms==160 and paused.speed==1,"Acknowledgement resumes at normal speed without old frame debt")
	paused.dispose()
	var completed=traveler(); completed.region.player.pose.origin=[0,0,60000]; completed.fly_to([0,0,400000]); completed.speed=16
	completed.session.campaign.primary.kind=22; completed.region.elapsed_ms=9960; completed.session.elapsed_ms=9960
	completed.advance(0.24)
	expect(completed.region.pending_mission==completed.session.campaign.primary and completed.session.elapsed_ms==10000+preload("res://native/simulation/region.gd").COMPLETION_DELAY_MS,"Persistent objective completion stops the current accelerated frame, once the completion wait has run")
	completed.dispose()
	var danger=traveler(); danger.region.player.pose.origin=[0,0,60000]; danger.region.player.pose.set_euler(0,0,0); danger.fly_to([0,0,400000]); danger.speed=16
	var hostile=preload("res://native/simulation/npc.gd").new()
	hostile.configure(2,0,true,[0,0,115100],data,48,danger.session.rng); hostile.health.configure(100,0,0); hostile.state=5; hostile.target_position=[-1000000,0,115100]
	danger.region.enemies=[hostile]; danger.advance(0.04)
	expect(danger.speed==2 and danger.session.elapsed_ms==80 and danger.autopilot,"Entering hostile range interrupts warp inside its substep batch")
	danger.dispose()
	# Mission deadlines consume accelerated simulation time, then stop at failure.
	var timed=traveler(); timed.region.player.pose.origin=[0,0,60000]; timed.fly_to([0,0,400000]); timed.speed=16
	timed.region.time_limit=100; timed.advance(0.24)
	expect(timed.region.failed and timed.session.elapsed_ms==120,"Mission deadline stops at the first fixed tick after expiry")
	expect(timed.region.events.filter(func(event): return event.kind=="mission_failed").size()==1,"Deadline emits one failure event")
	timed.dispose()
	# Three complete continuous legs, with live terrain and original ship limits.
	var journey=traveler(); journey.region.player.health.hull=31; journey.session.hull=31
	journey.session.campaign.secondary.jump_limit=10; journey.session.campaign.secondary.jumps=0
	var total_ms := 0
	var departures := 0
	for destination in [113,134,0]:
		if journey.session.docked:
			expect(journey.depart(),"Docked route can depart for the next leg")
			departures+=1;clear_ambient(journey)
			journey.region.player.health.hull=31;journey.session.hull=31
		expect(journey.route_to(destination),"Multi-leg route is inside pressure protection")
		var start: int = journey.session.elapsed_ms
		journey.speed=16
		for tick in 6500:
			journey.advance(0.04)
			if not journey.autopilot or journey.region.failed: break
		expect(journey.session.station_id==destination and not journey.autopilot,"Continuous route reaches station "+str(destination))
		expect(journey.region.player.health.hull<=31 and journey.region.player.health.hull>0,"Travel preserves damage and remains survivable")
		expect(journey.session.elapsed_ms>start,"Each leg consumes simulation time")
		expect(journey.session.campaign.secondary.jumps==departures,"Region entries do not charge extra departures")
		total_ms=journey.session.elapsed_ms; clear_ambient(journey)
	expect(total_ms>120000,"Multi-leg journey covers more than two simulated minutes")
	expect(journey.session.docked,"Multi-leg autopilot finishes in the berth")
	var arrived: int = journey.session.elapsed_ms; journey.advance(0.24)
	expect(journey.session.elapsed_ms==arrived,"Docked journey freezes mission clocks")
	journey.dispose()
	# The original local-target steering drifts vertically over this 19 km
	# course. Actual Crust AMR protection must suffice for the safe destination;
	# expanded pressure limits would conceal the regression.
	var pressure_routes := []
	for leg in [[169,6],[6,169]]:
		var protected=traveler(leg[0],23)
		var state: int = protected.session.rng.state
		expect(protected.route_to(leg[1]),"Long station route is within actual equipment limits")
		for _i in 20: protected.update_course()
		expect(protected.session.rng.state==state,"Course following does not consume gameplay randomness")
		var deepest := 0
		var shallowest := 2147483647
		for frame in 5000:
			if not protected.region.danger(): protected.speed=16
			protected.advance(0.04)
			var depth: int = protected.region.player.depth
			deepest=maxi(deepest,depth); shallowest=mini(shallowest,depth)
			if depth<protected.session.ship.minimum_depth or depth>protected.session.ship.maximum_depth: break
			if not protected.autopilot or protected.region.failed: break
		expect(shallowest>=20000 and deepest<=26800,"Long course remains inside original pressure protection")
		expect(protected.session.station_id==leg[1] and not protected.autopilot and not protected.region.failed,"Protected long course reaches its destination")
		expect(protected.course_start.is_empty() and protected.region.player.autopilot_target==null,"Arrival clears the course follower")
		expect(protected.dock(),"Protected long course permits docking")
		pressure_routes.append({"from":leg[0],"to":leg[1],"minimum":shallowest,"maximum":deepest,"milliseconds":protected.session.elapsed_ms})
		protected.dispose()
	var crossing_ms := 0
	for destination in [29,36]:
		var crossing=traveler(); var r=crossing.region
		# Isolate long-distance terrain avoidance. Expanded protection is a test
		# fixture; the real equipment/pressure gates remain separately covered.
		crossing.session.ship.minimum_depth=500; crossing.session.ship.maximum_depth=50000
		r.dispose(); r.enemies=[]; r.friends=[]; r.creatures=[]; r.fishing=[]; r.weapons=[]; r.loadout.groups=[]
		r.player.collision_groups=[[r.station]]; crossing.attach_geography()
		expect(crossing.route_to(destination),"Long terrain crossing can begin")
		var contacts := 0
		for frame in 40000:
			# Emulate the user re-enabling acceleration after each safe passage.
			if not crossing.region.danger(): crossing.speed=16
			crossing.advance(0.04)
			if crossing.region.player.contact: contacts+=1
			if not crossing.autopilot or crossing.region.failed: break
		expect(contacts==0,"Bottomless ocean route has no hidden terrain collisions")
		expect(crossing.session.station_id==destination and not crossing.autopilot and not crossing.region.failed,"Autopilot crosses open water and reaches station "+str(destination))
		expect(crossing.dock(),"Terrain-crossing arrival permits docking")
		crossing_ms+=crossing.session.elapsed_ms; crossing.dispose()
	print("NATIVE_TRAVEL ",failures," failures; multi-leg simulated milliseconds ",total_ms,"; terrain crossings ",crossing_ms,"; pressure routes ",pressure_routes)
	quit(1 if failures else 0)

func check_freighter_steering(world, tanker) -> void:
	var math=preload("res://native/simulation/fixed_math.gd")
	var player=world.region.player
	var old_origin: Array=tanker.pose.origin.duplicate()
	var center: Array=[0,0,100000]
	tanker.pose.origin=center.duplicate()
	for dormant in [false,true]:
		if dormant:tanker.dormant()
		else:tanker.activate()
		for approach in [[9000,0,0],[0,0,3000]]:
			player.pose.origin=math.added(center,approach)
			player.pose.face(math.scaled(approach,-4096))
			player.set_throttle(100);player.autopilot_target=null
			var hull: int=player.health.hull
			var contacts:=0;var largest_step:=0.0
			for tick in 250:
				var before: Array=player.pose.origin.duplicate()
				world.update_collision_bodies();player.advance(40);world.resolve_body_contact(before)
				if player.contact:contacts+=1
				largest_step=maxf(largest_step,math.vector(math.subtracted(player.pose.origin,before)).length())
				expect(player.pose.origin[1]==0,"Freighter avoidance stays at safe depth on a level approach")
			var away: Vector3=math.vector(math.subtracted(player.pose.origin,center)).normalized()
			expect(contacts>0 and not tanker.contains(player.pose.origin),"A %s freighter turns a head-on or broadside approach clear of its hull"%("dormant" if dormant else "live"))
			expect(away.dot(math.vector(player.pose.forward).normalized())>.5,"The submarine leaves a freighter pointing away from it")
			expect(largest_step<=81.0 and player.health.hull==hull,"Freighter avoidance keeps normal movement without teleporting or ramming damage")
	tanker.pose.origin=old_origin;world.update_collision_bodies()
