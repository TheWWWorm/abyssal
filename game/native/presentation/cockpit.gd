extends Node3D
## A hull-local interior in the ocean world. Only the instrument artwork
## uses a viewport, shared by the glass faces of all the physical displays.
const Cabin = preload("res://native/presentation/cabin_windows.gd")
const ATLAS := Vector2i(2048,1024)
const Layout = preload("res://native/presentation/cockpit_layout.gd")
var hull_id: int
var hull_name: String
var steel: Color
var trim: Color
var phosphor: Color
const DARK := Color("292f31")
const SEAL := Color("101215")
const LIP := Color("969991")
const GOLD := Color("e6a543")
const TEAL := Color("308b9b")
const MINT := Color("95e6bd")
const LAMP := Color("fcba6211")
const SIGNAL := Color("ff972b")
const IVORY := Color("d8cfb4")
var canopy:=ShaderMaterial.new()
var pivot_offset := Vector2.ZERO
var stick := Node3D.new()
var glass := SubViewport.new()
var throttle := Node3D.new()
var dial := Control.new()
var mai_face: Texture2D
var mai_video: Texture2D
var metal := SurfaceTool.new()
var screens := SurfaceTool.new()
var lenses := SurfaceTool.new()
var lamp_glass := SurfaceTool.new()
var diffuser := ShaderMaterial.new()
var cover := ShaderMaterial.new()
var data := {}
var elapsed := 0.0
var last_forward := Vector3.ZERO
var eye_shift:=Vector3.ZERO
var heel:=0.
var engine_phase:=0.
var drive_lag:=0.
var finish := ShaderMaterial.new()

func _init(id: int,ship_name: String) -> void:
	hull_id=id
	hull_name=ship_name.to_upper()
	var colors: Array=Layout.FINISHES[id]
	steel=Color(colors[0])
	trim=Color(colors[1])
	phosphor=Color(colors[2])

func _ready() -> void:
	name="Cockpit"
	glass.size=ATLAS;glass.disable_3d=true;glass.transparent_bg=true
	glass.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(glass);glass.add_child(dial);dial.size=ATLAS;dial.draw.connect(draw_instruments)
	for surface in [metal,screens,lenses,lamp_glass]:surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	finish.shader=preload("res://native/presentation/cockpit.gdshader")
	finish.set_shader_parameter("alloy",preload("res://native/presentation/ino_alloy.png"))
	finish.set_shader_parameter("panels",preload("res://native/presentation/ino_panels.png"))
	diffuser.shader=preload("res://native/presentation/cockpit_lamp.gdshader")
	build_shell()
	build_interior()
	setup_projector()
	build_canopy()
	cover.shader=preload("res://native/presentation/cockpit_glass.gdshader")
	for surface in [metal,screens,lenses,lamp_glass]:
		var model := MeshInstance3D.new()
		model.mesh=surface.commit()
		model.material_override=finish
		if surface==screens:
			var mat:=ShaderMaterial.new()
			mat.shader=preload("res://native/presentation/cockpit_screen.gdshader")
			mat.set_shader_parameter("readout",glass.get_texture())
			model.material_override=mat
		elif surface==lenses:model.material_override=cover
		elif surface==lamp_glass:model.material_override=diffuser
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(model);surface.clear()

func tri(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	for v in [a,b,c]:
		metal.set_uv(Vector2.ZERO)
		metal.set_uv2(pivot_offset)
		metal.set_color(tint)
		metal.set_normal((b-a).cross(c-a).normalized())
		metal.add_vertex(v)

func panel_face(center: Vector3,axes: Basis,extent: Vector2,uv: Rect2,round_face:=false) -> void:
	var half_size:=extent*.5
	var radius:=minf(half_size.x,half_size.y)
	var rim:=minf(.009,radius*.105)
	var gap:=rim*.48
	var n:=axes.z
	var contour:=PackedVector2Array()
	if round_face:
		for i in 64:contour.append(Vector2.from_angle(i*TAU/64)*half_size)
	else:
		var corner:=radius*.35
		for i in 4:
			var offset:=Vector2.from_angle((i+.5)*PI*.5).sign()*(half_size-Vector2.ONE*corner)
			for j in 6:
				contour.append(offset+Vector2.from_angle((i+j*.2)*PI*.5)*corner)
	for i in contour.size():
		var a:=contour[i]
		var b:=contour[(i+1)%contour.size()]
		var pa:=center+axes.x*a.x+axes.y*a.y
		var pb:=center+axes.x*b.x+axes.y*b.y
		var da:=(axes.x*a.x/half_size.x+axes.y*a.y/half_size.y).normalized()*rim
		var db:=(axes.x*b.x/half_size.x+axes.y*b.y/half_size.y).normalized()*rim
		var lip:=n*(gap+.002)
		quad(pa,pb,pb+lip,pa+lip,SEAL)
		quad(pa+lip,pb+lip,pb+lip+db*.39,pa+lip+da*.39,LIP)
		quad(pa+lip+da*.39,pb+lip+db*.39,pb+db-n*.009,pa+da-n*.009,DARK)
		for p in [Vector2.ZERO,a,b]:
			var t: Vector2=Vector2(.5,.5)+p*Vector2(1,-1)/extent
			var pos: Vector3=center+axes.x*p.x+axes.y*p.y
			# Vertex colours are packed to bytes. Round down the atlas span
			# so even the last texel at the tube edge stays on this display.
			var span:=((uv.size-Vector2.ONE*2)/Vector2(ATLAS)*255).floor()/255.
			screens.set_color(Color(1 if round_face else 0,span.x,span.y))
			screens.set_uv(uv.get_center()/Vector2(ATLAS))
			screens.set_uv2(t)
			screens.add_vertex(pos)
		# A shallow crown on the cover glass lets highlights travel along
		# the curved edges. Keep its silhouette inside the machined lip.
		for j in 5:
			var inner:=j*.2
			var outer:=inner+.2
			var points: Array=[a*inner,a*outer,b*outer]
			if j>0:points.append_array([a*inner,b*outer,b*inner])
			for p: Vector2 in points:
				var q:=p/half_size
				var curve:=q.length_squared() if round_face else 1.-(1.-q.x*q.x)*(1.-q.y*q.y)
				var rise:=radius*.109
				var slope:=q if round_face else q*(Vector2.ONE-Vector2(q.y*q.y,q.x*q.x))
				lenses.set_uv(Vector2(.5,.5)+q*Vector2(.5,-.5))
				lenses.set_uv2(Vector2(1 if round_face else 0,0))
				lenses.set_normal((n+2*rise*(axes.x*slope.x/half_size.x+axes.y*slope.y/half_size.y)).normalized())
				lenses.add_vertex(center+axes.x*p.x+axes.y*p.y+n*(gap+rise*(1.-curve)))

# Bolted standoffs carry a ribbed rubber grip with enamel safety bands.
func grab_rail(a: Vector3,b: Vector3) -> void:
	var axis:=(b-a).normalized()
	for foot in [a,b]:
		shaft(foot+Vector3.FORWARD*.104,foot,.017,DARK)
		shaft(foot-Vector3.BACK*.016,foot+Vector3.BACK*.016,.021,steel,16)
		shaft(foot+Vector3.BACK*.016,foot+Vector3.BACK*.02,.012,LIP,6,-1,false)
		shaft(foot+Vector3.BACK*.02,foot+Vector3.BACK*.021,.006,SEAL,6,-1,false)
	shaft(a,b,.012,SEAL,20)
	for i in 15:
		var p:=a.lerp(b,.121+i*.054)
		shaft(p-axis*.0036,p+axis*.0036,.0136,GOLD if i%2==0 else DARK,20,.0142)

# Wing displays are carried on the side decks, leaving the lower bow open.
func wing(side: float) -> void:
	var axes:=Basis(Vector3.UP,-side*.65)*Basis(Vector3.RIGHT,-.29)
	var center:=Vector3(.562*side,-.212,-.704)
	match hull_id:
		Layout.DAGON,Layout.NYMPHE:center.x=side*.593
		Layout.TITAN,Layout.LIR,Layout.TRIOPS,Layout.PONTOS,Layout.HYPERION:
			center=Vector3(.478*side,-.262,-.685)
			axes=Basis(Vector3.UP,-side*.54)*Basis(Vector3.RIGHT,-.36)
		Layout.DERKETO,Layout.OKEANOS:center.y=-.248
	var n:=axes.z
	var foot:=center-axes.y*.128-n*.064
	block(foot+Vector3.DOWN*.125,Vector3(.19,.265,.072),DARK,Basis(Vector3.UP,-side*.65))
	var support:=Vector3(.784*side,-.504,-.708)
	shaft(foot,support,.038,steel)
	block(support,Vector3(.188,.244,.208),DARK)
	block(center-n*.045,Vector3(.443,.264,.085),steel,axes)
	block(center-n*.005,Vector3(.408,.222,.026),SEAL,axes)
	panel_face(center+n*.011,axes,Vector2(.369,.179),Rect2(0 if side<0 else 680,0,656,316))
	for dx in [-1,1]:
		for dy in [-1,1]:
			var pin: Vector3=center+axes.x*.207*dx+axes.y*.115*dy
			shaft(pin-n*.005,pin+n*.004,.007,LIP,6)
		for i in 6:
			indicator(center+axes.x*.195*dx+axes.y*(i-2.5)*.021+n*.01,axes,.0038,TEAL)
	var handle:=center+axes.y*.153
	grab_rail(handle-axes.x*.084,handle+axes.x*.084)
	for j in [-1,1]:
		var end: Vector3=handle+axes.x*.084*j+Vector3.FORWARD*.083
		shaft(end,end-axes.y*.066,.017,steel)
	var wall:=Basis(Vector3.UP,-side*1.14)*Basis(Vector3.RIGHT,-.24)
	for i in 2:
		var pos:=Vector3(.93*side,-.151,-.476)-wall.y*.15*i
		shaft(pos-wall.z*.025,Vector3(1.11*side,pos.y,-.456),.037,DARK)
		block(pos-wall.z*.041,Vector3(.299,.149,.069),steel,wall)
		equipment(pos,wall,i+(4 if side<0 else 0),.269)

func build_shell() -> void:
	for side in [-1.,1.]:wing(side)
	var brow:=Vector3(0,.509,-.631)
	var rake:=Basis(Vector3.RIGHT,.48)
	block(brow,Vector3(.456,.136,.083),steel,rake)
	block(brow+rake.z*.042,Vector3(.431,.118,.016),SEAL,rake)
	panel_face(brow+rake.z*.054,rake,Vector2(.398,.084),Rect2(0,512,740,142))
	for x in [-.185,.185]:
		shaft(brow+Vector3.RIGHT*x,Vector3(x,.692,-.596),.019,steel)
	var nav_side: float=1 if hull_id in [Layout.DAGON,Layout.TITAN,Layout.PONTOS,Layout.LIR] else -1
	var mount:=Vector3(nav_side*.69,.27,-.703)
	var tilt:=Basis(Vector3.UP,-nav_side*.67)*Basis(Vector3.RIGHT,.22)
	for s in [-1,1]:
		var pin: Vector3=mount+tilt.x*.184*s
		var elbow:=pin-tilt.z*.057+Vector3.UP*.172
		shaft(pin-tilt.z*.01,elbow,.018,steel)
		shaft(elbow,Vector3(pin.x,.65,-.575),.018,steel)
		shaft(pin+tilt.x*.046*s,pin+tilt.x*.072*s,.042,DARK,10)
		shaft(pin+tilt.x*.072*s,pin+tilt.x*.079*s,.023,LIP,6,-1,false)
	block(mount,Vector3(.483,.195,.041),steel,tilt)
	block(mount+tilt.z*.021,Vector3(.451,.181,.015),SEAL,tilt)
	panel_face(mount+tilt.z*.031,tilt,Vector2(.432,.166),Rect2(0,690,820,320))
	var rack:=Basis(Vector3.UP,nav_side*.67)*Basis(Vector3.RIGHT,.22)
	var console:=Vector3(-nav_side*.69,.27,-.723)
	block(console,Vector3(.534,.224,.056),DARK,rack)
	shaft(Vector3(-nav_side*.72,.31,-.752),Vector3(-nav_side*.72,.66,-.607),.021,steel)
	equipment(console+rack*Vector3(-nav_side*.102,0,.042),rack,Layout.BREAKERS[hull_id],.304)
	# The communications tube sits inboard of the breakers on either layout.
	var comms:=console+rack*Vector3(nav_side*.157,0,.042)
	block(comms,Vector3(.197,.211,.049),steel,rack)
	block(comms+rack.z*.025,Vector3(.18,.195,.014),SEAL,rack)
	panel_face(comms+rack.z*.036,rack,Vector2(.162,.177),Rect2(1664,512,352,384))
	# A low binnacle, below the sightline to the lower sill.
	var axis:=Basis(Vector3.RIGHT,-.59)
	var dial_center:=Vector3(0,-.567,-.843)
	shaft(Vector3(0,-1.2,-.92),dial_center-axis.z*.078,.052,steel)
	shaft(dial_center-axis.z*.105,dial_center,.137,DARK,48,.129)
	shaft(dial_center,dial_center+axis.z*.009,.128,steel,48,.118,false)
	panel_face(dial_center+axis.z*.011,axis,Vector2(.21,.21),Rect2(1400,0,400,400),true)

	if has_repeaters():
		for side in [-1.,1.]:
			var pos:=Vector3(side*.177,-.391,-.792)
			var axes:=Basis(Vector3.UP,-side*.27)*Basis(Vector3.RIGHT,-.47)
			shaft(pos-axes.z*.05,Vector3(side*.177,-1.2,-.873),.029,steel)
			round_meter(pos,axes,side<0,.071)

func has_repeaters() -> bool:
	return hull_id in [Layout.TRIOPS,Layout.TITAN,Layout.LIR,Layout.HYPERION,Layout.PONTOS,Layout.AQUARIUS]

func pilot_offset() -> Vector3:
	var rumble:=Vector3(sin(engine_phase*.7),sin(engine_phase),0.)*.0012*minf(1.6,drive_lag)
	return eye_shift+rumble

func refresh(game,delta: float) -> void:
	var world=game.world
	var player=world.region.player
	var pose: Transform3D=world.render_pose(player)
	var forward: Vector3=-pose.basis.z.normalized()
	# Mouse, keyboard and autopilot all change the rendered attitude.
	# Raw input is already consumed by the time the instruments are drawn.
	var turn:=pose.basis.inverse()*(forward-last_forward)/maxf(delta,.001)
	# Relative pilot motion leaves the simulation and aiming direction alone.
	# Follow the exterior bank with a damped seat response. Forward surge
	# decays at steady power, including after a boost or an engine stop.
	var drive: float=player.throttle*.005*player.speed_factor
	if last_forward==Vector3.ZERO or delta>.25:
		drive_lag=drive
		eye_shift=Vector3.ZERO
		heel=0.
		turn=Vector3.ZERO
	drive_lag=lerpf(drive_lag,drive,1.-exp(-delta*2.7))
	var bank:=clampf(float(player.visual_bank)/384.,-1.,1.)
	heel=lerpf(heel,-.135*bank,1.-exp(-delta*3.4))
	var lean:=Vector3(-.028*bank,-.021*clampf(turn.y,-1,1),.072*clampf(drive-drive_lag,-.65,.65))
	eye_shift=eye_shift.lerp(lean,1.-exp(-delta*5.))
	engine_phase=fmod(engine_phase+delta*(9.+drive*13.),TAU*10.)
	last_forward=forward
	var deflection:=Vector3(clampf(turn.y,-1,1)*.15,0,-clampf(turn.x,-1,1)*.25)
	stick.rotation=stick.rotation.lerp(deflection,1-exp(-delta*12))
	throttle.rotation.x=lerpf(.23,-.23,player.throttle*.01)
	elapsed-=delta
	if elapsed>0 and not data.is_empty():return
	elapsed=.05
	var lamps: float=(.52+.48*Cabin.pulse(Cabin.clock,Vector3.ZERO)) if game.view.library.cabin_lights else 0.0
	finish.set_shader_parameter("lamps",lamps)
	cover.set_shader_parameter("lamps",lamps)
	diffuser.set_shader_parameter("lamps",lamps)
	canopy.set_shader_parameter("lamps",lamps)
	if data.is_empty():set_mai_face(game.imported_art.portrait([-1]))
	var ship=game.session.ship
	var health=player.health
	var heading:=fposmod(rad_to_deg(atan2(forward.x,-forward.z)),360)
	var home:=pose.basis.inverse()*-pose.origin
	data={
		"mai_live":game.radio_voice.playing and game.radio_voice.mai_speaking,
		"prompt":game.dock_prompt.text if game.dock_prompt.visible else "",
		"travel":game.travel_status.text if game.travel_status.visible else "",
		"notice":game.message.text if game.page.is_empty() and game.notification_time>0 else "",
		"objective":game.objective_label.get_parsed_text(),"bank":game.cockpit_catch if not game.cockpit_catch.is_empty() else (game.bank_label.text if game.bank_label.visible else ""),
		"thrust":int(player.throttle),"speed":world.speed,"auto":world.autopilot,
		"hull":[health.hull,health.max_hull],"armor":[health.armor,health.max_armor],"shield":[health.shield,health.max_shield],
		"depth":player.depth,"low":player.stats.minimum_depth,"high":player.stats.maximum_depth,
		"cargo":ship.cargo_used,"capacity":ship.capacity(),"credits":game.session.credits,
		"station":game.session.stations[game.session.station_id].name,"heading":heading,
		"pitch":asin(clampf(forward.y,-1,1)),"roll":atan2(pose.basis.x.y,pose.basis.y.y),
		"distance":home.length(),"bearing":atan2(home.x,-home.z),
		"boost":game.classic_frame.boost_caption() if game.classic_frame.boost.mode!="absent" else "",
		"hook":game.classic_frame.harpoon_caption() if game.classic_frame.harpoon.mode!="absent" else "",
	}
	dial.queue_redraw()
	glass.render_target_update_mode=SubViewport.UPDATE_ONCE

func label_at(p: Vector2,text: String,height: int,color: Color,width: float,align:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font:=dial.get_theme_default_font()
	var length:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,height).x
	if length>width:height=maxi(13,int(height*width/length))
	dial.draw_string(font,p,text,align,width,height,color)

# Continuous scales with a moving index, like the mechanical repeaters.
func meter(p: Vector2,w: float,amount: float,color: Color,divisions:=20) -> void:
	var reading:=clampf(amount,0,1)*w
	var scale_color:=Color("648477")
	dial.draw_line(p+Vector2(0,14),p+Vector2(w,14),scale_color,2,true)
	for i in divisions+1:
		var tick:=p+Vector2(w*i/divisions,14)
		dial.draw_line(tick,tick-Vector2(0,13 if i%5==0 else 6),scale_color,2,true)
	if reading>0:
		dial.draw_line(p+Vector2(0,14),p+Vector2(reading,14),color.darkened(.24),4,true)
	var tip:=p+Vector2(reading,0)
	dial.draw_colored_polygon([tip+Vector2(-7,-3),tip+Vector2(7,-3),tip+Vector2(0,10)],color)
	dial.draw_line(tip,tip+Vector2(0,20),color,3,true)

func set_mai_face(face: Texture2D) -> void:
	mai_face=face
	if face==null:return
	# The 40px radio art places the midpoint between the eyes at x=30
	# and ends at the right earring. Keep the features intact and extend
	# the missing hair and shoulder from the opposite side of the feed.
	var source:=face.get_image()
	var width:=source.get_width()
	var height:=source.get_height()
	var center:=roundi(width*.75)
	var frame_width:=roundi(width*1.2)
	var frame:=Image.create(frame_width,height,false,Image.FORMAT_RGBA8)
	for row in height:
		for col in frame_width:
			var x:=center+col-frame_width/2
			var mirror:=clampi(2*center-1-x,0,width-1)
			var color:=source.get_pixel(mini(x,width-1),row)
			var edge:=smoothstep(.88,1.,(x+.5)/width)
			if row>=height*.8:edge=maxf(edge,smoothstep(.75,.87,(x+.5)/width))
			color=color.lerp(source.get_pixel(mirror,row),edge)
			color.a*=smoothstep(0.,.17,1.-(row+.5)/height)
			frame.set_pixel(col,row,color)
	mai_video=ImageTexture.create_from_image(frame)

func draw_instruments() -> void:
	if data.is_empty():return
	if has_repeaters():
		draw_meter(true);draw_meter(false)
	var pale:=Color("d4e6cc")
	var dim:=Color("9abbaa")
	var panel:=Color("091713")
	for x in [0,680]:
		dial.draw_rect(Rect2(x,0,656,316),panel)
		dial.draw_rect(Rect2(x,0,656,64),Color("12241f"))
		dial.draw_line(Vector2(x,64),Vector2(x+656,64),TEAL,2)
	label_at(Vector2(24,44),hull_name+"    /    %02d"%(hull_id+1),33,pale,250)
	label_at(Vector2(292,43),("AUTO" if data.auto else "MANUAL")+"    %d×"%data.speed,27,MINT,337,HORIZONTAL_ALIGNMENT_RIGHT)
	var y:=101
	for key in ["hull","shield","armor"]:
		var reading: Array=data[key]
		var ratio:=float(reading[0])/maxi(1,reading[1])
		var accent: Color=GOLD if key=="armor" else (MINT if key=="hull" else phosphor)
		label_at(Vector2(24,y),key.to_upper(),26,dim,126)
		meter(Vector2(157,y-18),354,ratio,accent)
		label_at(Vector2(520,y),"%d%%"%roundi(100*ratio),28,accent,107,HORIZONTAL_ALIGNMENT_RIGHT)
		y+=42
	dial.draw_line(Vector2(24,210),Vector2(632,210),TEAL,2)
	label_at(Vector2(24,256),"THRUST",25,dim,150)
	label_at(Vector2(183,257),"%d%%"%data.thrust,38,pale,126)
	label_at(Vector2(317,255),data.boost,25,GOLD,311,HORIZONTAL_ALIGNMENT_RIGHT)
	meter(Vector2(24,275),610,data.thrust*.01,phosphor,40)
	label_at(Vector2(702,44),"DEPTH",27,dim,165)
	var warn: bool=data.depth<data.low or data.depth>data.high
	label_at(Vector2(940,49),"%d m"%data.depth,45,Color("ff7755") if warn else pale,370,HORIZONTAL_ALIGNMENT_RIGHT)
	var span:=maxf(1,data.high-data.low)
	meter(Vector2(704,85),610,clampf((data.depth-data.low)/span,0,1),GOLD if warn else phosphor,40)
	label_at(Vector2(704,133),"%d"%data.low,23,dim,170)
	label_at(Vector2(1122,133),"%d"%data.high,23,dim,185,HORIZONTAL_ALIGNMENT_RIGHT)
	label_at(Vector2(705,191),"CARGO   %d / %d t"%[data.cargo,data.capacity],30,pale,330)
	label_at(Vector2(1038,191),"%d CR"%data.credits,29,GOLD,270,HORIZONTAL_ALIGNMENT_RIGHT)
	meter(Vector2(705,209),610,float(data.cargo)/maxi(1,data.capacity),GOLD,30)
	label_at(Vector2(705,285),data.hook,28,MINT,315)
	label_at(Vector2(1025,285),data.bank,24,phosphor,284,HORIZONTAL_ALIGNMENT_RIGHT)
	var lines: PackedStringArray=data.objective.split("\n",false)
	var objective_rows:=lines.size()
	for entry in [data.prompt,data.travel,data.notice]:
		if not entry.is_empty():lines.append(entry.replace("\n"," "))
	dial.draw_rect(Rect2(0,690,820,320),panel)
	dial.draw_rect(Rect2(1664,512,352,384),Color("061b17"))
	if mai_face!=null:
		var size:=mai_video.get_size()
		size*=306./size.y
		var origin:=Vector2(1840,664)-size*.5
		dial.draw_texture_rect(mai_video,Rect2(origin,size),false)
	label_at(Vector2(1700,854),"M.A.I.",42,MINT,280,HORIZONTAL_ALIGNMENT_CENTER)
	if data.mai_live:
		dial.draw_circle(Vector2(1738,840),10,GOLD)
		for i in 4:
			var height:=10.+22.*absf(sin(i*1.7+Time.get_ticks_msec()*.008))
			dial.draw_rect(Rect2(1918+i*10,840-height*.5,6,height),MINT)
	var row_height:=minf(49,286.0/maxi(1,lines.size()))
	for i in lines.size():
		var ink:=GOLD if i==1 or i>=objective_rows else (dim if i==0 else pale)
		label_at(Vector2(28,737+i*row_height),lines[i],mini(int(row_height*.85),37 if i==1 else 31),ink,754)
	# The compass card rotates under the fixed index. The diamond is the
	# current station's bearing, not a sensor for undiscovered contacts.
	var center:=Vector2(1600,200)
	dial.draw_circle(center,199,panel)
	for i in 72:
		var axis:=Vector2.UP.rotated(deg_to_rad(i*5-data.heading))
		dial.draw_line(center+axis*181,center+axis*(162 if i%3==0 else 173),phosphor if i%3==0 else TEAL,3,true)
		if i%18==0:label_at(center+axis*142+Vector2(-20,10),["N","E","S","W"][i/18],28,pale,40,HORIZONTAL_ALIGNMENT_CENTER)
	for r in [119,65]:dial.draw_arc(center,r,0,TAU,80,Color("164151"),2,true)
	var ray:=Vector2.UP.rotated(data.bearing)
	dial.draw_line(center,center+ray*105,TEAL,2,true)
	var diamond:=center+ray*114
	dial.draw_polyline([diamond+Vector2.UP*9,diamond+Vector2.RIGHT*9,diamond+Vector2.DOWN*9,diamond+Vector2.LEFT*9,diamond+Vector2.UP*9],GOLD,4,true)
	var horizon:=Vector2.RIGHT.rotated(data.roll)
	var shift:=horizon.orthogonal()*clampf(data.pitch*65,-65,65)
	for s in [-1,1]:
		dial.draw_line(center+shift+horizon*16*s,center+shift+horizon*87*s,phosphor,3,true)
	dial.draw_colored_polygon([center+Vector2(0,-20),center+Vector2(14,14),center,center+Vector2(-14,14)],MINT)
	label_at(center+Vector2(-112,83),"%+d°"%roundi(rad_to_deg(data.pitch)),26,pale,224,HORIZONTAL_ALIGNMENT_CENTER)
	dial.draw_colored_polygon([Vector2(1588,6),Vector2(1612,6),Vector2(1600,30)],GOLD)
	dial.draw_rect(Rect2(0,512,740,142),panel)
	label_at(Vector2(22,562),str(data.station).to_upper(),34,phosphor,254)
	label_at(Vector2(22,614),"%d m"%roundi(data.distance),29,pale,245)
	label_at(Vector2(290,598),"%03d°"%(roundi(data.heading)%360),60,pale,190,HORIZONTAL_ALIGNMENT_CENTER)
	label_at(Vector2(500,567),"PITCH   %+d°"%roundi(rad_to_deg(data.pitch)),25,dim,213,HORIZONTAL_ALIGNMENT_RIGHT)
	label_at(Vector2(500,613),"ROLL   %+d°"%roundi(rad_to_deg(data.roll)),25,dim,213,HORIZONTAL_ALIGNMENT_RIGHT)

# Solid fittings share one static mesh. The two moving controls use the
# same mouldings, with independent pivots for steering and throttle.
func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	tri(a,b,c,color);tri(a,c,d,color)

func block(center: Vector3,extent: Vector3,color: Color,axes:=Basis.IDENTITY) -> void:
	# Cast housings have a chamfer around each face and a triangular corner.
	var bevel:=minf(.009,extent[extent.min_axis_index()]*.19)
	if bevel>=.002:
		var half_size:=extent*.5
		var inner:=half_size-Vector3.ONE*bevel
		for i in 3:
			var j: int=(i+1)%3
			var k: int=(i+2)%3
			for a in [-1,1]:
				var mid: Vector3=center+axes[i]*half_size[i]*a
				var x: Vector3=axes[j]*inner[j]
				var y: Vector3=axes[k]*inner[k]
				quad(mid-x-y,mid+x-y,mid+x+y,mid-x+y,color)
				for b in [-1,1]:
					var edge: Vector3=mid+x*b
					var end: Vector3=edge+(axes[j]*b-axes[i]*a)*bevel
					quad(edge-y,end-y,end+y,edge+y,color)
					if i==0:
						for c in [-1,1]:
							var offset: Vector3=y*c
							tri(edge+offset,end+offset,edge+offset+(axes[k]*c-axes[i]*a)*bevel,color)
		return
	var r:=axes.x*extent.x*.5
	var u:=axes.y*extent.y*.5
	var f:=axes.z*extent.z*.5
	for signum in [-1,1]:
		var a: Vector3=center+f*signum
		quad(a-r-u,a+r-u,a+r+u,a-r+u,color)
		a=center+r*signum
		quad(a-f-u,a+f-u,a+f+u,a-f+u,color)
		a=center+u*signum
		quad(a-r-f,a+r-f,a+r+f,a-r+f,color)

func shaft(a: Vector3,b: Vector3,r: float,tint: Color,sides:=14,end_radius:=-1.0,cap_base:=true) -> void:
	var axis:=(b-a).normalized()
	var x:=axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var y:=axis.cross(x)
	var radius:=r if end_radius<0 else end_radius
	for i in sides:
		var s:=TAU*i/sides
		var t:=TAU*(i+1)/sides
		var left:=x*cos(s)+y*sin(s)
		var right:=x*cos(t)+y*sin(t)
		quad(a+left*r,a+right*r,b+right*radius,b+left*radius,tint)
		if cap_base:tri(a,a+left*r,a+right*r,tint)
		tri(b,b+left*radius,b+right*radius,tint)

func build_interior() -> void:
	# Common aft equipment bay. The hull-specific liner meets it at z = -.63.
	block(Vector3(0,-1.27,0),Vector3(2.5,.1,3.16),DARK)
	block(Vector3(0,.745,.49),Vector3(2.6,.09,2.22),DARK)
	var ribs:=[-.49,.37,.99]
	for z in ribs:
		block(Vector3(0,.667,z),Vector3(2.13,.08,.09),steel)
	for s in [-1,1]:
		var sx: float=s
		block(Vector3(sx*1.18,-.79,0),Vector3(.1,1.11,3.12),DARK)
		block(Vector3(sx*1.16,.22,.46),Vector3(.10,1.04,2.18),DARK)
		for y in [-.239,.442]:
			shaft(Vector3(1.056*sx,y,-.63),Vector3(1.056*sx,y,.43),.022,steel)
		equipment(Vector3(1.079*sx,.107,-.217),Basis(Vector3.UP,-sx*PI*.5),2 if sx<0 else 6,.43)
		for z in ribs:
			block(Vector3(sx*1.088,.08,z),Vector3(.15,.83,.082),steel)
			block(Vector3(sx*1.008,.08,z),Vector3(.018,.81,.046),DARK)
			for y in [-.17,.063,.361]:
				shaft(Vector3(sx,y,z),Vector3(.986*sx,y,z),.014,LIP,6)

		# Overhead coolant lines with compression fittings and light diffusers.
		for i in 3:
			var x: float=sx*(.58+i*.066)
			shaft(Vector3(x,.575,-.61),Vector3(x,.575,1.485),.026,steel if i!=1 else Color("865936"))
			for z in [-.38,.22,.82,1.28]:
				var start: float=z+i*.004
				shaft(Vector3(x,.575,start),Vector3(x,.575,start+.048),.035,LIP,10)
		for z in [-.295,.38,1.055]:
			block(Vector3(.862*sx,.563,z),Vector3(.196,.09,.58),SEAL)
			block(Vector3(.862*sx,.507,z),Vector3(.145,.032,.47),steel)
			tube_lamp(Vector3(.862*sx,.481,z),Basis(Vector3.BACK,Vector3.LEFT,Vector3.DOWN),.398,.044,6)
		# Outboard switch rail, cable trunk, grab handle and circuit breakers.
		# End the shelf aft of the raked fascia. Keep even the tallest
		# toggles below the sightline to the lower switch bank.
		var deck_y:=-.429
		block(Vector3(.833*sx,deck_y-.297,-.04),Vector3(.57,.48,1.168),DARK)
		block(Vector3(.826*sx,deck_y-.047,-.03),Vector3(.59,.045,1.2),steel)
		for j in 3:
			var start:=Vector3(.548*sx,deck_y-.039+j*.02,-.596)
			shaft(start,start+Vector3.BACK*1.096,.009,SEAL if j!=1 else LIP)
		for j in 5:
			var pin:=Vector3(.552*sx,deck_y-.024,-.593+j*.255)
			shaft(pin,pin+Vector3.UP*.011,.016,LIP,8)
			shaft(pin+Vector3.UP*.011,pin+Vector3.UP*.013,.009,SEAL,6,-1,false)
		for i in 4:
			var z: float=-.48+i*.26
			var axes:=Basis(Vector3.RIGHT,-PI*.5)
			equipment(Vector3(.818*sx,deck_y,z),axes,(i+hull_id)%4+(4 if sx>0 else 0),.492)
		for i in 2:
			var axes:=Basis(Vector3.UP,-sx*PI*.5)*Basis(Vector3.RIGHT,-.11)
			equipment(Vector3(1.045*sx,-.039+i*.259,.713),axes,2*i+(1 if sx>0 else 0),.439)
		for i in 3:
			var z: float=-.42+i*.29
			block(Vector3(.534*sx,deck_y-.208,z),Vector3(.039,.254,.251),steel)
			block(Vector3(.512*sx,deck_y-.208,z),Vector3(.012,.221,.215),DARK)
			for j in 6:
				block(Vector3(.503*sx,deck_y-.286+.03*j,z),Vector3(.014,.019,.174),SEAL)
		for z in [.453,.974]:
			block(Vector3(1.057*sx,.073,z),Vector3(.1,.47,.048),steel)
			for y in [-.09,.24]:
				shaft(Vector3(1.03*sx,y,z),Vector3(.882*sx,y,z),.025,LIP)
			shaft(Vector3(.884*sx,-.10,z),Vector3(.884*sx,.25,z),.026,GOLD if hull_id==0 else trim)
		for i in 8:
			block(Vector3(.536*sx,-1.21,-.97+i*.25),Vector3(.89,.025,.225),steel)
			for j in 4:block(Vector3(.53*sx,-1.195,-1.04+i*.25+j*.046),Vector3(.67,.01,.024),SEAL)
		# Pedals and footrests.
		var pedal:=Vector3(sx*.22,-.997,-.875)
		shaft(pedal-Vector3.UP*.2,pedal,.033,steel)
		var tilt:=Basis(Vector3.RIGHT,-.55)
		block(pedal,Vector3(.17,.31,.06),DARK,tilt)
		for i in 6:block(pedal+tilt*Vector3(0,-.12+i*.046,.034),Vector3(.145,.017,.012),LIP,tilt)
	build_hatch()
	build_seat()
	build_controls()

func build_hatch() -> void:
	block(Vector3(0,-.22,1.53),Vector3(2.48,2.01,.12),DARK)
	for x in [-.91,-.72,.72,.91]:
		block(Vector3(x,-.22,1.402),Vector3(.079,1.85,.13),steel)
		for i in 8:
			shaft(Vector3(x,-1+i*.21,1.342),Vector3(x,-1+i*.21,1.322),.02,LIP,6)
	for i in 4:
		block(Vector3(0,.678,-.37+i*.58),Vector3(1.03,.06,.478),Color("1c303c"))
		for side in [-1,1]:
			var axes:=Basis(Vector3.RIGHT,PI*.5)*Basis(Vector3.UP,side*.12)
			equipment(Vector3(.253*side,.56,-.367+i*.26),axes,i+(4 if side>0 else 0),.475)
	var hub:=Vector3(0,-.27,1.46)
	for layer in [[.705,.04,steel],[.64,.075,SEAL],[.605,.101,LIP],[.572,.131,DARK],[.5,.153,steel],[.32,.167,DARK]]:
		shaft(hub,hub+Vector3.FORWARD*layer[1],layer[0],layer[2],48,-1,false)
	for i in 24:
		var angle:=TAU*i/24
		var dir:=Vector3(cos(angle),sin(angle),0)
		var p:=hub+dir*.67+Vector3.FORWARD*.042
		shaft(p,p+Vector3.FORWARD*.013,.023,LIP,6)
		var center:=hub+Vector3.FORWARD*.26
		var next:=Vector3(cos(angle+TAU/24),sin(angle+TAU/24),0)
		shaft(center+dir*.267,center+next*.267,.019,GOLD if hull_id==0 else trim)
		if i%4==0:
			shaft(center+dir*.063,center+dir*.265,.017,steel,14,-1,false)
			block(hub+dir*.529+Vector3.FORWARD*.174,Vector3(.175,.07,.07),LIP,Basis(Vector3.BACK,angle))
	shaft(hub,hub+Vector3.FORWARD*.30,.081,SEAL,12,-1,false)
	shaft(hub+Vector3.FORWARD*.3,hub+Vector3.FORWARD*.312,.055,GOLD,6,-1,false)
	block(Vector3(0,.549,1.381),Vector3(.54,.107,.116),SEAL)
	tube_lamp(Vector3(0,.549,1.316),Basis(Vector3.UP,PI),.436,.033,3)
	panel_face(Vector3(0,.247,1.274),Basis(Vector3.UP,PI),Vector2(.33,.077),Rect2(0,0,254,64))

func build_seat() -> void:
	var pad:=Color("242e36")
	block(Vector3(0,-.964,.03),Vector3(.54,.49,.59),DARK)
	block(Vector3(0,-.695,.03),Vector3(.68,.114,.73),steel)
	block(Vector3(0,-.431,.304),Vector3(.66,.595,.113),DARK)
	block(Vector3(0,-.183,.234),Vector3(.34,.14,.087),pad)
	for i in 7:
		block(Vector3(0,-.606,-.29+i*.082),Vector3(.52,.086,.075),pad)
		block(Vector3(0,-.568+i*.069,.22),Vector3(.5,.063,.078),pad)
	for s in [-1,1]:
		block(Vector3(.296*s,-.389,.22),Vector3(.084,.53,.18),pad)
		block(Vector3(.209*s,-.385,.166),Vector3(.074,.483,.02),SEAL)
		block(Vector3(.21*s,-.397,.14),Vector3(.092,.077,.024),LIP)
		block(Vector3(.364*s,-.55,.006),Vector3(.098,.251,.49),DARK)
		block(Vector3(.364*s,-.415,.006),Vector3(.116,.052,.49),pad)

func build_controls() -> void:
	for pivot in [stick,throttle]:
		pivot.position=Vector3(.383,-.765,-.51) if pivot==stick else Vector3(-.361,-.666,-.512)
		add_child(pivot)
		var bottom:=-1.195
		var top: float=pivot.position.y+.069
		block(Vector3(pivot.position.x,(top+bottom)*.5,pivot.position.z),Vector3(.204,top-bottom,.197),steel)
		for a in [-1,1]:
			for b in [-1,1]:
				var pin: Vector3=pivot.position+Vector3(a*.088,.07,b*.085)
				shaft(pin,pin+Vector3.UP*.008,.009,LIP,6)
		block(pivot.position+Vector3.UP*.027,Vector3(.18,.048,.17),SEAL)
		for i in 4:
			shaft(pivot.position+Vector3.UP*(.052+i*.021),pivot.position+Vector3.UP*(.07+i*.021),.08-.009*i,DARK,18,.068-.009*i)
		var shell:=metal
		metal=SurfaceTool.new();metal.begin(Mesh.PRIMITIVE_TRIANGLES)
		pivot_offset=Vector2(pivot.position.x,pivot.position.y)
		shaft(Vector3.ZERO,Vector3.UP*.222,.026,LIP)
		if pivot==stick:
			shaft(Vector3.UP*.168,Vector3.UP*.324,.046,SEAL)
			for i in 5:shaft(Vector3.UP*(.18+i*.024),Vector3.UP*(.187+i*.024),.048,steel)
			shaft(Vector3(0,.29,0),Vector3(0,.338,0),.044,DARK,24,.067)
			shaft(Vector3(0,.338,0),Vector3(0,.376,0),.067,DARK,24,.055,false)
			shaft(Vector3(0,.376,0),Vector3(0,.386,0),.054,SEAL,24,.037,false)
			shaft(Vector3(0,.383,0),Vector3(0,.399,0),.022,steel,12)
			shaft(Vector3(-.028,.349,.042),Vector3(-.028,.349,.062),.023,SEAL)
			shaft(Vector3(-.028,.349,.06),Vector3(-.028,.349,.067),.018,Color("bc3524"))
			var fixed_glass:=lamp_glass
			lamp_glass=SurfaceTool.new()
			lamp_glass.begin(Mesh.PRIMITIVE_TRIANGLES)
			indicator(Vector3(.028,.349,.064),Basis.IDENTITY,.013,SIGNAL)
			var jewel:=MeshInstance3D.new()
			jewel.mesh=lamp_glass.commit()
			jewel.material_override=diffuser
			jewel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(jewel)
			lamp_glass=fixed_glass
		else:
			shaft(Vector3(-.127,.236,0),Vector3(.127,.236,0),.052,DARK)
			for j in 13:
				var x:=.01*(j-6)
				shaft(Vector3(x,.236,0),Vector3(x+.006,.236,0),.054,SEAL,22)
			for s in [-1,1]:
				shaft(Vector3(.071*s,.236,0),Vector3(.099*s,.236,0),.054,GOLD)
				shaft(Vector3(.122*s,.236,0),Vector3(.131*s,.236,0),.056,steel)
		var grip:=MeshInstance3D.new();grip.mesh=metal.commit()
		grip.material_override=finish;grip.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(grip)
		metal=shell
		pivot_offset=Vector2.ZERO


# Equipment faceplates use an 8-cell atlas. The same millimetre layout
# locates the shafts, switch gates and dial bezels above the printed legends.
func equipment(origin: Vector3,axes: Basis,index: int,width: float) -> void:
	var unit_size:=width/1024.
	var u:=axes.x*unit_size
	var v:=axes.y*unit_size
	var w:=axes.z*unit_size
	block(origin-w*25,Vector3(1044,534,46)*unit_size,SEAL,axes)
	block(origin-w*12,Vector3(1026,514,22)*unit_size,steel,axes)
	var cell:=Vector2(index%2,floori(index/2.0))
	for i in [0,1,2,0,2,3]:
		var t:=Vector2(1 if i in [1,2] else 0,1 if i>1 else 0)
		metal.set_uv((cell+t*.998+Vector2.ONE*.001)*Vector2(.5,.25))
		metal.set_color(Color.WHITE)
		metal.set_normal(axes.z)
		metal.add_vertex(origin+u*((t.x-.5)*1024)+v*((.5-t.y)*512))
	# Keep the visible end of each fitting. Its base is already closed by
	# the printed panel or the previous step of the shaft.
	for x in [-480,480]:
		for y in [-221,221]:
			var screw: Vector3=origin+u*x+v*y
			shaft(screw,screw+w*7,14*unit_size,LIP,8,-1,false)
			shaft(screw+w*7,screw+w*8,7*unit_size,SEAL,6,-1,false)
	for i in 8:
		var p:=origin+u*(i%4*256-384)+v*(61-floori(i/4.)*203)
		match (i+index)%4:
			0:
				var turn:=axes*Basis(Vector3.BACK,sin(index*4.+i)*1.95)
				shaft(p,p+w*14,55*unit_size,LIP,24,49*unit_size,false)
				shaft(p+w*14,p+w*68,44*unit_size,SEAL,24,38*unit_size,false)
				for k in 12:
					var groove:=turn*Vector3(cos(k*TAU/12),sin(k*TAU/12),0)*unit_size
					shaft(p+w*17+groove*43,p+w*66+groove*37,4*unit_size,DARK,5,-1,false)
				shaft(p+w*68,p+w*72,33*unit_size,DARK,24,-1,false)
				block(p+w*73+turn.y*unit_size*19,Vector3(7,33,3)*unit_size,IVORY,turn)
			1:
				shaft(p,p+w*13,36*unit_size,LIP,6,-1,false)
				shaft(p+w*13,p+w*23,26*unit_size,SEAL,14,-1,false)
				var end:=p+w*85+v*(38 if (i+index)%8==1 else -38)
				shaft(p+w*22,end,10*unit_size,LIP,10,14*unit_size,false)
				shaft(end,end+w*8,14*unit_size,IVORY,10,-1,false)
			2:
				block(p+w*10,Vector3(102,88,18)*unit_size,SEAL,axes)
				for side in [-1,1]:
					block(p+u*side*51+w*34,Vector3(9,91,64)*unit_size,Color("982e19"),axes)
				block(p+w*32,Vector3(67,66,34)*unit_size,DARK,axes*Basis(Vector3.RIGHT,.29))
				indicator(p+w*56-v*19,axes,10*unit_size,SIGNAL)
			3:
				for k in 32:
					var a:=k*TAU/32
					var b:=(k+1)*TAU/32
					var r:=u*cos(a)+v*sin(a)
					var s:=u*cos(b)+v*sin(b)
					quad(p+r*88,p+s*88,p+s*83+w*27,p+r*83+w*27,DARK)
					quad(p+r*83+w*27,p+s*83+w*27,p+s*75+w*27,p+r*75+w*27,LIP)
					quad(p+r*75+w*27,p+s*75+w*27,p+s*73,p+r*73,SEAL)

func round_meter(p: Vector3,axes: Basis,port: bool,r: float) -> void:
	var n:=axes.z
	shaft(p-n*.074,p-n*.025,r*1.08,SEAL,40,r)
	shaft(p-n*.025,p-n*.011,r,steel,40,r*.96,false)
	shaft(p-n*.011,p,r*.91,LIP,40,r*.88,false)
	shaft(p,p+n*.004,r*.835,SEAL,48,-1,false)
	for i in 8:
		var angle:=TAU*i/8
		var pin:=p+(axes.x*sin(angle)+axes.y*cos(angle))*r*.916-n*.009
		shaft(pin,pin+n*.015,r*.048,DARK,6)
	panel_face(p+n*.005,axes,Vector2.ONE*r*1.63,Rect2(860 if port else 1260,510,384,384),true)

func draw_meter(port: bool) -> void:
	var center:=Vector2(1052 if port else 1452,702)
	var ratio: float=data.thrust*.01 if port else (data.depth-data.low)/maxf(1,data.high-data.low)
	var value: String="%d%%"%data.thrust if port else "%d m"%data.depth
	dial.draw_circle(center,192,Color("101819"))
	dial.draw_arc(center,173,-PI*1.24,PI*.24,80,trim,6,true)
	for j in 41:
		var axis:=Vector2.UP.rotated((j/40.-.5)*PI*1.48)
		dial.draw_line(center+axis*166,center+axis*(135 if j%5==0 else 151),phosphor,5 if j%5==0 else 2,true)
	label_at(center+Vector2(-106,81),"THRUST" if port else "DEPTH",23,phosphor,212,HORIZONTAL_ALIGNMENT_CENTER)
	label_at(center+Vector2(-106,126),value,36,IVORY,212,HORIZONTAL_ALIGNMENT_CENTER)
	var needle:=Vector2.UP.rotated((clampf(ratio,0,1)-.5)*PI*1.48)
	dial.draw_line(center-needle*24,center+needle*145,GOLD,8,true)
	dial.draw_circle(center,17,IVORY)
	dial.draw_circle(center,10,SEAL)

var projector:=MeshInstance3D.new()

# The pressure panes stay fixed to the hull. UV.x measures distance from
# the centre to the gasket, including the ship-specific corners.
# The five exterior triangles on each side of the Ino, measured in hull
# space. Keep the knuckle and the triangular side light at their true depths.
func ino_window(pane: SurfaceTool,side: float) -> void:
	var eye: Vector3=Layout.EYES[Layout.INO]
	var top:=Vector3(0,1.78,-1.88)-eye
	var brow:=Vector3(.65*side,1.78,-1.88)-eye
	var aft:=Vector3(1.11*side,.67,-1.88)-eye
	var knee:=Vector3(1.11*side,.4,-3.26)-eye
	var mid:=Vector3(0,.4,-3.61)-eye
	var base:=Vector3(0,-.34,-3.61)-eye
	var foot:=Vector3(.65*side,-.34,-3.61)-eye
	for face in [[brow,top,mid],[brow,mid,knee],[brow,knee,aft],[foot,knee,mid],[foot,mid,base]]:
		var n: Vector3=(face[1]-face[0]).cross(face[2]-face[0]).normalized()
		if n.dot(face[0])>0:n=-n
		for v in face:
			pane.set_normal(n)
			pane.set_uv(Vector2(1 if absf(v.x)>.1 else 0,0))
			pane.add_vertex(v)
	var corner:=Vector3(1.11*side,.7,-.612)
	quad(top,brow,corner,Vector3(0,.7,-.612),DARK)
	tri(brow,corner,aft,steel)
	quad(aft,knee,Vector3(1.11*side,-1.2,knee.z),Vector3(1.11*side,-1.2,aft.z),DARK)
	tri(knee,foot,Vector3(1.11*side,-1.2,knee.z),DARK)
	quad(base,foot,Vector3(1.11*side,-1.2,knee.z),Vector3(0,-1.2,knee.z),SEAL)
	quad(Vector3(0,-1.2,knee.z),Vector3(1.11*side,-1.2,knee.z),Vector3(1.11*side,-1.2,-1.27),Vector3(0,-1.2,-1.27),DARK)
	for pair in [[top,brow],[brow,aft],[aft,knee],[knee,foot],[base,foot],[brow,knee],[mid,knee]]:
		var a: Vector3=pair[0]
		var b: Vector3=pair[1]
		var inward:=-(a+b).normalized()
		if a.x==0.:inward=Vector3(0,inward.y,inward.z).normalized()
		var radius:=.031 if a==mid else .049
		var along: Vector3=(b-a).normalized()
		var start:=a+along*.012 if a==mid else a
		shaft(a,b,radius,SEAL,12,-1,false)
		shaft(start+inward*radius*.68,b+inward*radius*.68-along*.009,radius*.53,steel,10,-1,false)
		for j in 6:
			var pin:=a.lerp(b,(j+.5)/6.)
			shaft(pin+inward*radius,pin+inward*radius*1.35,.009,LIP,6)

func build_canopy() -> void:
	var pane:=SurfaceTool.new()
	pane.begin(Mesh.PRIMITIVE_TRIANGLES)
	if hull_id==Layout.INO:
		for side in [-1.,1.]:ino_window(pane,side)
	else:
		bridge_window(pane)
	var window:=MeshInstance3D.new()
	window.mesh=pane.commit()
	canopy.shader=preload("res://native/presentation/cockpit_canopy.gdshader")
	canopy.set_shader_parameter("readout",glass.get_texture())
	canopy.set_shader_parameter("split",hull_id==Layout.INO)
	canopy.set_shader_parameter("surface_map",preload("res://native/presentation/ino_alloy.png"))
	canopy.render_priority=-2
	window.material_override=canopy
	window.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(window)

# The aft edges of long windscreens continue over the instrument bay.
# Cut the visible lining at its forward lip, on the actual exterior planes.

func bridge_window(pane: SurfaceTool) -> void:
	var shape:=Layout.bridge(hull_id)
	# Recess the header on shallow windscreens to keep the horizon clear.
	var bay_front:=-.72 if hull_id in [Layout.TITAN,Layout.TRIOPS,Layout.AQUARIUS] else -.91
	var vertices:=PackedVector3Array()
	for v in shape.vertices:vertices.append((v-Layout.EYES[hull_id])/Layout.FIT[hull_id])
	var edge_use: Dictionary={}
	for i in range(0,shape.triangles.size(),3):
		var face:=PackedVector3Array()
		for j in 3:face.append(vertices[shape.triangles[i+j]])
		var poly:=Geometry3D.clip_polygon(face,Plane(Vector3.BACK,bay_front))
		if poly.size()<3:continue
		var normal:=(face[1]-face[0]).cross(face[2]-face[0]).normalized()
		if normal.dot(face[0])>0:normal=-normal
		for j in range(1,poly.size()-1):
			for v in [poly[0],poly[j],poly[j+1]]:
				pane.set_normal(normal)
				pane.set_uv(Vector2(clampf(absf(v.x)/maxf(.6,-v.z),0.,1.),0))
				pane.add_vertex(v)
		# Discard shared triangle edges, including any shortened by the cut.
		for j in poly.size():
			var a:=poly[j].snapped(Vector3.ONE*.0001)
			var b:=poly[(j+1)%poly.size()].snapped(Vector3.ONE*.0001)
			var key: Array=[a,b] if a<b else [b,a]
			if edge_use.has(key):edge_use.erase(key)
			else:edge_use[key]=true
	# Follow connected edges, not polar angles: a vertical side pane
	# can have two corners at the same x,y but at different depths.
	var neighbors: Dictionary={}
	for edge in edge_use:
		window_frame(edge[0],edge[1],.032)
		for j in 2:
			if not neighbors.has(edge[j]):neighbors[edge[j]]=[]
			neighbors[edge[j]].append(edge[1-j])
	var rim: Array[Vector3]=[]
	var point: Vector3=neighbors.keys()[0]
	var area:=0.
	for i in neighbors.size():
		rim.append(point)
		var adjacent: Array=neighbors[point]
		var next: Vector3=adjacent[1] if i>0 and adjacent[0]==rim[i-1] else adjacent[0]
		area+=point.x*next.y-point.y*next.x
		point=next
	if area>0:rim.reverse()
	join_liner(rim)
	for i in range(0,shape.posts.size(),2):
		var a:=vertices[shape.posts[i]]
		var b:=vertices[shape.posts[i+1]]
		if minf(a.z,b.z)>=bay_front:continue
		if a.z>bay_front:a=a.lerp(b,(bay_front-a.z)/(b.z-a.z))
		if b.z>bay_front:b=b.lerp(a,(bay_front-b.z)/(a.z-b.z))
		window_frame(a,b,.009 if hull_id in [Layout.TRIOPS,Layout.HYPERION,Layout.AQUARIUS,Layout.OKEANOS] else .014)

func join_liner(rim: Array[Vector3]) -> void:
	var bay:=[Vector3(-1.11,.7,-.63),Vector3(1.11,.7,-.63),Vector3(1.11,-1.2,-.63),Vector3(-1.11,-1.2,-.63)]
	var corners:=PackedInt32Array()
	for corner: Vector3 in bay:
		var nearest:=0
		var dir:=Vector2(corner.x,corner.y)
		for i in rim.size():
			var current:=absf(dir.angle_to(Vector2(rim[i].x,rim[i].y)))
			var best:=absf(dir.angle_to(Vector2(rim[nearest].x,rim[nearest].y)))
			if current<best or (is_equal_approx(current,best) and rim[i].z>rim[nearest].z):nearest=i
		corners.append(nearest)
	for j in 4:
		var start:=corners[j]
		var count:=posmod(corners[(j+1)%4]-start,rim.size())
		var left: Vector3=bay[j]
		var right: Vector3=bay[(j+1)%4]
		if count==0:tri(left,right,rim[start],DARK)
		for k in count:
			var a:=rim[(start+k)%rim.size()]
			var b:=rim[(start+k+1)%rim.size()]
			var u:=left.lerp(right,float(k)/count)
			var v:=left.lerp(right,float(k+1)/count)
			quad(u,v,b,a,DARK)
		shaft(left,rim[start],.023,steel)

func window_frame(a: Vector3,b: Vector3,r: float) -> void:
	if a.distance_to(b)<.063:return
	var axis:=(b-a).normalized()
	var inside:=(-a).slide(axis).normalized()
	if absf(axis.x)>.995:inside=Vector3(0,inside.y,inside.z).normalized()
	var lift:=inside*r*.73
	shaft(a+axis*.002,b-axis*.002,r,SEAL,12,-1,false)
	shaft(a+lift+axis*.022,b+lift-axis*.022,r*.54,steel,10,-1,false)
	var count:=clampi(roundi(a.distance_to(b)/.29),2,16)
	for i in count:
		var p:=a.lerp(b,(i+.5)/count)
		shaft(p+inside*r,p+inside*r*1.39,r*.23,LIP,6)

func setup_projector() -> void:
	var panel:=QuadMesh.new()
	panel.size=Vector2(1.01,.71) if hull_id==Layout.INO else Vector2(.76,.43)
	projector.mesh=panel
	projector.position=Vector3(0,.165,-1.04) if hull_id==Layout.INO else Vector3(0,.075,-.94)
	projector.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=ShaderMaterial.new()
	material.shader=preload("res://native/presentation/cockpit_projection.gdshader")
	projector.material_override=material
	projector.hide()
	add_child(projector)

func project_contacts(camera: Camera3D,canvas: SubViewport,offset: Vector2) -> Rect2:
	var half_size: Vector2=projector.mesh.size*.5
	var corner:=Vector3(half_size.x,-half_size.y,0)
	var start:=camera.unproject_position(projector.to_global(-corner))-offset
	var end:=camera.unproject_position(projector.to_global(corner))-offset
	# Keep the texture resolution stable through small movements and shake.
	var pixels:=Vector2i((end-start).round()).maxi(16)
	if canvas.size!=pixels:canvas.size=pixels
	canvas.canvas_transform=Transform2D(0,-start.round())
	if not projector.visible:projector.material_override.set_shader_parameter("symbols",canvas.get_texture())
	projector.show()
	return Rect2(start.round(),pixels).grow(-7)

# Curved pressure glass and the powered parts underneath are separate
# surfaces. The glass is batched across all fixed fittings in the cabin.
func lens_vertex(p: Vector3,n: Vector3,t: Vector2,tint: Color,ribs: float) -> void:
	lamp_glass.set_color(tint)
	lamp_glass.set_normal(n)
	lamp_glass.set_uv(t)
	lamp_glass.set_uv2(Vector2(ribs,0 if ribs>0 else 1))
	lamp_glass.add_vertex(p)

func tube_lamp(p: Vector3,axes: Basis,length: float,r: float,guards:=0) -> void:
	var x:=axes.x
	var y:=axes.y
	var n:=axes.z
	var half_span:=length*.5
	var ends:=x*half_span
	# Black gasket, reflector trough, narrow hot tube and ceramic end sockets.
	block(p-n*r*.21,Vector3(length+r*.52,r*2.35,r*.44),SEAL,axes)
	block(p+n*r*.025,Vector3(length,r*1.94,r*.065),Color("645039"),axes)
	var axis:=p+n*r*.33
	shaft(axis-ends,axis+ends,r*.245,LAMP,16)
	for side in [-1.,1.]:
		var pin: Vector3=p+ends*side
		shaft(axis+ends*side-x*r*side*.17,axis+ends*side+x*r*side*.12,r*.31,DARK,12)
		block(pin+n*r*.36,Vector3(r*.29,r*2.19,r*.92),steel,axes)
		var screw:=pin+n*r*.81
		shaft(screw,screw+n*r*.075,r*.105,LIP,6)
		shaft(screw+n*r*.075,screw+n*r*.093,r*.052,SEAL,6,-1,false)
		var trim_line: Vector3=p+y*r*side*1.01+n*r*.1
		var rail_end:=ends-x*r*.1
		shaft(trim_line-rail_end,trim_line+rail_end,r*.068,LIP,8)
	# Ribbing is optically filtered in the shader. The actual glass arcs
	# over the tube so the visible gap varies as the pilot looks around.
	var ribs:=clampf(length/r*2.6,8.,54.)
	for i in 16:
		for k in [0,1,2,0,2,3]:
			var u:=1. if k in [1,2] else 0.
			var v: float=(i+(1 if k>1 else 0))/16.
			var a: float=(v-.5)*PI
			var normal:=y*sin(a)+n*cos(a)
			var pos:=p+ends*(2*u-1)+r*(y*sin(a)+n*(.09+.68*cos(a)))
			lens_vertex(pos,normal,Vector2(u,v),Color("ff841c"),ribs)
	for i in guards:
		var base:=p+ends*(2.*(i+1)/(guards+1)-1.)
		for j in 8:
			var a:=PI*j/8
			var b:=PI*(j+1)/8
			var start:=base+r*(y*cos(a)*1.13+n*sin(a)*.96)
			var end:=base+r*(y*cos(b)*1.13+n*sin(b)*.96)
			shaft(start,end,r*.077,DARK,8)

func indicator(p: Vector3,axes: Basis,r: float,tint: Color) -> void:
	var n:=axes.z
	shaft(p-n*r*.47,p,r*1.32,SEAL,12,r*1.19)
	shaft(p,p+n*r*.19,r*1.18,steel,12,r*.99,false)
	shaft(p+n*r*.19,p+n*r*.24,r*.94,DARK,12,-1,false)
	shaft(p+n*r*.24,p+n*r*.39,r*.52,Color(tint,.48),12,r*.37,false)
	for i in 12:
		for j in 3:
			for k in ([0,1,2] if j==0 else [0,1,2,0,2,3]):
				var angle: float=TAU*(i+(1 if k in [2,3] else 0))/12
				var a: float=(j+(1 if k in [1,2] else 0))*PI/6
				var xy:=Vector2.from_angle(angle)*sin(a)
				var radial:=axes.x*xy.x+axes.y*xy.y
				var pos:=p+r*(radial*.9+n*(.25+.53*cos(a)))
				lens_vertex(pos,radial+n*cos(a),Vector2.ONE*.5+xy*.5,tint,0)
