extends RefCounted
## Frame timings (Settings → Display → Frame timings): how long the game's own
## systems take on this device, in milliseconds a frame, averaged over half a
## second, beside the engine's script and render time. The main sections also
## show their longest frame: the simulation steps 25 times a second, and it is
## the frame with a step in it that misses the display's refresh, which an
## average hides. Off, each section costs one test of a flag.
##
## A system times itself:
##   var since := FrameProfile.begin()
##   ...work...
##   FrameProfile.add("Small fish", since)

## Sections in the order they are shown; nested ones are indented (their time
## is part of the section above them).
const SECTIONS := [
	["Game", 0], ["Simulation", 1],
	["World view", 0], ["Effects", 1], ["Engine trails", 2], ["Wake", 2],
	["Wrecks", 2], ["Weapons", 2], ["Bubbles and blasts", 2], ["Distortion", 2],
	["Ocean", 0], ["Water light", 1], ["Headlights", 1], ["Small fish", 1],
	["Particles", 1],
	["Contacts", 0],
]

static var enabled := false
static var spent := {}
static var longest := {}

static func begin() -> int:
	return Time.get_ticks_usec() if enabled else 0

static func add(section: String, since: int) -> void:
	if not enabled: return
	var took := Time.get_ticks_usec()-since
	spent[section]=int(spent.get(section,0))+took
	longest[section]=maxi(int(longest.get(section,0)),took)

static func take(frames: int) -> Dictionary:
	"""Each section's milliseconds a frame since the last take, then start
	afresh."""
	var result := {}
	for section in spent: result[section]=float(spent[section])/1000.0/maxi(frames,1)
	spent.clear();longest.clear()
	return result

static func report(frames: int, viewport: Viewport) -> String:
	var peaks := longest.duplicate()
	var timings := take(frames)
	var lines: Array[String]=[]
	for entry in SECTIONS:
		if not timings.has(entry[0]):continue
		var line := "%s%s %.2f ms"%["  ".repeat(entry[1]),entry[0],timings[entry[0]]]
		if entry[1]==0:line+=" · peak %.2f"%(float(peaks.get(entry[0],0))/1000.0)
		lines.append(line)
	# TIME_PROCESS is the longest frame of the last second, not an average.
	lines.append("Longest frame %.2f ms · physics %.2f ms"%[Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0])
	if viewport!=null:
		var rid := viewport.get_viewport_rid()
		lines.append("Render CPU %.2f ms · GPU %.2f ms"%[RenderingServer.viewport_get_measured_render_time_cpu(rid)+RenderingServer.get_frame_setup_time_cpu(),RenderingServer.viewport_get_measured_render_time_gpu(rid)])
	return "\n".join(lines)

static func set_enabled(on: bool, viewport: Viewport) -> void:
	enabled=on;spent.clear();longest.clear()
	if viewport!=null:RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),on)
