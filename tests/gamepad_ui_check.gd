extends SceneTree
## Exercise GUI event routing with real joypad events, including nonzero device IDs.
var failures := 0
var checks := 0
func expect(ok: bool, message: String) -> void:
 checks+=1
 if not ok:failures+=1;push_error(message)
func _initialize() -> void:call_deferred("run")
func settle() -> void:
 for i in 8:await process_frame
func tap(button: int, device: int=3) -> void:
 for down in [true,false]:
  var event:=InputEventJoypadButton.new();event.device=device;event.button_index=button;event.pressed=down
  Input.parse_input_event(event)
  await process_frame
func tilt(axis: int, value: float, device: int=3) -> void:
 var event:=InputEventJoypadMotion.new();event.device=device;event.axis=axis;event.axis_value=value
 Input.parse_input_event(event)
 await process_frame
func screen_touch(down: bool, point: Vector2) -> void:
 var event:=InputEventScreenTouch.new();event.index=0;event.position=point;event.pressed=down
 Input.parse_input_event(event)
 await process_frame
func screen_drag(point: Vector2, relative: Vector2) -> void:
 var event:=InputEventScreenDrag.new();event.index=0;event.position=point;event.relative=relative
 Input.parse_input_event(event)
 await process_frame
func mouse_motion(relative: Vector2, device: int=0) -> void:
 var event:=InputEventMouseMotion.new();event.relative=relative;event.device=device
 Input.parse_input_event(event)
 await process_frame
func mouse_click(down: bool, device: int=0) -> void:
 var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.device=device
 Input.parse_input_event(event)
 await process_frame
func keyboard(down: bool) -> void:
 var event:=InputEventKey.new();event.keycode=KEY_W;event.physical_keycode=KEY_W;event.pressed=down
 Input.parse_input_event(event)
 await process_frame
func focused_text() -> String:
 var control:=root.gui_get_focus_owner()
 return control.text if control is Button else ""
func run() -> void:
 preload("decline_reconstruction.gd").attach(self)
 root.size=Vector2i(1280,720)
 var app=load("res://scenes/native_main.tscn").instantiate()
 app.settings_path="user://gamepad-ui-check.cfg";app.save_path="user://gamepad-ui-check.json"
 for path in [app.settings_path,app.save_path,app.save_path+".bak"]:DirAccess.remove_absolute(path)
 root.add_child(app);await settle()
 expect(root.gui_get_focus_owner()==app.title_menu.footer,"Empty title focuses the content chooser")
 await tap(JOY_BUTTON_DPAD_UP)
 expect(focused_text()=="Exit","D-pad navigates the title on a nonzero controller")
 await tap(JOY_BUTTON_DPAD_UP)
 expect(focused_text()=="About","D-pad moves to About")
 await tap(JOY_BUTTON_A);await settle()
 expect(app.modal.visible and root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="RemakeTab","Without a game, About opens on the remake's tab")
 app.close_modal();await settle()
 expect(focused_text()=="About","Closing About returns to its entry")
 await tap(JOY_BUTTON_DPAD_UP)
 expect(focused_text()=="Help","D-pad moves to Help")
 await tap(JOY_BUTTON_A);await settle()
 expect(app.modal.visible and root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().text=="Back","A opens Help with its Back button focused")
 await tap(JOY_BUTTON_A);await settle()
 expect(not app.modal.visible and focused_text()=="Help","Back closes Help and returns to the entry that opened it")
 await tilt(JOY_AXIS_LEFT_Y,-1);await tilt(JOY_AXIS_LEFT_Y,0)
 expect(focused_text()=="Mods","Left stick navigates the title to Mods")
 await tap(JOY_BUTTON_A);await settle()
 expect(app.modal.visible and root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().text=="Textures","A opens Mods on its Textures section")
 await tap(JOY_BUTTON_B);await settle()
 expect(not app.modal.visible and focused_text()=="Mods","B closes Mods and returns to its entry")
 await tilt(JOY_AXIS_LEFT_Y,-1);await tilt(JOY_AXIS_LEFT_Y,0)
 expect(focused_text()=="Options","Left stick navigates the title")
 await tap(JOY_BUTTON_A);await settle()
 expect(is_instance_valid(app.settings_panel) and app.settings_panel.visible and app.settings_panel.is_ancestor_of(root.gui_get_focus_owner()),"A opens title Options with focus inside it")
 await tap(JOY_BUTTON_B);await settle()
 expect(not app.settings_panel.visible and focused_text()=="Options","B closes Options and returns to its entry")
 await app.open_cache(OS.get_cmdline_user_args()[0]);await settle()
 expect(root.gui_get_focus_owner()==app.title_menu.new_button,"Imported content focuses Start")
 await tap(JOY_BUTTON_A);await settle()
 expect(app.modal.visible and root.gui_get_focus_owner() is LineEdit,"A opens diver creation")
 await tap(JOY_BUTTON_DPAD_DOWN)
 var sex:=root.gui_get_focus_owner() as Button
 expect(sex!=null and sex.toggle_mode,"D-pad leaves the name field for the Male/Female choice")
 await tap(JOY_BUTTON_DPAD_DOWN)
 var arrow:=root.gui_get_focus_owner() as Button
 expect(arrow!=null and arrow.text in ["‹","›"],"D-pad reaches the portrait's arrows")
 var face_before:Array=app.face_layers.duplicate()
 await tap(JOY_BUTTON_DPAD_RIGHT);await settle()
 expect(app.face_layers!=face_before and root.gui_get_focus_owner() is Button and root.gui_get_focus_owner().text=="›","D-pad right steps the focused portrait row")
 await tap(JOY_BUTTON_B);await settle()
 expect(not app.modal.visible,"B returns from diver creation")
 await tap(JOY_BUTTON_A);await settle()
 for i in 12:
  if focused_text()=="START GAME":break
  await tap(JOY_BUTTON_DPAD_DOWN)
  expect(app.modal.is_ancestor_of(root.gui_get_focus_owner()),"Character sheet navigation stays inside its dialog")
 expect(focused_text()=="START GAME","Controller reaches Start game")
 await tap(JOY_BUTTON_A);await settle()
 var game=current_scene
 expect(not game.touch.enabled(),"Title gamepad input survives the scene change")
 game.set_process(false);game.close_page()
 await tap(JOY_BUTTON_START);await settle()
 expect(game.page=="pause" and focused_text()=="Resume","Start opens the pause menu with usable focus")
 await tap(JOY_BUTTON_DPAD_DOWN)
 expect(focused_text()=="Overworld map","D-pad navigates pause options")
 await tap(JOY_BUTTON_A);await settle()
 expect(game.page=="map","A opens the world map")
 await tap(JOY_BUTTON_B);await settle()
 expect(game.page!="map","B leaves the world map")
 game.show_settings("steering");await settle()
 var navigated:=false
 for i in 40:
  await tap(JOY_BUTTON_DPAD_DOWN)
  var control:=root.gui_get_focus_owner()
  if control is HSlider:
   var before: float=control.value
   await tap(JOY_BUTTON_DPAD_RIGHT)
   expect(control.value>before,"D-pad adjusts a settings slider")
   expect(game.settings_panel.scroll.get_global_rect().intersects(control.get_global_rect()),"Focused settings stay on screen")
   navigated=true;break
 expect(navigated,"Controller navigation reaches the settings sliders")
 # Sections are short enough now that none of them scrolls on a normal window,
 # which is the point of them. Following focus down a page still has to work on
 # a window too short to hold one, so that is where it gets checked.
 root.size=Vector2i(1280,420);await settle()
 game.show_settings("bindings");await settle()
 var scrolled:=false
 for i in 40:
  await tap(JOY_BUTTON_DPAD_DOWN)
  var control:=root.gui_get_focus_owner()
  if control==null:continue
  expect(game.settings_panel.scroll.get_global_rect().intersects(control.get_global_rect()),"A focused binding stays on screen")
  if game.settings_panel.scroll.scroll_vertical>0:scrolled=true;break
 expect(scrolled,"A page longer than the window scrolls to the focused row")
 await tap(JOY_BUTTON_B);await settle()
 expect(game.page=="settings" and game.settings_panel.subpage.is_empty(),"B inside a section returns to the section list")
 await tap(JOY_BUTTON_B);await settle()
 expect(game.page=="pause","B at the top of settings returns to the pause menu")
 root.size=Vector2i(1280,720);await settle()
 game.show_dialogue([{"speaker":"Test","text":"Controller briefing"}],game.close_page);await settle()
 await tap(JOY_BUTTON_A);await settle()
 expect(game.page.is_empty(),"A advances dialogue and resumes gameplay")
 expect(not game.controller.snapshot().fire,"Selecting a menu does not leave the weapon firing")
 # A transmission longer than its box is read with the pad: the D-pad steps
 # and repeats, the right stick scrolls continuously, and A still continues.
 game.show_dialogue([{"speaker":"Test","text":"Long transmission. ".repeat(80)}],game.close_page);await settle()
 var transmission: VScrollBar=game.dialogue_body.get_v_scroll_bar()
 expect(transmission.max_value>transmission.page,"A long transmission overflows its box")
 var before_scroll: float=transmission.value
 await tap(JOY_BUTTON_DPAD_DOWN)
 expect(transmission.value>before_scroll,"The D-pad scrolls a long transmission")
 before_scroll=transmission.value
 await tilt(JOY_AXIS_RIGHT_Y,.9)
 for i in 4:game._process(.05)
 await tilt(JOY_AXIS_RIGHT_Y,0)
 expect(transmission.value>before_scroll,"The right stick scrolls a long transmission")
 await tap(JOY_BUTTON_A);await settle()
 expect(game.page.is_empty(),"A continues after the transmission was scrolled")
 await tap(JOY_BUTTON_START);await settle();await tap(JOY_BUTTON_A);await settle()
 expect(game.page.is_empty(),"A activates Resume")
 # The first pad and a hot-plugged replacement must both operate menus.
 await tap(JOY_BUTTON_START,0);await settle();await tap(JOY_BUTTON_A,0);await settle()
 expect(game.page.is_empty(),"Controller zero also activates Resume")
 game.touch.mode=0
 expect(not game.touch.enabled(),"Gamepad used in menus keeps Auto touch controls hidden")
 var point: Vector2=game.touch.stick_home
 await screen_touch(true,point)
 expect(game.touch.visible and game.touch.engaged,"Touch brings the flight pad back and uses the first finger")
 expect(not game.strafe_enabled(),"Auto steering switches back to touch turning")
 await mouse_motion(Vector2(8,3),InputEvent.DEVICE_ID_EMULATION)
 expect(game.touch.visible and game.touch.engaged,"Touch-generated mouse motion cannot hide or release the pad")
 # WebKit can report the same compatibility events as an ordinary mouse. The
 # stick must retain its finger and its drag must steer the hull, not the mouse.
 await mouse_motion(Vector2(80,40));await mouse_click(true);await mouse_click(false)
 await screen_drag(point+Vector2(56,-28),Vector2(56,-28))
 var touch_helm: Dictionary=game.flight_input()
 expect(game.touch.visible and game.touch.engaged and game.touch.fingers.get(0)=="steer","Safari-style mouse events preserve the held joystick")
 expect(touch_helm.yaw>0 and touch_helm.pitch>0 and touch_helm.mouse_x==0 and touch_helm.mouse_y==0,"A touch drag steers without tumbling the camera through mouse motion")
 await tilt(JOY_AXIS_LEFT_X,.12)
 expect(game.touch.visible,"Controller drift does not steal touch input")
 await tilt(JOY_AXIS_TRIGGER_LEFT,-1)
 expect(game.touch.visible,"A resting trigger does not steal touch input")
 await keyboard(false)
 expect(game.touch.visible,"A key release does not steal touch input")
 await tilt(JOY_AXIS_LEFT_X,.8)
 expect(not game.touch.visible and game.touch.fingers.is_empty() and game.touch.steer==Vector2.ZERO,"Intentional stick motion hides pads and clears held touch controls")
 expect(game.strafe_enabled(),"Auto steering restores gamepad strafe")
 await tilt(JOY_AXIS_LEFT_X,0);await screen_touch(false,point)
 expect(not game.touch.visible,"Lifting a previous touch does not restore the pad")
 await screen_touch(true,point);await screen_touch(false,point)
 expect(game.touch.visible,"The next screen touch restores the pad")
 await keyboard(true)
 expect(not game.touch.visible,"Keyboard input hides the touch pad")
 await keyboard(false);await screen_touch(true,point);await screen_touch(false,point)
 await mouse_motion(Vector2.ZERO)
 expect(game.touch.visible,"Stationary mouse events leave touch active")
 await mouse_motion(Vector2(6,2))
 expect(game.touch.visible,"Delayed compatibility motion after lift leaves touch active")
 var Touch=preload("res://native/input/touch_controls.gd")
 Touch.last_touch_ms=Time.get_ticks_msec()-Touch.TOUCH_MOUSE_GRACE_MS-1
 await mouse_motion(Vector2(6,2))
 expect(not game.touch.visible,"Physical mouse motion hides the touch pad")
 await screen_touch(true,point);await screen_touch(false,point)
 await tap(JOY_BUTTON_A)
 expect(not game.touch.visible,"Gamepad button input hides the touch pad")
 game.show_pause();await settle()
 await screen_touch(true,Vector2(1200,650));await screen_touch(false,Vector2(1200,650))
 expect(game.touch.enabled() and not game.touch.visible,"Touch in a menu selects touch mode without overlaying flight controls")
 await tap(JOY_BUTTON_START);await settle()
 expect(game.page.is_empty() and not game.touch.visible,"Resuming with a pad keeps touch controls hidden")
 # Standard layout: Y changes the camera; the right stick held in turns it.
 expect(game.controller.layout==game.controller.Layout.STANDARD,"A fresh install uses the Standard pad layout")
 var mode: int=game.view.camera_mode
 await tap(JOY_BUTTON_Y)
 expect(game.view.camera_mode==(mode+1)%4,"Y changes the camera")
 game.view.camera_mode=0;mode=0;game.view.look_offset=Vector2.ZERO
 var hold:=InputEventJoypadButton.new();hold.device=3;hold.button_index=JOY_BUTTON_RIGHT_STICK;hold.pressed=true
 Input.parse_input_event(hold);await process_frame
 await tilt(JOY_AXIS_RIGHT_X,.9)
 # The game's own frame step is off here; run it by hand.
 for i in 8:game._process(.05)
 expect(game.view.look_offset.x>.1 and game.view.look_held,"Holding the right stick in turns the camera with it")
 expect(game.flight_input(.016).yaw==0,"The held right stick does not steer the hull")
 await tilt(JOY_AXIS_RIGHT_X,0)
 hold=hold.duplicate();hold.pressed=false;Input.parse_input_event(hold);await settle()
 expect(game.view.camera_mode==mode,"Letting go after looking does not change the camera")
 # The chart zooms about the zone and the right stick pans it.
 game.show_map();await settle()
 var chart=game.map_widget
 chart.place_lens(Vector2(50,50))
 var dpad:=InputEventJoypadButton.new();dpad.device=3;dpad.button_index=JOY_BUTTON_DPAD_RIGHT;dpad.pressed=true
 Input.parse_input_event(dpad);await process_frame
 var start: Vector2=chart.lens_center;game.map_pad(.04)
 var pace: float=chart.lens_center.distance_to(start)
 start=chart.lens_center;game.map_pad(.04)
 expect(pace>0 and is_equal_approx(chart.lens_center.distance_to(start),pace),"A held D-pad direction moves every frame without button repeats")
 var down:=dpad.duplicate();down.button_index=JOY_BUTTON_DPAD_DOWN
 Input.parse_input_event(down);await process_frame
 start=chart.lens_center;game.map_pad(.04)
 var diagonal: Vector2=chart.lens_center-start
 expect(diagonal.x>0 and is_equal_approx(diagonal.x,diagonal.y) and is_equal_approx(diagonal.length(),pace),"A D-pad diagonal has the same speed as one direction")
 dpad=dpad.duplicate();dpad.pressed=false;Input.parse_input_event(dpad)
 down=down.duplicate();down.pressed=false;Input.parse_input_event(down);await process_frame
 game.map_pad(.04);start=chart.lens_center;game.map_pad(.04)
 expect(chart.lens_center==start,"Releasing the D-pad stops the area")
 dpad=dpad.duplicate();dpad.pressed=true;Input.parse_input_event(dpad);await process_frame
 game.controller_connection(3,false);game.map_pad(.04)
 expect(chart.lens_center==start,"Unplugging a controller releases its held map directions")
 dpad=dpad.duplicate();dpad.pressed=false;Input.parse_input_event(dpad);await process_frame
 var ring: Vector2=chart.point(chart.lens_center.x,chart.lens_center.y);var zoom: float=chart.zoom
 await tilt(JOY_AXIS_TRIGGER_RIGHT,1)
 for i in 8:game._process(.05)
 await tilt(JOY_AXIS_TRIGGER_RIGHT,0)
 expect(chart.zoom>zoom and chart.point(chart.lens_center.x,chart.lens_center.y).distance_to(ring)<1.0,"The triggers zoom about the zone, not the chart's middle")
 var lens: Vector2=chart.lens_center;var pan: Vector2=chart.pan
 await tilt(JOY_AXIS_RIGHT_X,.9)
 for i in 8:game._process(.05)
 await tilt(JOY_AXIS_RIGHT_X,0)
 expect(chart.pan.x<pan.x and chart.lens_center==lens,"The right stick pans the chart and leaves the zone")
 # The chart's card toggle and area selection are reachable without walking
 # focus through the actions row.
 await tap(JOY_BUTTON_Y)
 expect(game.stream_species and game.chart_species_button.text==tr("Station"),"Y switches the chart card to species")
 await tap(JOY_BUTTON_Y)
 expect(not game.stream_species and game.chart_species_button.text==tr("Species"),"Y switches the chart card back to the station")
 await tap(JOY_BUTTON_X)
 expect(game.map_slice.has_focus(),"X selects the chart's area")
 await tap(JOY_BUTTON_X)
 expect(game.map_widget.has_focus(),"X returns from the side view to the area")
 var hotkey:=InputEventKey.new();hotkey.physical_keycode=KEY_B;hotkey.keycode=KEY_B;hotkey.pressed=true
 Input.parse_input_event(hotkey);await process_frame
 expect(game.stream_species,"B switches the chart card")
 hotkey=hotkey.duplicate();hotkey.physical_keycode=KEY_N;hotkey.keycode=KEY_N;hotkey.pressed=true
 Input.parse_input_event(hotkey);await process_frame
 expect(game.map_slice.has_focus(),"N selects the chart's area")
 # User bindings outrank the convenient unbound B/N fallbacks.
 var settings=preload("res://native/presentation/settings_menu.gd")
 var bindings:=ConfigFile.new();bindings.set_value("keys","menu_down",KEY_B)
 settings.apply_menu_keys(bindings)
 var ids: Array=[]
 for station in game.session.stations:
  game.map_widget.place_lens(Vector2(station.x,station.y))
  ids=game.zone_stations(game.map_widget.lens_center)
  if ids.size()>1:break
 game.map_slice.frame(game.map_widget.lens_center,game.map_widget.lens_radius,ids[0])
 game.map_slice.grab_focus();await settle()
 expect(ids.size()>1,"Chart fixture contains multiple stations to cycle")
 var chosen: int=game.map_slice.selected_id
 hotkey=hotkey.duplicate();hotkey.physical_keycode=KEY_B;hotkey.keycode=KEY_B
 Input.parse_input_event(hotkey);await settle()
 expect(game.stream_species and game.map_slice.selected_id!=chosen,"B bound to Menu down cycles selection without toggling Species")
 settings.apply_menu_keys(ConfigFile.new())
 for physical in [KEY_B,KEY_N]:
  game.key_bindings.fire=physical;game.map_widget.grab_focus();await settle()
  var species: bool=game.stream_species
  hotkey=hotkey.duplicate();hotkey.physical_keycode=physical;hotkey.keycode=physical
  expect(not game.chart_shortcuts(hotkey),"A configured Fire key is not a chart shortcut")
  Input.parse_input_event(hotkey);await settle()
  expect(game.map_slice.has_focus() and game.stream_species==species,"Rebound Fire selects the area without switching cards")
 game.key_bindings.fire=settings.DEFAULT_KEYS.fire
 # Selecting the area then moving the zone must not be undone by the card
 # toggle: Y only redraws the card, it does not bring the station back under
 # the zone while the stick is still held.
 game.show_map();await settle()
 chart=game.map_widget
 await tap(JOY_BUTTON_A)
 var anchored: Vector2=chart.lens_center
 await tilt(JOY_AXIS_LEFT_X,.9)
 for i in 8:game._process(.05)
 var moved: Vector2=chart.lens_center
 expect(moved.distance_to(anchored)>1,"The area keeps moving after it was selected")
 await tap(JOY_BUTTON_Y)
 expect(chart.lens_center==moved,"Switching the chart card leaves the scrolled area where it is")
 await tilt(JOY_AXIS_LEFT_X,0)
 # The station card below the side view is a third focus stage. Down reaches
 # it, Y builds the species list, and A opens its range dropdown.
 await tap(JOY_BUTTON_X)
 await tap(JOY_BUTTON_DPAD_DOWN)
 expect(game.chart_card.has_focus(),"D-pad down reaches the station card")
 # Guarantee overflow independently of what species this save has found.
 var scroller: ScrollContainer=game.chart_card_scroll
 var card_contents: Control=scroller.get_child(0)
 card_contents.custom_minimum_size.y=1200
 await settle()
 var distances: Array[int]=[]
 for hz in [60,120,240]:
  await tilt(JOY_AXIS_RIGHT_Y,0);game.map_pad(1./hz)
  scroller.scroll_vertical=0
  await tilt(JOY_AXIS_RIGHT_Y,.3)
  for frame in hz:game.map_pad(1./hz)
  distances.append(scroller.scroll_vertical)
 await tilt(JOY_AXIS_RIGHT_Y,0);game.map_pad(1./240)
 print("CHART_SCROLL_60_120_240 ",distances)
 expect(distances[0]>0 and absi(distances[0]-distances[1])<=1 and absi(distances[0]-distances[2])<=1,"Gentle chart scrolling is frame-rate independent at 60/120/240 FPS: %s"%str(distances))
 var limit: VScrollBar=scroller.get_v_scroll_bar()
 scroller.scroll_vertical=int(limit.max_value-limit.page)
 await tilt(JOY_AXIS_RIGHT_Y,.3)
 for frame in 240:game.map_pad(1./240)
 var bottom: int=scroller.scroll_vertical
 await tilt(JOY_AXIS_RIGHT_Y,-.3)
 for frame in 8:game.map_pad(1./240)
 expect(scroller.scroll_vertical<bottom,"Reversing the stick at the bottom moves immediately without accumulated overscroll")
 await tilt(JOY_AXIS_RIGHT_Y,0);game.map_pad(1./240)
 card_contents.custom_minimum_size.y=0
 scroller.scroll_vertical=0
 await settle()
 if game.session.fish_found.size()>1:game.session.fish_found[0]=true;game.session.fish_found[1]=true
 await tap(JOY_BUTTON_Y)
 await tap(JOY_BUTTON_A)
 expect(is_instance_valid(game.chart_habitat_picker) and game.chart_habitat_picker.get_popup().visible,"A opens the station card's range dropdown")
 var range_popup: PopupMenu=game.chart_habitat_picker.get_popup()
 expect(range_popup.item_count>1,"The range dropdown has more than one choice")
 range_popup.set_focused_item(0)
 await tap(JOY_BUTTON_DPAD_UP)
 expect(range_popup.get_focused_item()==range_popup.item_count-1,"D-pad up wraps the range dropdown")
 await tap(JOY_BUTTON_B)
 expect(not game.chart_habitat_picker.get_popup().visible,"B closes the range dropdown")
 await tap(JOY_BUTTON_B)
 expect(game.map_slice.has_focus(),"B returns from the station card to the side view")
 await tap(JOY_BUTTON_B)
 expect(game.map_widget.has_focus(),"B returns from the side view to the area")
 await tap(JOY_BUTTON_B);await settle()
 # The equipment store's Shop, Ship equipment and ship page are one tab row
 # under the bumpers, like Cargo and Workshop.
 game.show_market("equipment");await settle()
 expect(game.page=="market" and game.equipment_tab==0,"The equipment shop opens on Shop")
 await tap(JOY_BUTTON_RIGHT_SHOULDER)
 expect(game.page=="market" and game.equipment_tab==1,"RB moves to Ship equipment")
 await tap(JOY_BUTTON_RIGHT_SHOULDER)
 expect(game.page=="ship_status" and game.ship_status_from_equipment,"RB moves to the ship page")
 await tap(JOY_BUTTON_RIGHT_SHOULDER)
 expect(game.page=="market" and game.equipment_tab==0,"RB wraps from the ship page to Shop")
 await tap(JOY_BUTTON_LEFT_SHOULDER)
 expect(game.page=="ship_status" and game.ship_status_from_equipment,"LB wraps from Shop to the ship page")
 await tap(JOY_BUTTON_LEFT_SHOULDER)
 expect(game.page=="market" and game.equipment_tab==1,"LB returns from the ship page to Ship equipment")
 await tap(JOY_BUTTON_LEFT_SHOULDER)
 expect(game.page=="market" and game.equipment_tab==0,"LB moves from Ship equipment to Shop")
 # Dropdown lists wrap with the pad, including at their first choice, where
 # a stock PopupMenu would simply ignore Up.
 game.show_settings("display");await settle()
 var fps_row=game.find_option(game.settings_panel.column,"fps_limit")
 fps_row.grab_focus();await settle()
 await tap(JOY_BUTTON_A)
 var choices: OptionButton=fps_row.get_node("List")
 var popup: PopupMenu=choices.get_popup()
 expect(popup.visible,"A opens the frame-rate dropdown")
 popup.set_focused_item(0)
 await tap(JOY_BUTTON_DPAD_UP)
 expect(popup.get_focused_item()==popup.item_count-1,"D-pad up at the first choice wraps to the last")
 await tap(JOY_BUTTON_DPAD_DOWN)
 expect(popup.get_focused_item()==0,"D-pad down at the last choice wraps to the first")
 popup.hide();await settle()
 # On a short window even the language list scrolls. Wrapping to its last
 # choice must bring that choice into view, not leave the list at the top.
 root.size=Vector2i(1280,420);await settle()
 game.show_settings("display");await settle()
 var language_row=game.find_option(game.settings_panel.column,"language")
 language_row.grab_focus();await settle()
 await tap(JOY_BUTTON_A)
 var language_list: OptionButton=language_row.get_node("List")
 var language_popup: PopupMenu=language_list.get_popup()
 language_popup.set_focused_item(0)
 await tap(JOY_BUTTON_DPAD_UP)
 var lists: Array=language_popup.find_children("*","ScrollContainer",true,false)
 expect(language_popup.get_focused_item()==language_popup.item_count-1 and not lists.is_empty() and lists[0].scroll_vertical>0,"D-pad up scrolls a long dropdown to its wrapped last choice")
 language_popup.hide();await settle()
 root.size=Vector2i(1280,720);await settle()
 game.show_settings("gamepad");await settle()
 var labels: Array=game.settings_panel.find_children("*","",true,false).filter(func(node):return node is Label or node is Button).map(func(node):return node.text)
 expect(labels.has("Left stick up/down") and labels.has("Right stick left/right"),"Each stick axis can be reassigned")
 game.queue_free();await settle()
 for name in ["gamepad-ui-check.cfg","gamepad-ui-check.json","gamepad-ui-check.json.bak"]:DirAccess.remove_absolute("user://"+name)
 print("GAMEPAD_UI ",checks," checks; ",failures," failures");quit(1 if failures else 0)
