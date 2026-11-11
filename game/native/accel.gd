extends RefCounted
## Compiled helpers (accel/abyssal_accel.c), loaded on first use where this
## platform has them, with a GDScript twin of each for everywhere else: the
## web build, and any platform the library was not built for. Both give the
## same result; the compiled one is only faster.
##
## Each helper takes two PackedFloat64Array (data and parameters) and returns
## an Array of packed arrays; the layouts are described at each twin.

const LIBRARY := "res://accel/abyssal_accel.gdextension"
const CLASS := &"AbyssalAccel"

static var checked := false
static var loaded := false
## Set to keep to the GDScript twins (checks compare the two).
static var scripted := false

static func native() -> bool:
	if scripted:return false
	if not checked:
		checked=true
		if ClassDB.class_exists(CLASS):loaded=true
		elif not OS.has_feature("web") and FileAccess.file_exists(LIBRARY):
			var status := GDExtensionManager.load_extension(LIBRARY)
			loaded=status in [GDExtensionManager.LOAD_STATUS_OK,GDExtensionManager.LOAD_STATUS_ALREADY_LOADED] and ClassDB.class_exists(CLASS)
	return loaded

## trail_mesh layouts: samples hold, per sample, x, y, z in the open world,
## born, power and stroke. params hold the anchor (3), the camera in the view
## (3), clock, base (the whole turn the ribbon pattern counts from), life, the
## break distance, the number of tracks, each track's first sample and the
## sample count. Samples of one track and one stroke join into a ribbon that
## faces the camera.
const TRAIL_SAMPLE := 6
const TRAIL_PARAMS := 11

static func trail_mesh(samples: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	"""[vertices, colours, uvs, indices] of the engine trails' ribbons."""
	if native():return ClassDB.class_call_static(CLASS,&"trail_mesh",samples,params)
	return scripted_trail_mesh(samples,params)

static func scripted_trail_mesh(samples: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	var vertices := PackedVector3Array();var colours := PackedColorArray();var uvs := PackedVector2Array();var faces := PackedInt32Array()
	var n: int=samples.size()/TRAIL_SAMPLE
	var tracks: int=int(params[10]) if params.size()>=TRAIL_PARAMS else 0
	if params.size()<TRAIL_PARAMS+tracks+1 or n<2:return [vertices,colours,uvs,faces]
	var anchor := Vector3(params[0],params[1],params[2]);var camera := Vector3(params[3],params[4],params[5])
	var clock: float=params[6];var base: float=params[7];var life: float=params[8];var gap_limit: float=params[9]
	var owner := PackedInt32Array();owner.resize(n)
	for t in tracks:
		for i in range(maxi(int(params[TRAIL_PARAMS+t]),0),mini(int(params[TRAIL_PARAMS+t+1]),n)):owner[i]=t
	var points := PackedVector3Array();points.resize(n)
	for i in n:
		var at := i*TRAIL_SAMPLE
		var age: float=clock-samples[at+3]
		# Churned water rises slowly as it slows.
		points[i]=Vector3(samples[at]-anchor.x,samples[at+1]-anchor.y+age*age*.22,samples[at+2]-anchor.z)
	vertices.resize(n*2);colours.resize(n*2);uvs.resize(n*2)
	for i in n:
		var at := i*TRAIL_SAMPLE
		var stroke: float=samples[at+5]
		var before: bool=i>0 and owner[i-1]==owner[i] and samples[at-TRAIL_SAMPLE+5]==stroke
		var after: bool=i+1<n and owner[i+1]==owner[i] and samples[at+TRAIL_SAMPLE+5]==stroke
		var axis: Vector3=points[i+1 if after else i]-points[i-1 if before else i]
		var right := Vector3.ZERO
		if axis.length_squared()>.00001:right=axis.cross(camera-points[i])
		if right.length_squared()<.00001:right=Vector3.RIGHT
		var age: float=clock-samples[at+3];var power: float=samples[at+4]
		var offset: Vector3=right.normalized()*(.2+power*.22)*(1.0+age*1.25)
		vertices[i*2]=points[i]-offset;vertices[i*2+1]=points[i]+offset
		var shade := Color(pow(maxf(0.0,1.0-age/life),1.45)*(.65+power*.55),power,0.0,1.0)
		colours[i*2]=shade;colours[i*2+1]=shade
		uvs[i*2]=Vector2(0.0,samples[at+3]-base);uvs[i*2+1]=Vector2(1.0,samples[at+3]-base)
		if before:
			var gap: float=points[i-1].distance_squared_to(points[i])
			if gap>=.0001 and gap<=gap_limit*gap_limit:
				var a: int=(i-1)*2;var b: int=i*2
				faces.append(a);faces.append(a+1);faces.append(b)
				faces.append(b);faces.append(a+1);faces.append(b+1)
	return [vertices,colours,uvs,faces]

## fish_update layouts. state holds FISH_SLOT numbers a slot: kind, count,
## home (3), rate (3), phase (3), radius, dash speed, blocked, alarm, offset
## (3), flight (3), block (3; FISH_UNKNOWN until first placed), present,
## drawn, then its centre round the camera (3) and presence. params hold
## seconds, clock, the anchor (the hull in the open world, 3), drift (3),
## current (3), the hull from the camera (3), pace, path (3), deep, density,
## the camera (3) and the slot count; then small_fish.gd's tables (periods 9,
## wanders 9, reach 3, species 24, deep species 9, ground, local share,
## barren); then the number of station boxes and each box's corners (6).
## The result is [state, the shader's rows (4 x 128 RGBA floats), [changed]]:
## changed is 1 when a slot's fish start or stop being drawn.
const FISH_SLOT := 30
const FISH_PARAMS := 81
const FISH_UNKNOWN := 1e30
const FISH_ROWS := 4*128*4

static func fish_update(state: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"fish_update",state,params)
	return scripted_fish_update(state,params)

static func fish_hash(block: Vector3, slot: int, salt: float) -> float:
	return fposmod(sin(block.dot(Vector3(127.1,311.7,74.7))+slot*19.19+salt)*43758.5453,1.0)

static func ground_hash(x: float, z: float, salt: float) -> float:
	return fposmod(sin(x*127.1+z*311.7+salt)*43758.5453,1.0)

static func richness(x: float, z: float, ground: float, barren: float) -> float:
	var u := x/ground;var v := z/ground
	var cx := floorf(u);var cz := floorf(v)
	var fx := u-cx;var fz := v-cz
	fx=fx*fx*(3.0-2.0*fx);fz=fz*fz*(3.0-2.0*fz)
	var near := lerpf(ground_hash(cx,cz,1.3),ground_hash(cx+1.0,cz,1.3),fx)
	var far := lerpf(ground_hash(cx,cz+1.0,1.3),ground_hash(cx+1.0,cz+1.0,1.3),fx)
	return lerpf(barren,1.0,smoothstep(.3,.7,lerpf(near,far,fz)))

static func scripted_fish_update(source: PackedFloat64Array, p: PackedFloat64Array) -> Array:
	var state := source.duplicate()
	var rows := PackedFloat32Array();rows.resize(FISH_ROWS)
	var changed := 0.0
	var seconds: float=p[0];var clock: float=p[1]
	var anchor := [p[2],p[3],p[4]]
	var drift := Vector3(p[5],p[6],p[7]);var current := Vector3(p[8],p[9],p[10]);var near_hull := Vector3(p[11],p[12],p[13])
	var pace: float=p[14];var path := Vector3(p[15],p[16],p[17]);var deep: float=p[18];var density: float=p[19]
	var camera := Vector3(p[20],p[21],p[22]);var slots: int=int(p[23])
	var ground_size: float=p[78];var local_share: float=p[79];var barren: float=p[80]
	var boxes: int=int(p[FISH_PARAMS]) if p.size()>FISH_PARAMS else 0
	for slot in mini(slots,state.size()/FISH_SLOT):
		var s := slot*FISH_SLOT
		var kind: int=int(state[s])
		var period := Vector3(p[24+kind*3],p[25+kind*3],p[26+kind*3])
		var wander := Vector3(p[33+kind*3],p[34+kind*3],p[35+kind*3])
		var home_at := Vector3(state[s+2],state[s+3],state[s+4])
		var rate := Vector3(state[s+5],state[s+6],state[s+7]);var phase := Vector3(state[s+8],state[s+9],state[s+10])
		var radius: float=state[s+11]
		var offset_now := Vector3(state[s+15],state[s+16],state[s+17])
		# The home's offset from the hull, in doubles, then reduced to the
		# block round it; which block it is picks the fish.
		var home: Vector3=home_at+drift
		var reach := Vector3.ZERO;var block := Vector3.ZERO
		for axis in 3:
			var offset: float=float(home[axis])-float(anchor[axis])+period[axis]*.5
			block[axis]=floorf(offset/period[axis])
			reach[axis]=fposmod(offset,period[axis])-period[axis]*.5
		# Where the block's fish live in the open world, fixed for the block.
		var ground: Vector3=home_at-block*period
		if state[s+21]!=block.x or state[s+22]!=block.y or state[s+23]!=block.z:
			state[s+21]=block.x;state[s+22]=block.y;state[s+23]=block.z
			for k in 6:state[s+15+k]=0.0
			state[s+14]=0.0;offset_now=Vector3.ZERO
			state[s+24]=1.0 if fish_hash(block,slot,7.7)<richness(ground.x,ground.z,ground_size,barren)*density else 0.0
		var shift := fish_hash(block,slot,3.1)*TAU
		var angle: Vector3=rate*clock+phase+Vector3.ONE*shift
		var centre: Vector3=reach+wander*Vector3(sin(angle.x),sin(angle.y),sin(angle.z))+offset_now
		# Fade out before the block wraps to the other side of the hull.
		var edge := 1.0-smoothstep(.36,.47,maxf(absf(reach.x)/period.x,absf(reach.z)/period.z))
		edge*=1.0-smoothstep(.33,.47,absf(reach.y)/period.y)
		var shown: bool=state[s+24]==1.0 and edge>0.0 and centre.length()<p[42+kind]+radius+2.0
		if not shown:
			# Nothing here is drawn: no flight, no station test, no row.
			state[s+14]=0.0;state[s+18]=0.0;state[s+19]=0.0;state[s+20]=0.0;state[s+13]=0.0
			var seen: Vector3=centre+near_hull
			state[s+26]=seen.x;state[s+27]=seen.y;state[s+28]=seen.z;state[s+29]=0.0
			if state[s+25]!=0.0:
				state[s+25]=0.0;changed=1.0
			continue
		var velocity: Vector3=wander*rate*Vector3(cos(angle.x),cos(angle.y),cos(angle.z))+current
		# Fish that sense the hull coming, sooner the faster it is, turn and
		# swim away from it, off its path rather than racing ahead of it,
		# then calm down and drift home.
		var apart := centre.length()
		var alarm: float=state[s+14]
		if apart<8.0+minf(pace*.6,18.0)+radius:alarm=1.0
		else:alarm=move_toward(alarm,0.0,seconds/3.0)
		var dash := Vector3.ZERO
		if alarm>0.0 and apart>.001:
			var away: Vector3=centre/apart
			var ahead_of := maxf(away.dot(path),0.0)
			var aside := Vector3.UP.cross(path)*(1.0 if fish_hash(block,slot,19.1)<.5 else -1.0)
			away+=aside*ahead_of*.8-path*ahead_of*.6
			away.y*=.5
			dash=away.normalized()*state[s+12]*alarm
		var flight := Vector3(state[s+18],state[s+19],state[s+20]).lerp(dash,1.0-exp(-seconds*4.0))
		var settle: Vector3=Vector3.ZERO if alarm>0.0 else -offset_now.limit_length(.4)
		var offset_next: Vector3=(offset_now+(flight+settle)*seconds).limit_length(period.x*.2)
		velocity+=flight+settle
		state[s+14]=alarm
		state[s+15]=offset_next.x;state[s+16]=offset_next.y;state[s+17]=offset_next.z
		state[s+18]=flight.x;state[s+19]=flight.y;state[s+20]=flight.z
		# From here on the centre is measured from the camera.
		centre+=near_hull
		var clear := true
		var world: Vector3=camera+centre
		for b in boxes:
			var at := FISH_PARAMS+1+b*6
			var nearest := world.clamp(Vector3(p[at],p[at+1],p[at+2]),Vector3(p[at+3],p[at+4],p[at+5]))
			if nearest.distance_squared_to(world)<(radius+1.0)*(radius+1.0):
				clear=false;break
		state[s+13]=move_toward(state[s+13],0.0 if clear else 1.0,seconds/.8)
		var presence: float=(1.0-state[s+13])*edge
		var pick := fish_hash(block,slot,11.3)
		var species: float
		if pick<.1+.4*deep:species=p[69+kind*3+int(pick*97.0)%3]
		elif fish_hash(block,slot,5.9)<local_share:species=p[45+kind*8+int(ground_hash(floorf(ground.x/ground_size),floorf(ground.z/ground_size),kind*7.3+5.1)*8.0)%8]
		else:species=p[45+kind*8+int(fish_hash(block,slot,23.9)*8.0)%8]
		var size := lerpf(.6,1.6,fish_hash(block,slot,13.7)) if kind==2 else lerpf(.75,1.35,fish_hash(block,slot,13.7))
		state[s+26]=centre.x;state[s+27]=centre.y;state[s+28]=centre.z;state[s+29]=presence
		var r := slot*16
		rows[r]=centre.x;rows[r+1]=centre.y;rows[r+2]=centre.z;rows[r+3]=presence
		rows[r+4]=velocity.x;rows[r+5]=velocity.y;rows[r+6]=velocity.z;rows[r+7]=radius
		rows[r+8]=species;rows[r+9]=shift*7.0;rows[r+10]=alarm;rows[r+11]=p[42+kind]
		rows[r+12]=size;rows[r+13]=fish_hash(block,slot,17.3)
		var showing := 1.0 if presence>0.0 else 0.0
		if state[s+25]!=showing:
			state[s+25]=showing;changed=1.0
	return [state,rows,PackedFloat64Array([changed])]

## sprite_buffer layouts: requests hold SPRITE_REQUEST numbers a sprite: x, y,
## z in the view, a, b, kind, seed, colour (4) and its rule. Rule 0 draws it
## as given: a is the diameter and b the age. Rule 1 is a bubble (bubble() in
## combat_effects.gd): a is its scale and b its opacity, it is dropped beyond
## 400 m of the eye and fades out from 240 m. params hold the eye (3) and the
## pool's capacity. The result is [the MultiMesh buffer, capacity x 20 floats
## (an identity basis at the point, the colour, then diameter, age, kind and
## seed), [count]].
const SPRITE_REQUEST := 12
const SPRITE_FLOATS := 20

static func sprite_buffer(requests: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"sprite_buffer",requests,params)
	return scripted_sprite_buffer(requests,params)

static func scripted_sprite_buffer(requests: PackedFloat64Array, p: PackedFloat64Array) -> Array:
	var capacity: int=maxi(int(p[3]),0) if p.size()>=4 else 0
	var buffer := PackedFloat32Array();buffer.resize(capacity*SPRITE_FLOATS)
	var eye := Vector3(p[0],p[1],p[2]) if p.size()>=3 else Vector3.ZERO
	var count := 0
	for r in requests.size()/SPRITE_REQUEST:
		if count>=capacity:break
		var q := r*SPRITE_REQUEST
		var at := Vector3(requests[q],requests[q+1],requests[q+2])
		var diameter: float=requests[q+3];var age: float=requests[q+4]
		if requests[q+11]==1.0:
			if at.distance_squared_to(eye)>160000:continue
			var distance: float=at.distance_to(eye)
			var visibility: float=(1.0-smoothstep(240.0,400.0,distance))*smoothstep(0.0,.12,1.0-age)
			diameter=maxf(0.04,diameter);age=1.0-age*visibility
		var o := count*SPRITE_FLOATS
		buffer[o]=1.0;buffer[o+3]=at.x;buffer[o+5]=1.0;buffer[o+7]=at.y;buffer[o+10]=1.0;buffer[o+11]=at.z
		for k in 4:buffer[o+12+k]=requests[q+7+k]
		buffer[o+16]=diameter;buffer[o+17]=clampf(age,0.0,1.0);buffer[o+18]=requests[q+5];buffer[o+19]=requests[q+6]
		count+=1
	return [buffer,PackedFloat64Array([count])]

## wake_update layouts: state holds WAKE_PARTICLE numbers a bubble of the
## player's engine wash: x, y, z in the open world, velocity (3), age, power,
## size and whether it was born boosting. params hold seconds, whether the
## engines emit, whether the wash is drawn, power, boosting, the emission
## timer and serial, the anchor (3), the eye in the view (3), the hull's basis
## (x, y, z: 9), the number of outlets, then each outlet in the open world
## and where each was a frame ago (3 each). The result is [state, sprite
## requests for sprite_buffer, [timer, serial]].
const WAKE_PARTICLE := 10
const WAKE_PARAMS := 23
const WAKE_LIFE := 2.4

static func wake_update(state: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"wake_update",state,params)
	return scripted_wake_update(state,params)

static func scripted_wake_update(source: PackedFloat64Array, p: PackedFloat64Array) -> Array:
	var dt: float=p[0];var timer: float=p[5];var serial: int=int(p[6])
	var anchor := Vector3(p[7],p[8],p[9]);var eye := Vector3(p[10],p[11],p[12])
	var x := Vector3(p[13],p[14],p[15]);var y := Vector3(p[16],p[17],p[18]);var z := Vector3(p[19],p[20],p[21])
	var outlets: int=int(p[22])
	var state := PackedFloat64Array()
	# Every bubble rises and drifts on; the old ones are gone.
	for i in source.size()/WAKE_PARTICLE:
		var s := i*WAKE_PARTICLE
		var age: float=source[s+6]+dt
		if age>=WAKE_LIFE:continue
		var at: Vector3=Vector3(source[s],source[s+1],source[s+2])+Vector3(source[s+3],source[s+4],source[s+5])*dt
		state.append_array(PackedFloat64Array([at.x,at.y,at.z,source[s+3],source[s+4],source[s+5],age,source[s+7],source[s+8],source[s+9]]))
	if p[1]>0.0:
		var power: float=p[3];var boosting: bool=p[4]>0.0
		var interval := .012 if boosting else lerpf(.24,.035,power)
		timer=minf(timer+dt,interval*8)
		while timer>=interval:
			timer-=interval
			for side in outlets:
				var o := WAKE_PARAMS+side*3;var b := WAKE_PARAMS+outlets*3+side*3
				var at := Vector3(p[b],p[b+1],p[b+2]).lerp(Vector3(p[o],p[o+1],p[o+2]),clampf(1.0-timer/dt,0,1))
				# Deterministic turbulence is sampled once at birth, never per frame.
				var phase := float(serial)*2.399963
				var scatter := x*cos(phase)+y*sin(phase)
				var size := .16+.22*(sin(phase*1.7)*.5+.5)
				var born: Vector3=at+scatter*(.38 if boosting else .22)
				var velocity: Vector3=z*(18.0 if boosting else 3+power*4)+scatter*(1.4 if boosting else .85)+Vector3.UP*.9
				state.append_array(PackedFloat64Array([born.x,born.y,born.z,velocity.x,velocity.y,velocity.z,0.0,power,size*(2.8 if boosting else 1.0),1.0 if boosting else 0.0]))
				serial+=1
	var requests := PackedFloat64Array()
	if p[2]>0.0:
		for i in state.size()/WAKE_PARTICLE:
			var s := i*WAKE_PARTICLE
			var age: float=state[s+6]/WAKE_LIFE
			var boosted: bool=state[s+9]>0.0
			var opacity: float=smoothstep(0.0,.02,age)*pow(1.0-age,1.4)*(1.0 if boosted else lerpf(.28,.8,state[s+7]))
			var at: Vector3=Vector3(state[s],state[s+1],state[s+2])-anchor
			var distance: float=at.distance_to(eye)
			opacity*=smoothstep(4.0,12.0,distance)*(1.0-smoothstep(240.0,400.0,distance))
			if opacity<=.001:continue
			var colour := Color("eefaff") if boosted else Color("c4e3e9")
			requests.append_array(PackedFloat64Array([at.x,at.y,at.z,state[s+8]*(1.0+age*1.8),1.0-opacity,3 if boosted else 2,0.0,colour.r,colour.g,colour.b,colour.a,0.0]))
	return [state,requests,PackedFloat64Array([timer,serial])]

## Surface map layouts (imported_surface.gd). An image or a float field
## travels as its bytes carried in a PackedFloat64Array (bits(), eight bytes a
## number, never read as numbers). surface_luma(RGBA8 bits, [w, h]) and
## box_filter(float bits, [w, h]) return [PackedFloat32Array]; a 3x3 box
## filter clamps at the edges. surface_compose(RGBA8 bits, [w, h, the atlas's
## own width and height, then the relief's float bits]) returns
## [the hints as RGBA floats].
static func bits(bytes: PackedByteArray) -> PackedFloat64Array:
	if bytes.size()%8!=0:
		bytes=bytes.duplicate();bytes.resize(bytes.size()+8-bytes.size()%8)
	return bytes.to_float64_array()

static func surface_luma(data: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"surface_luma",data,params)
	var w: int=int(params[0]);var h: int=int(params[1])
	var bytes := data.to_byte_array()
	var luma := PackedFloat32Array();luma.resize(w*h)
	for i in w*h:luma[i]=texel_luma(bytes,i)
	return [luma]

static func texel_luma(bytes: PackedByteArray, i: int) -> float:
	var c := Color8(bytes[i*4],bytes[i*4+1],bytes[i*4+2],bytes[i*4+3])
	return c.r*.2126+c.g*.7152+c.b*.0722

static func box_filter(data: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"box_filter",data,params)
	var w: int=int(params[0]);var h: int=int(params[1])
	var field := data.to_byte_array().to_float32_array()
	var filtered := PackedFloat32Array();filtered.resize(w*h)
	for y in h:
		for x in w:
			var value := 0.0
			for oy in range(-1,2):
				for ox in range(-1,2):value+=field[clampi(y+oy,0,h-1)*w+clampi(x+ox,0,w-1)]/9.0
			filtered[y*w+x]=value
	return [filtered]

static func surface_compose(data: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"surface_compose",data,params)
	var width: int=int(params[0]);var height: int=int(params[1]);var atlas_size := Vector2(params[2],params[3])
	var count := width*height
	var bytes := data.to_byte_array()
	var relief := params.slice(4).to_byte_array().to_float32_array()
	var luma := PackedFloat32Array();luma.resize(count)
	var candidates := PackedByteArray();candidates.resize(count)
	var lights := PackedByteArray();lights.resize(count)
	var visited := PackedByteArray();visited.resize(count)
	for i in count:
		var c := Color8(bytes[i*4],bytes[i*4+1],bytes[i*4+2],bytes[i*4+3])
		luma[i]=c.r*.2126+c.g*.7152+c.b*.0722
		candidates[i]=int(c.a>.5 and c.r>.45 and c.r-c.b>.08 and c.g-c.b>.05 and c.g>c.r*.65)
	# Broad painted panels are not lamps. Keep only small, compact warm islands
	# surrounded by darker texture, independently of atlas size or coordinates.
	for first in count:
		if candidates[first]==0 or visited[first]!=0:continue
		var component: Array[int]=[first];visited[first]=1;var cursor := 0
		var low := Vector2i(first%width,first/width);var high := low
		while cursor<component.size():
			var i: int=component[cursor];cursor+=1
			var x := i%width;var y := i/width
			low=low.min(Vector2i(x,y));high=high.max(Vector2i(x,y))
			for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var p: Vector2i=Vector2i(x,y)+step
				if p.x<0 or p.x>=width or p.y<0 or p.y>=height:continue
				var next := p.y*width+p.x
				if candidates[next]!=0 and visited[next]==0:visited[next]=1;component.append(next)
		var extent := high-low+Vector2i.ONE
		if component.size()<=maxi(12,count/256) and maxi(extent.x,extent.y)<=maxi(6,mini(width,height)/10):
			for i in component:lights[i]=1
	var result := PackedFloat32Array();result.resize(count*4)
	for y in height:
		for x in width:
			var i := y*width+x;var c := Color8(bytes[i*4],bytes[i*4+1],bytes[i*4+2],bytes[i*4+3])
			var saturation := maxf(c.r,maxf(c.g,c.b))-minf(c.r,minf(c.g,c.b))
			var roughness := clampf(.68-luma[i]*.16+saturation*.18,.48,.82)
			# The original cockpit pane sits inside a metal frame, immediately
			# above the separate grille tile. Scale UVs for higher-resolution mods.
			var uv := (Vector2(x,y)+Vector2.ONE*.5)*atlas_size/Vector2(width,height)-Vector2.ONE*.5
			var glass := float(uv.x>=50 and uv.x<=59 and uv.y>=99 and uv.y<=108)*(1.0-smoothstep(.10,.24,luma[i]))
			result[i*4]=lerpf(relief[i],.5,lights[i]);result[i*4+1]=roughness
			result[i*4+2]=float(lights[i])*smoothstep(.35,.8,luma[i]);result[i*4+3]=glass
	return [result]

## Model mesh layouts (model_library.gd). mesh_arrays(vertices, params): the
## model's vertices as imported (x, y, z each); params hold the number of
## vertices, of normal numbers, of corners and of bones (MESH_HEADER), then
## each bone's vertex count, the normals, each corner's vertex index and each
## corner's five attributes (u, v and three more; the first three are also the
## corner's colour out of 255). Returns [vertices, normals, uvs, each corner's
## bone (as uv2.x), colours]. bone_bounds(vertices, each bone's vertex count)
## returns, per bone, whether it has a vertex, then its box's position (3)
## and size (3).
const MESH_HEADER := 4
const MODEL_UNIT := 0.01

static func model_point(v, offset: int) -> Vector3:
	return Vector3(float(v[offset]),-float(v[offset+1]),-float(v[offset+2]))*MODEL_UNIT

static func mesh_arrays(vertices: PackedFloat64Array, params: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"mesh_arrays",vertices,params)
	var nv: int=int(params[0]);var normal_count: int=int(params[1]);var corners: int=int(params[2]);var bones: int=int(params[3])
	var owner := PackedInt32Array()
	for b in bones:
		for k in int(params[MESH_HEADER+b]):owner.append(b)
	var normals := params.slice(MESH_HEADER+bones,MESH_HEADER+bones+normal_count)
	var index_at := MESH_HEADER+bones+normal_count;var attribute_at := index_at+corners
	var verts := PackedVector3Array();var norms := PackedVector3Array();var uvs := PackedVector2Array();var segments := PackedVector2Array();var colors := PackedColorArray()
	for j in corners:
		var index := int(params[index_at+j]);var a := attribute_at+j*5
		verts.append(model_point(vertices,index*3))
		segments.append(Vector2(owner[index] if index<owner.size() else 0,0))
		if normals.size()>index*3+2:norms.append(model_point(normals,index*3).normalized())
		else:norms.append(Vector3.UP)
		uvs.append(Vector2(params[a],params[a+1]))
		colors.append(Color(params[a]/255.0,params[a+1]/255.0,params[a+2]/255.0))
	return [verts,norms,uvs,segments,colors]

static func bone_bounds(vertices: PackedFloat64Array, counts: PackedFloat64Array) -> Array:
	if native():return ClassDB.class_call_static(CLASS,&"bone_bounds",vertices,counts)
	var result := PackedFloat64Array()
	var cursor := 0
	for b in counts.size():
		var box := AABB()
		for k in int(counts[b]):
			var vertex := model_point(vertices,cursor*3)
			box=AABB(vertex,Vector3.ZERO) if k==0 else box.expand(vertex)
			cursor+=1
		result.append_array(PackedFloat64Array([1.0 if int(counts[b])>0 else 0.0,box.position.x,box.position.y,box.position.z,box.size.x,box.size.y,box.size.z]))
	return [result]
