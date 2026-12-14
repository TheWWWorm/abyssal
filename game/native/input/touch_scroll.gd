extends Node
## Drag anywhere inside a list to scroll it, not only on the narrow scroll bar.
## Rows are buttons, and a button consumes the touch before the ScrollContainer
## can start its own drag, so the gesture is tracked here instead. Once the
## finger has clearly travelled the press is cancelled, which keeps a scroll
## from activating whichever row it started on.
##
## The host may name the list (scroll); otherwise, and for any other list
## on screen, the list under the finger is the one it drags. The title's
## settings and help pages have no host to name theirs.
##
## Rich text that scrolls itself, such as the reference's article, is dragged
## the same way; while a finger is on it its text selection is set aside, so
## a drag does not select, and a mouse brings selection back.
##
## The same holds for any drag on any page, list or not: a finger that lands
## on a button and travels is dragging the screen, not pressing the button.
## A touch-emulated button press is held until it is known to be a tap.
const THRESHOLD := 10.0
const STOP_SPEED := 12.0
const FRICTION := 1800.0

var scroll: ScrollContainer
## The list or rich text the current finger, or the coasting after it, moves.
var target: Control
## Rich text whose selection a finger set aside, restored by a mouse.
var unselectable: Array[RichTextLabel] = []
var gesture_control: Control
var finger := -1
var travelled := 0.0
var scrolling := false
var last := Vector2.ZERO
var velocity := 0.0
## The emulated pointer's current press, and whether it has become a drag.
var pointer_down := false
var pointer_from := Vector2.ZERO
var pointer_dragged := false
var pointer_guarded := false
var pointer_lists: Array[ScrollContainer] = []
var pointer_button: BaseButton
var held_pointer: InputEventMouseButton
var replaying_pointer := false

static func shown(list) -> bool:
	# Pages rebuild their lists; a freed one is simply gone.
	return is_instance_valid(list) and (list is ScrollContainer or list is RichTextLabel) and list.is_visible_in_tree()
static func scrolls(control: Control) -> bool:
	"""Whether a list or rich text has more than one screen to scroll."""
	if control is ScrollContainer and control.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED:return false
	if control is RichTextLabel and not control.scroll_active:return false
	if not (control is ScrollContainer or control is RichTextLabel):return false
	var bar: VScrollBar=control.get_v_scroll_bar()
	return bar.max_value>bar.page
static func move(control: Control, by: float) -> float:
	"""Scrolls a list or rich text by a finger's travel and returns the part
	of it the list could not take, at its top or bottom."""
	var bar: VScrollBar=control.get_v_scroll_bar()
	var before: float=bar.value
	if control is ScrollContainer:control.scroll_vertical-=int(round(by))
	elif control is RichTextLabel:bar.value-=by
	return 0.0 if absf(by)<1.0 else by-(before-bar.value)
static func outer(control: Control) -> Control:
	"""The next list out from <control> that can scroll, if any."""
	var parent := control.get_parent() as Control
	while parent!=null:
		if scrolls(parent):return parent
		parent=parent.get_parent() as Control
	return null
func drag(by: float) -> void:
	"""A list inside a scrolling page, such as a shop's stock beside its
	detail, hands the rest of a drag to the page once it reaches its end, so
	rows below the screen's edge come into view from the list itself."""
	var list: Control=target
	while list!=null and absf(by)>=1.0:
		by=move(list,by)
		list=outer(list)
func usable() -> bool:
	return shown(target)
func release() -> void:
	finger=-1;scrolling=false;velocity=0.0;target=null
func gesture_at(point: Vector2) -> bool:
	# Controls with their own gestures, such as the atlas, keep their input.
	return gesture_control!=null and is_instance_valid(gesture_control) and gesture_control.is_visible_in_tree() and gesture_control.get_global_rect().has_point(point)
func list_at(point: Vector2) -> Control:
	"""The innermost list under the finger that can scroll vertically.
	The named page is only a fallback; it may contain its own stock lists."""
	if gesture_at(point):return null
	var hit := control_at(get_tree().root,point)
	while hit!=null:
		if scrolls(hit) and hit.get_global_rect().has_point(point):return hit
		hit=hit.get_parent() as Control
	if shown(scroll) and scroll.get_global_rect().has_point(point):
		var bar: VScrollBar=scroll.get_v_scroll_bar()
		if bar.max_value>bar.page:return scroll
	return null
func _process(delta: float) -> void:
	if not usable() or finger>=0:return
	if absf(velocity)<STOP_SPEED:velocity=0.0;return
	drag(velocity*delta)
	velocity=move_toward(velocity,0.0,FRICTION*delta)
func _input(event: InputEvent) -> void:
	if guard_pointer(event):get_viewport().set_input_as_handled();return
	# Pointer focus must not pull a partially visible row into view before
	# the finger can drag it. Keyboard and gamepad navigation follow it again.
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		for list in pointer_lists:
			if is_instance_valid(list):list.follow_focus=true
		pointer_lists.clear()
	elif (event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed):
		pointer_lists=pointer_lists.filter(func(list):return is_instance_valid(list))
		var parent: Control=list_at(event.position)
		# A finger scrolls rich text rather than selecting it; a mouse
		# selects again.
		if event is InputEventScreenTouch and parent is RichTextLabel and parent.selection_enabled:
			parent.selection_enabled=false;unselectable.append(parent)
		elif event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION:
			for label in unselectable:
				if is_instance_valid(label):label.selection_enabled=true
			unselectable.clear()
		while parent!=null:
			if parent is ScrollContainer and parent.follow_focus:
				parent.follow_focus=false;pointer_lists.append(parent)
			parent=parent.get_parent() as Control
	if event is InputEventScreenTouch:
		if event.pressed:
			if finger<0:
				var list := list_at(event.position)
				if list!=null:
					target=list;finger=event.index;last=event.position;travelled=0.0;scrolling=false;velocity=0.0
				elif event.index==0:
					velocity=0.0
		elif event.index==finger:
			finger=-1
			if scrolling:get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index==finger:
		if not usable():
			release();return
		var step: Vector2=event.position-last
		last=event.position
		travelled+=absf(step.y)
		if travelled>THRESHOLD:scrolling=true;pointer_dragged=pointer_down
		if scrolling:
			drag(step.y)
			velocity=step.y*60.0
			get_viewport().set_input_as_handled()
	elif scrolling and event is InputEventMouseButton and not event.pressed:
		# guard_pointer has already taken the emulated release off the row.
		scrolling=false
func guard_pointer(event: InputEvent) -> bool:
	# A touch-origin mouse press over a button belongs to this layer until it
	# proves to be a tap. Suppress both halves of a drag, so Godot never owns
	# a button press that would have to be cancelled by mutating its release.
	if replaying_pointer or not event is InputEventMouse or event.device!=InputEvent.DEVICE_ID_EMULATION:return false
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			pointer_down=true;pointer_dragged=false;pointer_from=event.position
			pointer_button=button_at(event.position)
			pointer_guarded=pointer_button!=null
			if pointer_guarded:held_pointer=event.duplicate()
			return pointer_guarded
		var guarded:=pointer_down and pointer_guarded
		var drag_detected: bool = pointer_dragged or event.position.distance_to(pointer_from)>THRESHOLD
		var target_button:=pointer_button
		var press:=held_pointer
		pointer_down=false;pointer_dragged=false;pointer_guarded=false
		pointer_button=null;held_pointer=null
		if not guarded:return false
		if not drag_detected and is_instance_valid(target_button) and target_button==button_at(event.position):
			_replay_tap.call_deferred(target_button,press,event.duplicate())
		return true
	elif event is InputEventMouseMotion and pointer_down and pointer_guarded:
		if event.position.distance_to(pointer_from)>THRESHOLD:pointer_dragged=true
		return true
	return false
func _replay_tap(target: BaseButton, press: InputEventMouseButton, lift: InputEventMouseButton) -> void:
	if not is_instance_valid(target) or target!=button_at(lift.position):return
	if target is Button and not target.toggle_mode and (list_at(press.position)==null or target.get_node_or_null('List') is OptionButton):
		if not target.disabled:
			if target.focus_mode!=Control.FOCUS_NONE:target.grab_focus()
			target.pressed.emit()
		return
	replaying_pointer=true
	get_viewport().push_input(press,true)
	get_viewport().push_input(lift,true)
	replaying_pointer=false
func button_at(point: Vector2) -> BaseButton:
	# Sliders, fields and chart gestures should keep following a finger.
	var hit := control_at(get_tree().root,point)
	while hit!=null:
		if hit is BaseButton:return hit if hit.focus_mode!=Control.FOCUS_NONE or list_at(point)!=null else null
		hit=hit.get_parent() as Control
	return null
static func control_at(node: Node, point: Vector2) -> Control:
	"""The topmost visible control under a point that takes the pointer."""
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node is Control and node.clip_contents and not node.get_global_rect().has_point(point):return null
	for index in range(node.get_child_count()-1,-1,-1):
		var found := control_at(node.get_child(index),point)
		if found!=null:return found
	if node is Control and node.mouse_filter!=Control.MOUSE_FILTER_IGNORE and node.get_global_rect().has_point(point):return node
	return null

static func drag_popup(popup: PopupMenu) -> void:
	"""Lets a finger scroll a dropdown's list. The stock list scrolls only by
	its narrow bar or a wheel, and picks the row a drag ends on."""
	if popup.has_meta("finger_drag"):return
	popup.set_meta("finger_drag",true)
	var drag := PopupDrag.new();drag.popup=popup;popup.add_child(drag,false,Node.INTERNAL_MODE_BACK)

class PopupDrag extends Node:
	## The list handles a release before any node inside it sees one, so its
	## rows are disabled for the length of a drag instead: a release on a
	## disabled row picks nothing and leaves the list open. They keep their
	## colour meanwhile.
	var popup: PopupMenu
	var down := false
	var dragging := false
	var from := Vector2.ZERO
	func list() -> ScrollContainer:
		var pending: Array=popup.get_children(true)
		while not pending.is_empty():
			var node: Node=pending.pop_front()
			if node is ScrollContainer:return node
			pending.append_array(node.get_children(true))
		return null
	func hold(held: bool) -> void:
		dragging=held
		for i in popup.item_count:popup.set_item_disabled(i,held)
		if held:popup.add_theme_color_override("font_disabled_color",popup.get_theme_color("font_color"))
		else:popup.remove_theme_color_override("font_disabled_color")
	func _input(event: InputEvent) -> void:
		if not event is InputEventMouse or event.device!=InputEvent.DEVICE_ID_EMULATION:return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:down=true;from=event.position
			else:
				down=false
				if dragging:hold(false)
		elif event is InputEventMouseMotion and down:
			var scroll := list()
			if scroll==null:return
			if not dragging and event.position.distance_to(from)>THRESHOLD:hold(true)
			if dragging:scroll.scroll_vertical-=int(round(event.relative.y))
