extends PanelContainer
## The one settings screen. The title, the pause menu and the station's System
## page all open this panel, so every option lives in one place with one name.
## It reads and writes the settings file itself and reports each change, so the
## host only applies what changed: the dive to its running systems, the title
## to its backdrop and music.
signal changed(section: String, key: String)
signal closed

const StationTheme = preload("res://native/presentation/station_theme.gd")
const StationIcon = preload("res://native/presentation/station_icon.gd")
const Display = preload("res://native/presentation/display_settings.gd")
const WorldSettings = preload("res://native/presentation/world_settings.gd")
const Spacing = preload("res://native/simulation/world_spacing.gd")
const OceanOptions = preload("res://native/presentation/ocean_options.gd")
const Headlights = preload("res://native/presentation/headlight_options.gd")
const Quality = preload("res://native/presentation/graphics_quality.gd")
const RendererChoice = preload("res://native/platform/renderer_choice.gd")
const Pad = preload("res://native/input/flight_controls.gd")
const EngineLanguage = preload("res://native/presentation/engine_language.gd")
const Reconstruction = preload("res://native/textures/reconstructed_textures.gd")
const ReconstructionDialog = preload("res://native/presentation/reconstruction_dialog.gd")
const DiscordPresence = preload("res://native/platform/discord_presence.gd")
enum FishingFeedback { LINE, TIMER, BOTH, NONE }

## Tabs in order of how often they are reached for: sound first, input last
## but one, and the world rules that only matter between dives at the end.
const TABS := [["audio","Audio","audio"],["graphics","Graphics","graphics"],["display","Display","fullscreen"],
	["controls","Controls","controls"],["gameplay","Gameplay","world"]]
const CONTROL_PAGES := {"steering":"Steering","gamepad":"Gamepad","touch":"Touch controls","bindings":"Key bindings","reference":"Control reference"}
const DEFAULT_KEYS := {"left":KEY_A,"right":KEY_D,"up":KEY_UP,"throttle_up":KEY_W,"throttle_down":KEY_S,"down":KEY_DOWN,"fire":KEY_SPACE,"harpoon":KEY_F,"auto_fire":KEY_Q,"camera":KEY_C,"boost":KEY_SHIFT,"bank":KEY_TAB,"dock":KEY_E,"map":KEY_M,"autopilot":KEY_R,"time":KEY_T,"lights":KEY_L,"roll_left":KEY_Z,"roll_right":KEY_X,"free_look":KEY_ALT,"save":KEY_F5,"fullscreen":KEY_F11}

## Menu navigation, bound apart from steering and free to share its keys, so
## a player who steers with WASD can move through menus with them too. The
## arrow keys and the D-pad always work as well.
const MENU_KEYS := {"menu_up":KEY_UP,"menu_down":KEY_DOWN,"menu_left":KEY_LEFT,"menu_right":KEY_RIGHT}
const MENU_ACTIONS := {"menu_up":"ui_up","menu_down":"ui_down","menu_left":"ui_left","menu_right":"ui_right"}
## The key events the menu bindings added to the interface's actions.
static var menu_events: Array=[]

## The saved menu keys into the interface's own navigation actions.
static func apply_menu_keys(config: ConfigFile) -> void:
	for added in menu_events:
		if InputMap.has_action(added[0]) and InputMap.action_has_event(added[0],added[1]):InputMap.action_erase_event(added[0],added[1])
	menu_events.clear()
	for action in MENU_KEYS:
		var value: Variant=config.get_value("keys",action,MENU_KEYS[action])
		var code: int=int(value) if value is int or value is float else MENU_KEYS[action]
		# The arrows are already there.
		if code<=0 or code==MENU_KEYS[action] or OS.get_keycode_string(code).is_empty():continue
		var event := InputEventKey.new();event.physical_keycode=code
		InputMap.action_add_event(MENU_ACTIONS[action],event);menu_events.append([MENU_ACTIONS[action],event])

## Reopening settings returns to the tab last used, in the title or a dive.
static var last_section := "audio"

var settings_path := ""
var golden := false
var touch := false
## What only the host can do, each optional: "fullscreen", "layout_editor",
## "touch_active", "calibrate", "motion_enable", "buzz", "world_note",
## "auto_title" (the track Auto resolves to), "text" (imported game text) and
## "content_language" (the imported game's language code).
var host := {}
var section := "audio"
var subpage := ""
var binding := ""
var binding_notice := ""
var focus_key := ""
var scroll: ScrollContainer
var column: VBoxContainer
var tab_bar: GridContainer
var subtitle: Label
var legend: HFlowContainer
var back_button: Button
## The dropdown list currently open, so its first and last choices can wrap.
var open_popup: PopupMenu
var fonts := {}
var rebuild_revision := 0

func configure(path: String, capabilities: Dictionary, gold := false, touch_sized := false) -> void:
	settings_path=path;host=capabilities;golden=gold;touch=touch_sized

func _ready() -> void:
	name="Settings"
	set_meta("focus_scope",true)
	focus_mode=Control.FOCUS_NONE
	# It sits over a paused dive and must still follow the window.
	process_mode=Node.PROCESS_MODE_ALWAYS
	get_parent().resized.connect(fit)

func _process(_delta: float) -> void:
	# The canvas is rescaled after a window change, and a size set in the same
	# frame as that change does not always hold; keep to the wanted frame.
	if visible: fit()

func open(first := "") -> void:
	section=first if first in tab_ids() else last_section
	subpage=""
	if first in CONTROL_PAGES: section="controls";subpage=first
	binding="";binding_notice="";focus_key=""
	build_chrome()
	show();fit()
	rebuild()

func tab_ids() -> Array:
	return TABS.map(func(tab): return tab[0])

func tab_name(id: String) -> String:
	match id:
		"audio": return tr("Audio")
		"graphics": return tr("Graphics")
		"display": return tr("Display")
		"controls": return tr("Controls")
		"gameplay": return tr("Gameplay")
	return id.capitalize()

func control_page_name(id: String) -> String:
	match id:
		"steering": return tr("Steering")
		"gamepad": return tr("Gamepad")
		"touch": return tr("Touch controls")
		"bindings": return tr("Key bindings")
		"reference": return tr("Control reference")
	return id.capitalize()

func title_music_names() -> Array:
	return [tr("Auto"),tr("Intro"),tr("Station")]

func strafe_names() -> Array:
	return [tr("Auto · strafe unless on touch"),tr("Always strafe"),tr("Always turn")]

func touch_mode_names() -> Array:
	return [tr("Auto"),tr("On"),tr("Off")]

func colours() -> Dictionary:
	return StationTheme.palette(golden)

func spaced(spacing: int) -> FontVariation:
	if not fonts.has(spacing): fonts[spacing]=StationTheme.spaced(get_theme_font("font","Label"),spacing)
	return fonts[spacing]

func fit() -> void:
	"""One size for every tab, so switching tabs never moves the frame."""
	var room: Vector2=get_parent().size
	var wanted:=Vector2(minf(780,room.x-(24.0 if room.x<560 else 48.0)),minf(room.y-(24.0 if room.y<560 else 48.0),760))
	if tab_bar!=null:
		var columns := tab_columns(wanted.x-get_theme_stylebox("panel").get_minimum_size().x)
		if tab_bar.columns!=columns: tab_bar.columns=columns
	if size!=wanted: size=wanted
	if position!=((room-size)*.5).round(): position=((room-size)*.5).round()

func tab_columns(inner: float) -> int:
	"""All five tabs in a row when they fit, else rows of three or two: an
	upright phone is too narrow for one row."""
	var tabs := tab_bar.get_children()
	for columns in [5,3,2]:
		# A grid column is as wide as its widest tab.
		var needed: float=(columns-1)*8.0
		for place in columns:
			var widest := 0.0
			for at in range(place,tabs.size(),columns): widest=maxf(widest,tabs[at].get_combined_minimum_size().x)
			needed+=widest
		if needed<=inner: return columns
	return 1

# ---------------------------------------------------------------- the file

func load_config() -> ConfigFile:
	var config := ConfigFile.new();config.load(settings_path);return config

func put(section_name: String, key: String, value: Variant, rebuild_after := true) -> void:
	var config := load_config();config.set_value(section_name,key,value)
	Quality.mark_chosen(config,section_name,key)
	DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir());config.save(settings_path)
	if MENU_KEYS.has(key):apply_menu_keys(config)
	changed.emit(section_name,key)
	if rebuild_after: rebuild(true)

func flag(section_name: String, key: String, fallback: bool) -> bool:
	return config_flag(load_config(),section_name,key,fallback)

static func config_flag(config: ConfigFile, section_name: String, key: String, fallback: bool) -> bool:
	var value: Variant=config.get_value(section_name,key,fallback)
	return bool(value) if value is bool or value is int else fallback

func number(section_name: String, key: String, fallback: float, low: float, high: float) -> float:
	"""The file is text a player can edit: a wrong type, NAN or INF is the default."""
	var value: Variant=load_config().get_value(section_name,key,fallback)
	if value is not float and value is not int: return fallback
	if not is_finite(float(value)): return fallback
	return clampf(float(value),low,high)

func index(section_name: String, key: String, fallback: int, highest: int) -> int:
	var value: Variant=load_config().get_value(section_name,key,fallback)
	if value is not int and value is not float: return fallback
	if value is float and not is_finite(value): return fallback
	return clampi(int(value),0,highest)

func modern() -> bool:
	var config := load_config()
	return bool(config.get_value("graphics","modern",config.get_value("graphics","materials",true)))

func forward_plus() -> bool:
	return RenderingServer.get_current_rendering_method()=="forward_plus"

## A key added by an update takes its default only while no other binding
## holds it, so a saved layout never gains a key that does two things.
static func default_key(config: ConfigFile, action: String) -> int:
	if MENU_KEYS.has(action):return MENU_KEYS[action]
	var key: int=DEFAULT_KEYS[action]
	if config.has_section_key("keys",action):return key
	var taken: Array=[]
	for other in DEFAULT_KEYS:
		var value: Variant=config.get_value("keys",other,DEFAULT_KEYS[other])
		if other!=action and (value is int or value is float):taken.append(int(value))
	for spare in [key,KEY_F,KEY_G,KEY_V,KEY_B,KEY_H,KEY_J,KEY_K,KEY_N]:
		if spare not in taken:return spare
	return key

func keycode(action: String) -> int:
	var config := load_config();var fallback := default_key(config,action)
	var value: Variant=config.get_value("keys",action,fallback)
	if value is not int and value is not float: return fallback
	var code := int(value)
	return code if code>0 and not OS.get_keycode_string(code).is_empty() else fallback

func can(capability: String) -> bool:
	return host.has(capability) and host[capability] is Callable and host[capability].is_valid()

func text(id: int, fallback: String) -> String:
	var found: String=host.text.call(id) if can("text") else ""
	return fallback if found.is_empty() else found

# ---------------------------------------------------------------- the frame

func build_chrome() -> void:
	for child in get_children(): remove_child(child);child.queue_free()
	add_theme_stylebox_override("panel",StationTheme.panel(golden))
	var shell := VBoxContainer.new();shell.add_theme_constant_override("separation",12);add_child(shell)
	var header := HBoxContainer.new();header.add_theme_constant_override("separation",12);shell.add_child(header)
	var titles := VBoxContainer.new();titles.size_flags_horizontal=Control.SIZE_EXPAND_FILL;titles.add_theme_constant_override("separation",4);header.add_child(titles)
	var heading := plain(tr("Settings").to_upper(),26,titles);heading.name="Heading"
	heading.add_theme_font_override("font",spaced(7));heading.add_theme_color_override("font_color",colours().text);heading.autowrap_mode=TextServer.AUTOWRAP_OFF
	var rule := ColorRect.new();rule.color=colours().accent;rule.custom_minimum_size=Vector2(56,2);rule.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN;titles.add_child(rule)
	subtitle=caption("",11,titles,3);subtitle.name="Subtitle"
	back_button=styled_button(tr("Back").to_upper(),back,header);back_button.name="Back"
	icon_on(back_button,"back",18)
	back_button.size_flags_horizontal=Control.SIZE_SHRINK_END;back_button.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	back_button.custom_minimum_size=Vector2(128,48 if touch else 40);back_button.add_theme_font_override("font",spaced(4))
	back_button.set_meta("option","back")
	tab_bar=GridContainer.new();tab_bar.name="Tabs";tab_bar.add_theme_constant_override("h_separation",8);tab_bar.add_theme_constant_override("v_separation",8);shell.add_child(tab_bar)
	for tab in TABS:
		var node := styled_button(tab_name(tab[0]),func(): switch_to(tab[0],true),tab_bar)
		node.name="Tab_"+tab[0];node.set_meta("option","tab_"+tab[0]);node.set_meta("tab",tab[0])
		icon_on(node,tab[2],22)
		node.add_theme_font_override("font",spaced(2));node.add_theme_font_size_override("font_size",17 if touch else 16)
	scroll=ScrollContainer.new();scroll.name="Scroll";scroll.follow_focus=true;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(scroll)
	# Room between the rows and the scroll bar.
	var gutter := MarginContainer.new();gutter.name="Gutter";gutter.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right",18 if touch else 14);scroll.add_child(gutter)
	column=VBoxContainer.new();column.name="Rows";column.size_flags_horizontal=Control.SIZE_EXPAND_FILL;column.add_theme_constant_override("separation",8);gutter.add_child(column)
	legend=HFlowContainer.new();legend.name="KeyLegend";legend.add_theme_constant_override("h_separation",8);legend.add_theme_constant_override("v_separation",6);shell.add_child(legend)
	legend.visible=not touch
	for entry in [["ESC / B",tr("Back")],["LB / RB",tr("Section")],["D-PAD / ARROWS",tr("Navigate")],["ENTER / A",tr("Select")]]:
		var boxed := StationTheme.frame(Color(0,0,0,0),colours().edge,0);boxed.set_content_margin_all(3);boxed.content_margin_left=7;boxed.content_margin_right=7
		var key := caption(entry[0],10,legend,1);key.add_theme_stylebox_override("normal",boxed)
		var meaning := caption(entry[1],10,legend,2);meaning.add_theme_color_override("font_color",colours().faint)
		meaning.custom_minimum_size.x=meaning.get_minimum_size().x+14

func refresh_tabs() -> void:
	for node in tab_bar.get_children():
		var current: bool=node.get_meta("tab")==section
		# The open tab keeps its lit frame whether or not it holds focus.
		var skin := StationTheme.button_state(golden,"focus" if current else "normal");skin.content_margin_left=44
		node.add_theme_stylebox_override("normal",skin)
		node.add_theme_color_override("font_color",colours().text if current else colours().dim)
		node.custom_minimum_size.y=56 if touch else 44
	var place: String=tab_name(section)
	if not subpage.is_empty(): place+="  ›  "+control_page_name(subpage)
	subtitle.text=place.to_upper()

func switch_to(id: String, keep_tab_focus := false) -> void:
	if binding!="": binding=""
	section=id;last_section=id;subpage="";binding_notice=""
	focus_key="tab_"+id if keep_tab_focus else ""
	scroll.scroll_vertical=0
	rebuild()

func cycle_tab(step: int) -> void:
	var ids := tab_ids()
	switch_to(ids[(ids.find(section)+step+ids.size())%ids.size()])

func back() -> void:
	if binding!="":
		binding="";rebuild();return
	if not subpage.is_empty():
		focus_key=subpage;subpage="";binding_notice="";rebuild();return
	hide();closed.emit()

func _input(event: InputEvent) -> void:
	if not visible or not is_inside_tree() or ReconstructionDialog.is_open(): return
	if is_instance_valid(restart_box):
		if (event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE) or (event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_B):
			close_restart();get_viewport().set_input_as_handled()
		return
	# A dropdown's first choice is where most settings open, and the stock list
	# stops there instead of wrapping; with a pad the up direction then does
	# nothing at all. Let both ends continue round the list.
	if is_instance_valid(open_popup) and open_popup.visible and open_popup.item_count>0:
		# Drive the list ourselves rather than relying on PopupMenu's stock
		# navigation. It neither wraps at the ends nor always scrolls the
		# focused row into view when the pad sends a directional event.
		var step: int=-1 if event.is_action_pressed("ui_up",true) else (1 if event.is_action_pressed("ui_down",true) else 0)
		if step!=0:
			var count:=open_popup.item_count
			var focused:=open_popup.get_focused_item()
			if focused<0:focused=0 if step<0 else -1
			var next:=posmod(focused+step,count)
			open_popup.set_focused_item(next);open_popup.scroll_to_item(next)
			get_viewport().set_input_as_handled();return
	if scroll!=null:
		# A pointer may hit the visible part of a clipped row. Focusing it on
		# press must not move the target before the release activates it.
		if (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
			if scroll.get_global_rect().has_point(event.position):scroll.follow_focus=false
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			scroll.follow_focus=true
	if binding!="" and event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if event.physical_keycode==KEY_ESCAPE or event.keycode==KEY_ESCAPE:
			binding="";rebuild();return
		# Menu keys may repeat the steering keys, never each other.
		for action in (MENU_KEYS if MENU_KEYS.has(binding) else DEFAULT_KEYS):
			if action!=binding and keycode(action)==event.physical_keycode:
				binding_notice=tr("%s is already assigned to %s.")%[OS.get_keycode_string(event.physical_keycode),action_name(action)];rebuild();return
		var action := binding;binding="";binding_notice="";focus_key="key_"+action
		put("keys",action,event.physical_keycode)
		return
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index==JOY_BUTTON_LEFT_SHOULDER: cycle_tab(-1);get_viewport().set_input_as_handled();return
		if event.button_index==JOY_BUTTON_RIGHT_SHOULDER: cycle_tab(1);get_viewport().set_input_as_handled();return
		if event.button_index==JOY_BUTTON_B: back();get_viewport().set_input_as_handled();return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		back();get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- the rows

func plain(value: String, font_size: int, parent: Node) -> Label:
	var node := Label.new();node.text=value;node.add_theme_font_size_override("font_size",font_size)
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(node);return node

func caption(value: String, font_size: int, parent: Node, spacing: int) -> Label:
	var node := plain(value.to_upper(),font_size,parent);node.add_theme_font_override("font",spaced(spacing))
	node.add_theme_color_override("font_color",colours().dim);node.autowrap_mode=TextServer.AUTOWRAP_OFF
	node.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	return node

func note(value: String) -> Label:
	var node := plain(value,14,column);node.add_theme_color_override("font_color",colours().dim)
	return node

func group(value: String) -> void:
	"""A small heading over a run of related rows."""
	var spacer := Control.new();spacer.custom_minimum_size.y=4;column.add_child(spacer)
	caption(value,11,column,3).add_theme_color_override("font_color",colours().accent)

func styled_button(value: String, action: Callable, parent: Node) -> Button:
	var node := Button.new();node.text=value
	for state in ["normal","hover","pressed","focus","disabled"]: node.add_theme_stylebox_override(state,StationTheme.button_state(golden,state))
	var palette := colours()
	node.add_theme_color_override("font_color",palette.text);node.add_theme_color_override("font_focus_color",Color.WHITE);node.add_theme_color_override("font_hover_color",Color.WHITE)
	node.add_theme_color_override("font_disabled_color",palette.faint)
	node.alignment=HORIZONTAL_ALIGNMENT_LEFT;node.custom_minimum_size.y=64 if touch else 44
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL;node.add_theme_font_size_override("font_size",20 if touch else 16)
	node.pressed.connect(action);parent.add_child(node)
	return node

func icon_on(node: Button, icon: String, extent: float) -> void:
	var mark := StationIcon.new(icon,node.get_theme_color("font_color"),extent);node.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT);mark.offset_left=12;mark.offset_right=12+extent;mark.offset_top=-extent*.5;mark.offset_bottom=extent*.5
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style := node.get_theme_stylebox(state) as StyleBoxFlat
		if style!=null: style.content_margin_left=22+extent

func row(title: String, value: String, key: String, action: Callable, parent: Node=null) -> Button:
	"""A setting: its name on the left, its current value on the right. The
	key is where focus comes back to after the row rebuilds the page."""
	var node := styled_button(title,func(): focus_key=key;action.call(),parent if parent!=null else column)
	node.set_meta("option",key);node.name="Row_"+key
	node.accessibility_name=title+(" · "+value if not value.is_empty() else "")
	if not value.is_empty():
		var shown := Label.new();shown.name="Value";shown.text=value;shown.mouse_filter=Control.MOUSE_FILTER_IGNORE
		shown.add_theme_font_size_override("font_size",18 if touch else 15);shown.add_theme_color_override("font_color",colours().value)
		shown.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;shown.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		shown.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		node.add_child(shown);shown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shown.offset_right=-16;shown.offset_left=16
		node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		node.resized.connect(func(): make_room(node,shown))
		shown.minimum_size_changed.connect(func(): make_room.call_deferred(node,shown))
		make_room(node,shown)
	return node

func make_room(node: Button, shown: Label) -> void:
	"""Use two lines when a translated name and value cannot share the row.
	Reserving the value's full width used to squeeze long names down to one
	letter per line. Both get the row's width in the stacked layout."""
	if not is_instance_valid(node) or not is_instance_valid(shown):return
	var extra: float=-shown.offset_right-16
	var title_width:=node.get_theme_font("font").get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,node.get_theme_font_size("font_size")).x
	var value_width:=shown.get_theme_font("font").get_string_size(shown.text,HORIZONTAL_ALIGNMENT_LEFT,-1,shown.get_theme_font_size("font_size")).x
	var stacked: bool=title_width+value_width+42+extra>node.size.x
	var right: float=16+extra if stacked else value_width+28+extra
	shown.offset_left=14 if stacked else node.size.x-16-extra-value_width
	# Measure after assigning the width: a value changed from On to a long
	# translated choice must not retain its height from the old narrow slot.
	var value_height:=shown.get_minimum_size().y
	var bottom: float=value_height+12 if stacked else 6
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style := node.get_theme_stylebox(state) as StyleBoxFlat
		if style!=null:
			if style.content_margin_right!=right:style.content_margin_right=right
			if style.content_margin_bottom!=bottom:style.content_margin_bottom=bottom
	shown.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if stacked else HORIZONTAL_ALIGNMENT_RIGHT
	shown.anchor_top=1.0 if stacked else 0.0
	shown.offset_top=-value_height-6 if stacked else 0.0
	shown.offset_bottom=-6 if stacked else 0.0

func show_value(node: Button, text: String) -> void:
	"""Another value for a row already built, with room made for it."""
	var shown := node.get_node("Value") as Label
	shown.text=text;node.accessibility_name=node.text+" · "+text
	make_room(node,shown)

func toggle(title: String, section_name: String, key: String, fallback: bool, on_text := "", off_text := "", parent: Node=null) -> Button:
	var value := flag(section_name,key,fallback)
	if on_text.is_empty(): on_text=tr("On")
	if off_text.is_empty(): off_text=tr("Off")
	return row(title,on_text if value else off_text,key,func(): put(section_name,key,not value),parent)

func chooser(title: String, names: Array, current: int, key: String, choose: Callable, parent: Node=null, shown_text := "") -> Button:
	"""A dropdown: the row shows the current choice and opens the list of
	them below it. A value outside the list (Custom) shows shown_text."""
	var chosen: bool=current>=0 and current<names.size()
	var node := row(title,str(names[current]) if chosen else shown_text,key,func():pass,parent)
	# The list itself is an OptionButton behind the row: it places the popup,
	# follows the window's scale and takes keys, pad and touch.
	var list := OptionButton.new();list.name="List"
	list.focus_mode=Control.FOCUS_NONE;list.mouse_filter=Control.MOUSE_FILTER_IGNORE;list.self_modulate=Color(1,1,1,0)
	for i in names.size():list.add_item(str(names[i]),i)
	list.selected=current if chosen else -1
	StationTheme.style_popup(list.get_popup(),golden,touch)
	node.add_child(list);node.move_child(list,0);list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	list.item_selected.connect(func(index):
		focus_key=key
		if index!=current: choose.call(index)
		else: restore_focus())
	# A press outside an open list closes it; the same press on this row must
	# not open it again straight away.
	list.get_popup().popup_hide.connect(func():
		list.set_meta("closed_at",Time.get_ticks_msec())
		if open_popup==list.get_popup():open_popup=null)
	node.pressed.connect(func():
		if Time.get_ticks_msec()-int(list.get_meta("closed_at",-10000))<300:return
		open_popup=list.get_popup()
		list.show_popup()
		# Embedded menus include the frame's padding after placement. Keep
		# that last few pixels, and every choice, inside the scaled viewport.
		var popup := list.get_popup()
		# A long list opens at its top in Godot, even when the focused choice is
		# far down it; bring the current choice into view before the player
		# presses Up against an invisible first row.
		if popup.get_focused_item()>=0:popup.scroll_to_item(popup.get_focused_item())
		if popup.is_embedded():
			var bounds := get_viewport().get_visible_rect()
			var low := bounds.position+Vector2(6,6)
			popup.position=Vector2i(Vector2(popup.position).clamp(low,(bounds.end-Vector2(popup.size)-Vector2(6,6)).max(low))))
	var arrow := StationIcon.new("down",colours().accent,14 if not touch else 18);node.add_child(arrow)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	var extent: float=arrow.custom_minimum_size.x
	arrow.offset_left=-16-extent;arrow.offset_right=-16;arrow.offset_top=-extent*.5;arrow.offset_bottom=extent*.5
	var value := node.get_node_or_null("Value") as Label
	if value!=null:value.offset_right=-24-extent
	if value!=null:make_room(node,value)
	return node

func slider(title: String, section_name: String, key: String, fallback: float, low: float, high: float, step: float, percent := false) -> HSlider:
	var line := HBoxContainer.new();line.add_theme_constant_override("separation",16);column.add_child(line)
	line.custom_minimum_size.y=56 if touch else 44
	var words := plain(title,20 if touch else 16,line);words.size_flags_horizontal=Control.SIZE_FILL;words.custom_minimum_size.x=200 if size.x>=700 else 130
	words.add_theme_color_override("font_color",colours().text);words.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;words.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var node := HSlider.new();node.name="Slider_"+key;node.set_meta("option",key)
	node.min_value=low;node.max_value=high;node.step=step;node.value=number(section_name,key,fallback,low,high)
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL;node.size_flags_vertical=Control.SIZE_SHRINK_CENTER;node.custom_minimum_size.y=32
	node.focus_mode=Control.FOCUS_ALL;line.add_child(node)
	# The wheel scrolls the page; it never moves a slider under the pointer.
	node.scrollable=false
	var amount := plain("",18 if touch else 15,line);amount.size_flags_horizontal=Control.SIZE_SHRINK_END;amount.custom_minimum_size.x=56
	amount.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;amount.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;amount.add_theme_color_override("font_color",colours().value)
	var show_amount := func(value: float): amount.text="%d%%"%roundi(value*100) if percent else "%.2f"%value
	show_amount.call(node.value)
	node.value_changed.connect(func(value):
		show_amount.call(value)
		put(section_name,key,value,false))
	return node

func sub_row(title: String, key: String) -> Button:
	"""A row that opens a page of its own. It shows an arrow, never a value: a
	value there reads as a choice made on the row itself."""
	var node := row(title,"",key,func(): subpage=key;focus_key="";scroll.scroll_vertical=0;rebuild())
	var arrow := StationIcon.new("next",colours().accent,20);node.add_child(arrow)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT);arrow.offset_left=-36;arrow.offset_right=-16;arrow.offset_top=-10;arrow.offset_bottom=10
	return node

# ---------------------------------------------------------------- the pages

func rebuild(preserve_scroll := false) -> void:
	if column==null: return
	rebuild_revision+=1
	var previous_scroll := scroll.scroll_vertical
	# Refocusing a replacement row before containers finish laying it out
	# can scroll to a temporary position, even when the row was visible.
	if preserve_scroll:scroll.follow_focus=false
	for child in column.get_children(): column.remove_child(child);child.queue_free()
	refresh_tabs()
	match section:
		"audio": audio_page()
		"graphics": graphics_page()
		"display": display_page()
		"controls":
			match subpage:
				"steering": steering_page()
				"gamepad": gamepad_page()
				"touch": touch_page()
				"bindings": bindings_page()
				"reference": reference_page()
				_: controls_page()
		"gameplay": gameplay_page()
	restore_focus.call_deferred()
	if preserve_scroll:restore_scroll.call_deferred(previous_scroll,rebuild_revision)
	else:scroll.follow_focus=true

func restore_scroll(position_y: int, revision: int) -> void:
	if not is_inside_tree():return
	await get_tree().process_frame
	if not is_inside_tree() or revision!=rebuild_revision:return
	scroll.scroll_vertical=position_y
	# Navigation still brings newly focused rows into view normally.
	scroll.follow_focus=true

func restore_focus() -> void:
	if not is_inside_tree() or not visible or not is_instance_valid(column) or ReconstructionDialog.is_open(): return
	# The restart question keeps the focus until it is answered.
	if is_instance_valid(restart_box):
		var answer: Control=restart_box.find_child("RestartNow",true,false)
		var held: Control=get_viewport().gui_get_focus_owner()
		if answer!=null and (held==null or not restart_box.is_ancestor_of(held)): answer.grab_focus()
		return
	var wanted := focus_key;focus_key=""
	if not wanted.is_empty():
		var found := find_option(self,wanted)
		if found!=null: found.grab_focus();return
	var owner: Control=get_viewport().gui_get_focus_owner()
	if owner!=null and is_ancestor_of(owner) and owner.is_visible_in_tree(): return
	for node in column.find_children("*","",true,false):
		if node is Control and node.focus_mode==Control.FOCUS_ALL and node.is_visible_in_tree() and not (node is BaseButton and node.disabled):
			node.grab_focus();return

func find_option(node: Node, key: String) -> Control:
	if node is Control and node.get_meta("option","")==key and node.is_visible_in_tree() and not (node is BaseButton and node.disabled): return node
	for child in node.get_children():
		var found := find_option(child,key)
		if found!=null: return found
	return null

func audio_page() -> void:
	group(tr("Volume"))
	slider(tr("Music"),"audio","music",0.65,0.0,1.0,0.05,true)
	slider(tr("Sound effects"),"audio","effects",0.75,0.0,1.0,0.05,true)
	slider(tr("Dialogue volume"),"audio","dialogue",0.93,0.0,1.0,0.05,true)
	toggle(tr("Game audio"),"graphics","audio",true)
	var weapons := toggle(tr("Added weapon sounds"),"audio","weapon_sounds",true)
	weapons.tooltip_text=tr("Gun and rocket launch sounds. Off restores the original audio; harpoons keep their original sound in either mode.")
	group(tr("Music"))
	var choice := index("audio","title_music",0,2)
	var auto_track: String=host.auto_title.call() if can("auto_title") else ""
	var names := title_music_names()
	if not auto_track.is_empty(): names[0]=tr("Auto · %s")%{"intro":names[1],"station":names[2]}.get(auto_track,auto_track.capitalize())
	chooser(tr("Menu and opening music"),names,choice,"title_music",func(next): put("audio","title_music",next))
	note(tr("Auto: Intro for version 1.0.3 JARs, Station for 1.0.8. Stations always play Station."))

func graphics_page() -> void:
	var enhanced := modern()
	var preset := Quality.current(load_config())
	var presets: Array=Quality.preset_names()
	var best := Quality.recommended(load_config())
	if best>=0: presets[best]=tr("%s (Recommended)")%presets[best]
	chooser(tr("Preset"),presets,preset,"preset",choose_preset,null,tr("Custom"))
	note(tr("Classic matches the original's lighting. The others add lights, fog and shading, and set shadows, volumetric light and surface shading. Changing one of those makes the preset Custom."))
	note(tr("Renderer, upscaling, antialiasing and shadow quality are in Display."))
	var weapons := toggle(tr("Enhanced weapon effects"),"graphics","weapon_effects",true)
	weapons.tooltip_text=tr("New projectile, harpoon and impact visuals. Independent of lighting and weapon sounds.")
	group(tr("Enhanced lighting"))
	graphics_options(["headlight_mode","blue_headlights","cabin_lights","warm_station_lights","cool_lighting","filtered_sunlight"])
	var strength := slider(tr("Headlight brightness"),"graphics","headlight_strength",Quality.HEADLIGHT_HIGH,Quality.HEADLIGHT_LOW,Quality.HEADLIGHT_HIGH,0.05,true)
	strength.editable=enhanced and Headlights.casts_light(Headlights.read(load_config()))
	strength.tooltip_text=tr("How strongly the headlights light the water and nearby surfaces.")
	group(tr("Ocean atmosphere"))
	graphics_options(["volumetric","deep_darkness","regional_water","marine_snow","motion_cues","small_fish","engine_trails","bioluminescence","explosion_aftermath"])
	var colour := slider(tr("Water colour"),"graphics","water_colour",OceanOptions.WATER_COLOUR_DEFAULT,0.0,1.0,0.05,true)
	colour.editable=enhanced
	colour.tooltip_text=tr("How strongly each region's algae tint the open water. Lower is plain blue water, higher the region's own colour.")
	group(tr("Surfaces and textures"))
	graphics_options(["detail","calibrated_materials"])
	var reconstruction := row(tr("Reconstructed textures"),tr("On") if flag("graphics","reconstructed_textures",false) else tr("Off"),"reconstructed_textures",request_reconstruction)
	reconstruction.disabled=not can("content_root") or str(host.content_root.call()).is_empty()
	reconstruction.tooltip_text=tr("Builds sharper textures and shallow surface relief from your imported game. Generated once, saved on this device. Custom texture packs take priority.")
	if reconstruction.disabled:note(tr("Import your DEEP JAR to reconstruct its textures."))
	var textures := graphics_grid()
	for kind in ["station","ship"]:
		var node := toggle(tr("Station texture smoothing") if kind=="station" else tr("Ship texture smoothing"),"graphics",kind+"_smoothing",false,tr("On"),tr("Off"),textures)
		node.tooltip_text=tr("On: smoothly filtered textures. Off: original pixelated textures.")

func request_reconstruction() -> void:
	if ReconstructionDialog.is_open() or not can("content_root"):return
	var content_root := str(host.content_root.call())
	if content_root.is_empty():return
	focus_key="reconstructed_textures"
	if flag("graphics","reconstructed_textures",false):
		if Reconstruction.save_choice(settings_path,Reconstruction.inspect(content_root),false)!=OK:
			var error_dialog := ReconstructionDialog.new();get_parent().add_child(error_dialog)
			await error_dialog.settings_error();get_parent().remove_child(error_dialog);error_dialog.queue_free()
	else:
		var dialog := ReconstructionDialog.new();get_parent().add_child(dialog)
		await dialog.run(content_root,settings_path,false)
		get_parent().remove_child(dialog);dialog.queue_free()
	changed.emit("graphics","reconstructed_textures");rebuild(true)

func choose_preset(preset: int) -> void:
	var config := load_config();Quality.write(config,preset)
	DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir());config.save(settings_path)
	changed.emit("graphics","preset")
	focus_key="preset";rebuild(true)

func performance_options() -> void:
	var enhanced := modern()
	var quality := Quality.read(load_config())
	# The renderer first: what the rows below offer depends on it. Full width,
	# since a choice for the next start is a long value.
	if RendererChoice.available(): renderer_option()
	var grid := graphics_grid()
	var upscalers: Array=Quality.upscalers()
	var chosen := Quality.upscaler(quality)
	var upscaling: Button
	if upscalers.size()>1:
		var names: Array=[tr("Auto · %s")%Quality.upscaler_name(Quality.best_upscaler(upscalers))]+upscalers.map(Quality.upscaler_name)
		var current: int=0 if quality.upscaler==Quality.AUTO else upscalers.find(chosen)+1
		upscaling=chooser(tr("Upscaling"),names,current,"upscaler",func(next): put("view","upscaler",Quality.AUTO if next==0 else upscalers[next-1]),grid)
	else: upscaling=row(tr("Upscaling"),tr("Needs Vulkan"),"upscaler",func():pass,grid);upscaling.disabled=true
	upscaling.tooltip_text=tr("How the 3D view is scaled up below full resolution. FSR 2.2, FSR 3.1, FSR 4, MetalFX temporal and NVIDIA DLSS use earlier frames, replace temporal antialiasing and also smooth edges at full resolution. Auto picks NVIDIA DLSS, then AMD FSR 4 or FSR 3.1, where the graphics card has them.")
	if chosen in Quality.TEMPORAL_UPSCALERS:
		# Their own quality modes in place of a bare percentage.
		var modes: Array=Quality.mode_scales(chosen)
		var mode := chooser(tr("Upscaling mode"),modes.map(func(value): return Quality.mode_name(chosen,value)),modes.find(quality.scale),"render_scale",func(next): put("view","render_scale",modes[next]),grid,"%d%%"%quality.scale)
		mode.tooltip_text=tr("DLAA and Native AA draw at full resolution and only smooth edges. Quality, Balanced and Performance draw fewer pixels and rebuild the detail, for higher frame rates.")
	else:
		var scales: Array=Quality.SCALES
		var resolution := chooser(tr("3D resolution"),scales.map(func(value): return "%d%%"%value),scales.find(quality.scale),"render_scale",func(next): put("view","render_scale",scales[next]),grid)
		resolution.tooltip_text=tr("Draws the 3D view at this share of the display resolution and scales it up. The interface stays sharp.")
	# Only the Windows engine builds with AMD's or NVIDIA's runtime can
	# generate frames, each with its own upscaler.
	if Quality.frame_generation_offered():
		var generation: Button
		if Quality.generates_frames(chosen) or not Quality.single_sampled(chosen): generation=toggle(tr("Frame generation"),"view","frame_generation",false,tr("On"),tr("Off"),grid)
		elif chosen=="dlss": generation=row(tr("Frame generation"),tr("Needs RTX 40 series"),"frame_generation",func():pass,grid)
		else: generation=row(tr("Frame generation"),tr("Not on this GPU"),"frame_generation",func():pass,grid)
		generation.disabled=not Quality.generates_frames(chosen)
		generation.tooltip_text=tr("Adds a generated frame after every drawn frame while flying, for smoother motion with slightly more input delay. Needs AMD FSR 3.1 or FSR 4 upscaling, or NVIDIA DLSS on an RTX 40-series or newer graphics card. Menus stop it. The FPS counter shows the frames displayed, and the frames drawn beside them.")
	var msaa := chooser(tr("Multisample antialiasing"),Quality.msaa_names(),quality.msaa,"msaa",func(next): put("view","msaa",next),grid)
	msaa.disabled=Quality.single_sampled(chosen)
	msaa.tooltip_text=tr("Smooths the edges of models.")
	var taa: Button
	if forward_plus(): taa=toggle(tr("Temporal antialiasing"),"view","temporal_aa",false,tr("On"),tr("Off"),grid)
	else: taa=row(tr("Temporal antialiasing"),tr("Needs Vulkan"),"temporal_aa",func():pass,grid)
	taa.disabled=not forward_plus() or chosen in Quality.TEMPORAL_UPSCALERS
	taa.tooltip_text=tr("Smooths edges further; slightly blurs motion.")
	var shadows := chooser(tr("Shadow quality"),Quality.shadow_names(),quality.shadows if enhanced else -1,"shadows",func(next): put("graphics","shadows",next),grid,tr("Classic"))
	shadows.disabled=not enhanced
	shadows.tooltip_text=tr("Shadows from station lamps, headlights and overhead light. Low and Medium use faster station-lamp shadows that can let a little light through close to a lamp.")

func renderer_name(choice: String) -> String:
	return tr("Automatic") if choice==RendererChoice.AUTO else RendererChoice.name_of(choice)

func renderer_option() -> void:
	var choices: Array=RendererChoice.choices()
	var names: Array=choices.map(renderer_name)
	var chosen: String=RendererChoice.chosen()
	var next: String=RendererChoice.next()
	var running: String=RendererChoice.running()
	var renderer := chooser(tr("Renderer"),names,choices.find(chosen),"renderer",func(index):
		RendererChoice.choose(choices[index]);focus_key="renderer";rebuild(true)
		if RendererChoice.next()!=RendererChoice.running(): ask_restart())
	# Automatic names what it runs. A choice waiting for the next start says
	# so; Vulkan that the engine could not start (it falls back to OpenGL by
	# itself) says that.
	if next!=running:
		if RendererChoice.pending().is_empty() and RendererChoice.started_with.is_empty() and running=="opengl" and next=="vulkan": show_value(renderer,tr("OpenGL · Vulkan unavailable"))
		else: show_value(renderer,tr("%s · after a restart")%renderer_name(next))
	elif chosen==RendererChoice.AUTO: show_value(renderer,tr("Automatic · %s")%renderer_name(running))
	var about := tr("A change applies when the game starts again; the game offers to restart. OpenGL is simpler and can help where a graphics driver draws Vulkan wrongly, with fewer enhanced effects.")
	if RendererChoice.AUTO in choices: about=tr("Automatic starts Direct3D 12 with NVIDIA DLSS on an NVIDIA RTX graphics card and Direct3D 12 with AMD FSR on others, and goes back to Vulkan if that cannot start.")+" "+about
	else: about=tr("Vulkan is the default.")+" "+about
	if "d3d12" in choices: about+=" "+tr("Direct3D 12 adds AMD FSR 3.1 and FSR 4 upscaling and frame generation where the graphics card supports them.")
	if "d3d12_dlss" in choices: about+=" "+tr("Direct3D 12 with NVIDIA DLSS adds DLSS upscaling, and DLSS Frame Generation on RTX 40-series and newer graphics cards.")
	renderer.tooltip_text=about

## The restart offer after a renderer change, over the settings.
var restart_box: Control

func ask_restart() -> void:
	if is_instance_valid(restart_box): return
	restart_box=Control.new();restart_box.name="RestartPrompt";restart_box.mouse_filter=Control.MOUSE_FILTER_STOP;add_child(restart_box);restart_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new();dim.color=Color(0,0,0,.6);dim.mouse_filter=Control.MOUSE_FILTER_IGNORE;restart_box.add_child(dim);dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new();centre.mouse_filter=Control.MOUSE_FILTER_IGNORE;restart_box.add_child(centre);centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := PanelContainer.new();box.add_theme_stylebox_override("panel",StationTheme.panel(golden));box.custom_minimum_size.x=minf(520,size.x-48);centre.add_child(box)
	var lines := VBoxContainer.new();lines.add_theme_constant_override("separation",14);box.add_child(lines)
	plain(tr("Renderer"),20,lines).add_theme_color_override("font_color",colours().text)
	var message := tr("The renderer changes when the game starts again. Restart now?")
	if can("unsaved"): message+=" "+tr("Progress since your last save will be lost.")
	plain(message,16,lines).add_theme_color_override("font_color",colours().dim)
	var buttons := HBoxContainer.new();buttons.add_theme_constant_override("separation",10);lines.add_child(buttons)
	var yes := styled_button(tr("Restart now"),func(): RendererChoice.restart(get_tree()),buttons);yes.name="RestartNow";yes.set_meta("option","restart_now")
	var later := styled_button(tr("Later"),close_restart,buttons);later.name="RestartLater";later.set_meta("option","restart_later")
	for node in [yes,later]: node.alignment=HORIZONTAL_ALIGNMENT_CENTER
	if is_instance_valid(scroll): scroll.get_parent().focus_behavior_recursive=Control.FOCUS_BEHAVIOR_DISABLED
	yes.grab_focus.call_deferred()

func close_restart() -> void:
	if not is_instance_valid(restart_box): return
	remove_child(restart_box);restart_box.queue_free();restart_box=null
	if is_instance_valid(scroll): scroll.get_parent().focus_behavior_recursive=Control.FOCUS_BEHAVIOR_INHERITED
	focus_key="renderer";restore_focus()

func graphics_grid() -> GridContainer:
	var grid := GridContainer.new();grid.columns=2 if size.x>=700 else 1
	grid.add_theme_constant_override("h_separation",10);grid.add_theme_constant_override("v_separation",8);column.add_child(grid)
	grid.resized.connect(func(): grid.columns=2 if size.x>=700 else 1)
	return grid

func graphics_options(keys: Array) -> void:
	var enhanced := modern()
	var grid := graphics_grid()
	var lighting := {
		"volumetric":[tr("Volumetric light"),tr("Light and shadow in the surrounding water.")],
		"detail":[tr("Surface shading detail"),tr("Fine shading and contact shadows on hulls and structures.")],
		"calibrated_materials":[tr("Calibrated materials"),tr("Brighter paint and metallic hulls that catch more light, with screen-space reflections on Vulkan. Off: the original dark paint.")]
	}
	for key in keys:
		if key=="headlight_mode":
			var mode := Headlights.read(load_config())
			var lamps := chooser(tr("Headlights"),Headlights.names(),mode if enhanced else -1,key,func(next):
				var config := load_config();Headlights.write(config,next)
				DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir());config.save(settings_path)
				changed.emit("graphics","headlight_mode");rebuild(true),grid,tr("Classic"))
			lamps.disabled=not enhanced
			lamps.tooltip_text=tr("Off: no headlight glow or beams. Light only: lit lenses and surface illumination. Light + beams: adds visible light in the water. Classic: the original textured beams and colours.")
			continue
		var option: Array=OceanOptions.visuals().get(key,lighting.get(key,[]))
		var needs_forward: bool=key in ["volumetric","detail"] and not forward_plus()
		var node: Button
		if needs_forward:node=row(option[0],tr("Needs Vulkan"),key,func():pass,grid)
		else:node=toggle(option[0],"graphics",key,OceanOptions.default_on(key),tr("Blue") if key=="blue_headlights" else tr("On"),tr("White") if key=="blue_headlights" else tr("Off"),grid)
		node.tooltip_text=option[1];node.disabled=not enhanced or needs_forward
		if not enhanced and not needs_forward:
			node.get_node("Value").text=tr("Classic") if key=="blue_headlights" else tr("Off")
			node.accessibility_name=tr("%s: unavailable in Classic lighting")%option[0]
		elif key=="blue_headlights" and not Headlights.casts_light(Headlights.read(load_config())):
			node.disabled=true
			if Headlights.read(load_config())==Headlights.Mode.CLASSIC:node.get_node("Value").text=tr("Original")
			node.tooltip_text=tr("Choose Light only or Light + beams to change the colour. Classic keeps the original beam colours.")

func change_language(code: String) -> void:
	if not is_inside_tree():return
	put("interface","language",code,false)
	refresh_language.call_deferred()

func refresh_language() -> void:
	# The title's host may already have scheduled a scene reload. Only the
	# surviving in-game panel needs to rebuild its frame here.
	if not is_inside_tree() or is_queued_for_deletion():return
	fonts.clear();build_chrome();rebuild()

func display_page() -> void:
	var codes := EngineLanguage.codes()
	var chosen: String=str(load_config().get_value("interface","language",EngineLanguage.AUTO))
	var game_language: String=host.content_language.call() if can("content_language") else ""
	var automatic := EngineLanguage.resolve(EngineLanguage.AUTO,game_language)
	var names: Array=[tr("Auto · %s")%EngineLanguage.native_name(automatic)]+codes.map(func(code): return EngineLanguage.native_name(code))
	chooser(tr("Language"),names,codes.find(chosen)+1,"language",func(next):
		# The native popup must finish dispatching its selection before a
		# language change replaces its controls or reloads the title scene.
		change_language.call_deferred(EngineLanguage.AUTO if next==0 else codes[next-1]))
	note(tr("Menus and messages the engine adds. Auto matches the imported game's language."))
	group(tr("Window"))
	if not OS.has_feature("mobile") or OS.has_feature("web"):
		var full := Display.fullscreen()
		row(tr("Fullscreen"),tr("On") if full else tr("Off"),"fullscreen",func():
			if can("fullscreen"): host.fullscreen.call()
			else: Display.set_fullscreen(not full,settings_path)
			# The window reports its new mode a frame later.
			await get_tree().process_frame
			focus_key="fullscreen";rebuild())
		if not OS.has_feature("web"): note(tr("%s toggles fullscreen.")%OS.get_keycode_string(keycode("fullscreen")))
	if Display.orientation_setting_available():
		chooser(tr("Screen orientation"),Display.orientation_names(),index("view","orientation",0,2),"orientation",func(next): put("view","orientation",next))
		note(tr("Auto rotates with the device."))
	var ratio: String=Display.valid(str(load_config().get_value("view","aspect_ratio","auto")))
	var ratios: Array=Display.names()
	chooser(tr("Aspect ratio"),ratios.map(func(item): return tr("Auto") if item=="auto" else str(item)),maxi(0,ratios.find(ratio)),"aspect",func(next): put("view","aspect_ratio",ratios[next]))
	var scales: Array=Display.UI_SCALES
	var sized := chooser(tr("Interface size"),Display.ui_scale_names(),scales.find(Display.ui_scale(load_config())),"ui_scale",func(next): put("view","ui_scale",scales[next]))
	sized.tooltip_text=tr("The size of menus, text and controls. The picture keeps filling the screen.")
	var quality := Quality.read(load_config())
	var screen: int=DisplayServer.screen_get_size(get_window().current_screen).y
	var heights: Array=Quality.heights_for(maxi(screen,get_window().size.y))
	if not quality.height in heights: heights.append(quality.height)
	var shown := chooser(tr("Resolution"),heights.map(func(height): return Quality.height_name(height)),heights.find(quality.height),"resolution",func(next): put("view","resolution_height",heights[next]))
	shown.tooltip_text=tr("The resolution the game is drawn at. The interface stays at the screen's own resolution.")
	var timing := graphics_grid()
	var limits: Array=Display.FPS_LIMITS
	var limit := chooser(tr("Frame rate limit"),Display.fps_limit_names(),limits.find(Display.fps_limit(load_config())),"fps_limit",func(next): put("view","fps_limit",limits[next]),timing)
	limit.tooltip_text=tr("The most frames drawn per second. Unlimited with VSync off is the unlocked frame rate.")
	if Display.desktop():
		toggle(tr("VSync"),"view","vsync",true,tr("On"),tr("Off"),timing).tooltip_text=tr("Waits for the display's refresh: no tearing, at most the display's frame rate. Off unlocks the frame rate.")
	toggle(tr("Show FPS"),"view","show_fps",false,tr("On"),tr("Off"),timing).tooltip_text=tr("Frames per second at the top of the screen. With frame generation, the frames displayed and, beside them, the frames drawn.")
	toggle(tr("Frame timings"),"view","frame_timings",false,tr("On"),tr("Off"),timing).tooltip_text=tr("How many milliseconds the game's systems, its scripts and the renderer take each frame on this device, in the top left corner.")
	group(tr("Performance"))
	performance_options()
	group(tr("Interface"))
	toggle(tr("Retro HUD"),"interface","retro_hud",true)
	note(tr("Adds the original game's gauges to the HUD: the cargo hold along the top, and the shield and hull bars with the auto fire, autopilot and hull lamps along the bottom."))

func controls_page() -> void:
	sub_row(tr("Steering"),"steering")
	sub_row(tr("Gamepad"),"gamepad")
	sub_row(tr("Touch controls"),"touch")
	sub_row(tr("Key bindings"),"bindings")
	sub_row(tr("Control reference"),"reference")
	toggle(tr("Original weapon controls"),"input","original_weapons",false)
	note(tr("On: one fire control for the selected weapon bank, as in the original. Tab, or the switch button on a touchscreen, changes bank, and auto fire works the guns only while they are selected. Off: auto fire always works the guns. Auto fire never fires the harpoon."))

func steering_page() -> void:
	chooser(tr("Helm response"),[tr("Direct"),tr("Smooth")],1 if flag("input","smooth_steering",false) else 0,"smooth_steering",func(next): put("input","smooth_steering",next==1))
	note(tr("Smooth: eased turns, mouse limited by the ship's steering rate. Direct: instant, as in the original."))
	chooser(tr("Left/right keys and stick"),strafe_names(),index("input","strafe",0,2),"strafe",func(next): put("input","strafe",next))
	slider(tr("Mouse sensitivity"),"keys","mouse_sensitivity",0.8,0.2,2.0,0.1)
	toggle(tr("Invert vertical mouse and touch"),"keys","invert_mouse",false)
	toggle(tr("Mouse wheel throttle"),"input","mouse_wheel_throttle",false)
	toggle(tr("Manual roll"),"input","manual_roll",false)
	note(tr("Roll left and right with Z and X, or a stick given the Roll role in Gamepad. The submarine then stays at the angle you leave it instead of levelling itself."))
	group(tr("Tilt steering"))
	var tilt := flag("input","motion",false)
	var tilt_row := row(tr("Steer by tilting"),tr("On") if tilt else tr("Off"),"motion",func():
		put("input","motion",not tilt,false)
		# A browser grants the sensor only inside the press that asked for it.
		if not tilt and can("motion_enable"): host.motion_enable.call()
		rebuild())
	if OS.has_feature("web") and not can("motion_enable") and not tilt:
		tilt_row.disabled=true;tilt_row.tooltip_text=tr("Turn on during gameplay; the browser asks for sensor access then.")
	note(tr("Needs a motion sensor."))
	if tilt:
		slider(tr("Tilt sensitivity"),"input","motion_sensitivity",0.5,0.0,1.0,0.05)
		toggle(tr("Invert tilt pitch"),"input","motion_invert",false)
		if can("calibrate"):
			row(tr("Calibrate tilt"),"","motion_centre",func(): host.calibrate.call())

func gamepad_page() -> void:
	note(tr("Gamepad connected.") if not Input.get_connected_joypads().is_empty() else tr("No gamepad connected."))
	var layout: int=Pad.read_layout(load_config())
	chooser(tr("Button layout"),Pad.layout_names(),layout,"pad_layout",func(next):
		# A new layout brings its own sticks; they can be reassigned below.
		var defaults: Array=Pad.CLASSIC_ROLES if next==Pad.Layout.CLASSIC else Pad.DEFAULT_ROLES
		for axis in 4: put("input",Pad.AXIS_KEYS[axis],defaults[axis],false)
		put("input","pad_layout",next))
	for line in pad_reference(layout):note(line)
	toggle(tr("Invert gamepad pitch"),"input","invert_gamepad",false)
	var vibration := flag("input","vibration",true)
	row(text(10,tr("Vibration")),text(14,tr("On")) if vibration else text(15,tr("Off")),"vibration",func():
		put("input","vibration",not vibration,false)
		if not vibration and can("buzz"): host.buzz.call()
		rebuild())
	slider(tr("Gamepad deadzone"),"input","deadzone",.18,.05,.45,.01)
	note(tr("Raise if the ship drifts with the sticks at rest."))
	group(tr("Sticks"))
	var roles: Array=Pad.read_roles(load_config())
	for axis in 4:
		var key: String=Pad.AXIS_KEYS[axis]
		chooser(Pad.axis_names()[axis],Pad.role_names(),roles[axis],key,func(next): put("input",key,next))
	note(tr("Turn or strafe follows Steering › Left/right keys and stick. Throttle steps the speed as D-pad up and down do. Camera swings the view round the ship."))
	note(tr("Hold D-pad left to turn the camera with the right stick; tap it to change the camera."))
	var reset := row(tr("Reset sticks"),"","pad_reset",func():
		var config := load_config()
		for axis in 4: config.set_value("input",Pad.AXIS_KEYS[axis],Pad.DEFAULT_ROLES[axis])
		DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir());config.save(settings_path)
		changed.emit("input","pad_left_x");rebuild(true))
	reset.disabled=roles==Pad.DEFAULT_ROLES

func touch_page() -> void:
	chooser(tr("Touch controls"),touch_mode_names(),index("input","touch",0,2),"touch_mode",func(next): put("input","touch",next))
	var active: bool=can("touch_active") and host.touch_active.call()
	var placement := row(tr("Adjust control placement"),"","touch_layout",func():
		if can("layout_editor"): host.layout_editor.call())
	placement.disabled=not (can("layout_editor") and active)
	placement.tooltip_text=tr("Move and resize the on-screen controls.") if not placement.disabled else (tr("Turn touch controls on first.") if can("layout_editor") else tr("Available during gameplay."))
	toggle(tr("Throttle"),"input","touch_throttle_slider",false,tr("Separate slider"),tr("Arc round fire button")).tooltip_text=tr("A separate upright slider above the fire button, apart from it, instead of the arc round its edge.")
	toggle(tr("Mirror fire control"),"input","touch_mirror_fire",false).tooltip_text=tr("Put the throttle on the right of the fire button, for a button placed on the left.")
	toggle(tr("Touch look area"),"input","touch_drag_anywhere",false,tr("Whole screen"),tr("Outside analog area"))
	toggle(tr("Steering stick"),"input","touch_fixed_stick",false,tr("Fixed in place"),tr("Moves to thumb"))
	toggle(tr("Invert vertical steering"),"keys","invert_mouse",false)
	slider(tr("Touch look sensitivity"),"input","touch_look",0.7,0.2,2.0,0.1)
	note(tr("Outside analog area: the left stick steers, dragging elsewhere turns the camera. Whole screen: dragging anywhere steers."))

func action_name(action: String) -> String:
	return {"autopilot":tr("Autopilot (tap / hold)"),"time":tr("Time acceleration"),"throttle_up":tr("Throttle up"),"throttle_down":tr("Stop") if flag("input","mouse_wheel_throttle",false) else tr("Throttle down"),"auto_fire":tr("Auto fire"),"up":tr("Pitch up"),"down":tr("Pitch down"),"left":tr("Left"),"right":tr("Right"),
		"fire":tr("Fire"),"camera":tr("Camera"),"boost":tr("Boost"),"harpoon":tr("Harpoon"),"bank":tr("Switch weapons"),"dock":tr("Dock"),"map":tr("Map"),"lights":tr("Lights"),"roll_left":tr("Roll left"),"roll_right":tr("Roll right"),"free_look":tr("Look around (hold)"),"save":tr("Save game"),"fullscreen":tr("Fullscreen"),
		"menu_up":tr("Menu up"),"menu_down":tr("Menu down"),"menu_left":tr("Menu left"),"menu_right":tr("Menu right")}.get(action,action.capitalize())

func bindings_page() -> void:
	if binding!="": note(tr("Press a key for %s. Esc cancels.")%action_name(binding)).add_theme_color_override("font_color",colours().value)
	elif not binding_notice.is_empty(): note(binding_notice).add_theme_color_override("font_color",colours().bad)
	else: note(tr("Select an action, then press its new key. Esc cancels."))
	var grid := GridContainer.new();grid.columns=2 if size.x>=700 else 1;grid.add_theme_constant_override("h_separation",10);grid.add_theme_constant_override("v_separation",8);column.add_child(grid)
	# Travel first: tap-or-hold autopilot is the binding players look for.
	var order: Array=["autopilot","time"]
	for action in DEFAULT_KEYS:
		if action not in order: order.append(action)
	for action in order:
		var waiting: bool=binding==action
		row(action_name(action),"…" if waiting else OS.get_keycode_string(keycode(action)),"key_"+action,func():
			binding=action;binding_notice="";focus_key="key_"+action;rebuild(),grid)
	group(tr("Menu navigation"))
	note(tr("Moves between buttons in menus, alongside the arrow keys. These may be the same keys as steering."))
	var menu_grid := GridContainer.new();menu_grid.columns=grid.columns;menu_grid.add_theme_constant_override("h_separation",10);menu_grid.add_theme_constant_override("v_separation",8);column.add_child(menu_grid)
	for action in MENU_KEYS:
		var waiting: bool=binding==action
		row(action_name(action),"…" if waiting else OS.get_keycode_string(keycode(action)),"key_"+action,func():
			binding=action;binding_notice="";focus_key="key_"+action;rebuild(),menu_grid)

func pad_reference(layout: int) -> Array:
	"""The gamepad's controls in a layout, for the reference and Gamepad pages."""
	if layout==Pad.Layout.CLASSIC:return [tr("Gamepad: right stick turns · left stick strafes or turns (sticks can be reassigned in Gamepad) · D-pad up/down throttle · A selected weapon · RT guns / LT hook · L3 boost"),
		tr("X bank · Y dock · LB route · RB time · View map · D-pad left camera, hold to look with the right stick · D-pad right lights · Start/B menu")]
	return [tr("Gamepad: right stick aims · left stick up/down throttle, left/right strafe · RT guns · LT hook · RB selected weapon · LB or L3 boost"),
		tr("A dock · X route · Y camera · View map · D-pad up/down time speed · D-pad left switch weapon · D-pad right lights · hold the right stick in to look around · Start/B menu")]
func reference_page() -> void:
	for line in [tr("Mouse turns · Left-click guns · Right-click harpoon · W throttle up · S stop") if flag("input","mouse_wheel_throttle",false) else tr("Mouse turns · Left-click guns · Right-click harpoon · W/S throttle"),
		tr("Mouse pitch and yaw allow full loops; your camera follows the submarine’s orientation."),
		]+pad_reference(Pad.read_layout(load_config())):
		plain(line,16,column).add_theme_color_override("font_color",colours().text)

func gameplay_page() -> void:
	group(tr("Navigation"))
	chooser(tr("Objective travel"),[tr("Prefer S.T.R.E.A.M."),tr("Open water")],index("gameplay","objective_travel",0,1),"objective_travel",func(next):put("gameplay","objective_travel",next))
	note(tr("Prefer S.T.R.E.A.M. via intermediate stations, or travel through the open ocean."))
	toggle(tr("Ship collisions"),"gameplay","ship_collisions",true)
	note(tr("Turn away on contact with vessels, as in the original. Station walls remain solid."))
	toggle(tr("Boost field of view"),"view","boost_fov",true)
	toggle(tr("Gameplay tips & control hints"),"interface","hints",true)
	note(tr("Loading tips, M.A.I. guidance and the control reminder."))
	group(tr("On-screen messages"))
	toggle(tr("Messages at sea"),"interface","flight_messages",true)
	note(tr("Autopilot, time speed, camera and arrival messages. Warnings still show."))
	toggle(tr("Dock and gate prompts"),"interface","dock_prompts",true)
	toggle(tr("Autopilot status line"),"interface","autopilot_status",false)
	toggle(tr("Friendly contact labels"),"interface","friend_labels",true)
	group(tr("Interface"))
	chooser(tr("Fishing feedback"),[tr("Fishing line"),tr("Timer on fish"),tr("Both"),tr("None")],index("interface","fishing_feedback",FishingFeedback.BOTH,FishingFeedback.NONE),"fishing_feedback",func(next):put("interface","fishing_feedback",next))
	note(tr("Animated line at the bottom, remaining struggle count beside the fish, or both."))
	var markers: int=(2 if flag("graphics","depth_limits_always",false) else 1) if flag("graphics","depth_limits",true) else 0
	chooser(tr("Depth limit markers"),[tr("Off"),tr("Near limits"),tr("Always")],markers,"depth_limits",func(next):
		put("graphics","depth_limits_always",next==2,false);put("graphics","depth_limits",next>0))
	note(tr("Shows the ship's depth limits as it nears them, or all the time."))
	toggle(tr("Mission waypoint at screen edge"),"interface","waypoint_edge",true)
	note(tr("Points the way to the mission waypoint when it is off screen. The original game showed this only with a radar."))
	group(tr("Damage feedback"))
	toggle(tr("Red flash on damage"),"interface","hit_flash",true)
	toggle(tr("Screen shake on damage"),"interface","hit_shake",true)
	toggle(tr("Red pulse at low hull"),"interface","low_hull_pulse",true)
	toggle(tr("Hull percentage on hull damage"),"interface","hull_readout",true)
	if DiscordPresence.supported():
		group("Discord")
		toggle(tr("Discord activity"),"discord","enabled",true)
		note(tr("Shows your activity and ship in the Discord desktop app."))
	group(tr("World"))
	var spacing := Spacing.new();spacing.read_config(load_config())
	var controls := WorldSettings.new();controls.configure(spacing);column.add_child(controls)
	for label in controls.find_children("*","Label",true,false): label.add_theme_color_override("font_color",colours().dim)
	var current := note("")
	var describe := func():
		current.text=host.world_note.call() if can("world_note") else tr("Applies on next departure.")
	describe.call()
	controls.changed.connect(func():
		var config := load_config();spacing.write_config(config)
		DirAccess.make_dir_recursive_absolute(settings_path.get_base_dir());config.save(settings_path)
		changed.emit("world","spacing");describe.call())
	var split := flag("world","split_gates",true)
	var words: PackedStringArray=WorldSettings.gate_text(split).split(" · ",true,1)
	row(words[0],words[1],"split_gates",func(): put("world","split_gates",not split))
	note(tr("Applies from the next area."))
