extends SceneTree
class MusicProbe extends "res://native/presentation/dive_audio.gd":
 var transitions: Array = []
 func apply_music_pause(paused: bool) -> void:transitions.append(paused)
var failures := 0
func expect(ok: bool, why: String) -> void:
 if not ok:failures+=1;push_error(why)
func _initialize():call_deferred("run")
func run():
 preload("decline_reconstruction.gd").attach(self)
 var args := OS.get_cmdline_user_args()
 var app=load("res://scenes/native_main.tscn").instantiate()
 app.save_path="user://engine-ui-check.json";app.settings_path="user://engine-ui-check.cfg"
 DirAccess.remove_absolute(app.settings_path)
 root.add_child(app);await process_frame;await process_frame
 expect(app.content.root.is_empty() and app.title_menu.new_button.disabled,"Empty engine never reads a parent JAR or starts without content")
 expect(not app.title_menu.logo.visible,"Original logo is absent before import")
 expect(app.title_menu.help.text.contains("W / S · Throttle"),"Title help describes graduated keyboard throttle by default")
 expect(app.title_dock.abyss.lamps.all(func(lamp):return not lamp.visible) and app.title_dock.abyss.beams.all(func(beam):return not beam.visible),"The empty title has no orphaned submarine headlights or beam cones")
 expect(not app.title_dock.abyss.plankton.visible,"The empty title has no open-water plankton before content is imported")
 expect(not app.title_dock.abyss.particles.visible,"The empty title stays clear of low-resolution particle trails")
 await app.open_cache(args[0]);await process_frame
 expect(app.title_dock.abyss.particles.visible,"The imported station backdrop restores its water particles")
 expect(not app.title_menu.new_button.disabled and app.title_menu.logo.texture!=null,"Imported content enables play and supplies original logo")
 expect(not app.title_menu.continue_button.disabled,"Load stays available for importing the first save")
 # An import from before the water palette waits for the JAR again; a build
 # whose JAR has no palette table imports an empty one and plays.
 var palette=app.content.data.water_palette
 app.content.data.erase("water_palette");app.refresh_title()
 expect(app.title_menu.new_button.disabled and app.title_menu.continue_button.disabled and app.status.text.contains("JAR"),"An import from an older version asks for the JAR before play")
 app.launch_game(false,"Outdated")
 expect(not app.launching,"An outdated import cannot be launched")
 app.content.data.water_palette=[];app.refresh_title()
 expect(not app.title_menu.new_button.disabled and app.status.text.is_empty(),"A build without a palette table plays with neutral water")
 app.content.data.water_palette=palette;app.refresh_title()
 # About: the original game's own credits from the JAR, and the remake's links.
 app.show_about();await process_frame
 var about_text:=func() -> String:
  return "\n".join(app.modal.find_child("AboutPage",true,false).get_children().filter(func(node):return node is Label).map(func(node):return node.text))
 expect(root.gui_get_focus_owner()!=null and root.gui_get_focus_owner().name=="OriginalTab","About opens on the original game's tab")
 expect(about_text.call().contains(app.content.text(25)) and about_text.call().contains("Martin Brüning") and not about_text.call().contains("\n\n\n"),"The original's copyright and credits come from the JAR, without the phone's blank screens")
 app.show_about("remake");await process_frame
 var links: Array=app.modal.find_child("AboutPage",true,false).get_children().filter(func(node):return node is Button).map(func(node):return node.tooltip_text)
 expect(links==["https://github.com/TheWWWorm/abyssal","https://abyssal.wwworm.com/","https://abyssal.wwworm.com/wiki/","https://github.com/TheWWWorm"],"The remake's tab links the source, website, wiki and author")
 expect(about_text.call().contains("Apache"),"The remake's tab names its licence")
 app.close_modal()
 # A window that ignores a dropped game file looks broken, so a drop it cannot
 # use has to say so rather than do nothing at all.
 app.status.text=""
 app.dropped_files(PackedStringArray(["/tmp/not-a-game.txt"]))
 expect(app.status.text.contains(".jar"),"A dropped file of the wrong kind says what would have worked")
 app.import_busy=true;app.status.text="unchanged"
 app.dropped_files(PackedStringArray(["/tmp/whatever.jar"]))
 expect(app.status.text=="unchanged","A drop during an import is ignored rather than starting a second one")
 app.import_busy=false
 for dimensions in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(3440,1440),Vector2i(5120,2880)]:
  root.size=dimensions;await process_frame;await process_frame
  for node in [app.title_menu.logo,app.title_menu.panel,app.title_menu.status,app.title_menu.footer,app.title_menu.edition]:
   expect(root.get_visible_rect().encloses(node.get_global_rect()),"Menu fits %s: %s"%[dimensions,node.name])
  app.title_menu.toggle_help();await process_frame
  expect(root.get_visible_rect().encloses(app.title_menu.help.get_global_rect()),"Help fits %s"%dimensions)
  app.title_menu.toggle_help();app.show_settings();await process_frame;await process_frame
  expect(root.get_visible_rect().encloses(app.settings_panel.get_global_rect()),"Options fit %s"%dimensions)
  app.settings_panel.back()
 app.show_settings("gameplay");await process_frame;await process_frame
 var title_depth:=panel_button(app.settings_panel,"Depth limit markers")
 expect(title_depth!=null and title_depth.get_node("Value").text=="Near limits","Fresh title options default depth markers to Near limits")
 var title_hints:=panel_button(app.settings_panel,"Gameplay tips & control hints")
 expect(title_hints!=null and title_hints.get_node("Value").text=="On","Title options expose enabled gameplay hints")
 title_hints.pressed.emit();await process_frame
 var title_config:=ConfigFile.new();title_config.load(app.settings_path)
 expect(not bool(title_config.get_value("interface","hints",true)) and app.loading_hint(1).is_empty(),"Turning hints off at the title also removes loading tips")
 panel_button(app.settings_panel,"Gameplay tips & control hints").pressed.emit();await process_frame
 title_config.load(app.settings_path)
 expect(bool(title_config.get_value("interface","hints",false)),"The title switch restores hints")
 panel_button(app.settings_panel,"Depth limit markers").get_node("List").item_selected.emit(0);await process_frame
 expect(panel_button(app.settings_panel,"Depth limit markers").get_node("Value").text=="Off","Players can still explicitly disable depth markers")
 app.settings_panel.back()
 expect(not app.settings_panel.visible,"Back at the top of settings closes the panel")
 app.show_settings("steering");await process_frame;await process_frame
 panel_button(app.settings_panel,"Mouse wheel throttle").pressed.emit();await process_frame
 expect(app.title_menu.help.text.contains("S · Stop"),"Enabling wheel throttle updates the title's stop-key help")
 panel_button(app.settings_panel,"Mouse wheel throttle").pressed.emit();await process_frame
 expect(app.title_menu.help.text.contains("W / S · Throttle"),"Disabling wheel throttle restores the title's graduated-throttle help")
 app.settings_panel.back();app.settings_panel.back()
 # Browser build: a corner fullscreen switch on the bare main menu only.
 app.fullscreen_button.web_build=true;app._process(0)
 var corner: Rect2=app.fullscreen_button.get_global_rect()
 expect(app.fullscreen_button.visible and corner.end.x>root.get_visible_rect().size.x-120 and corner.position.y<120,"The browser main menu shows fullscreen in the top-right corner")
 app.show_settings();app._process(0)
 expect(not app.fullscreen_button.visible,"The corner switch steps aside for settings")
 app.settings_panel.back();app._process(0)
 expect(app.fullscreen_button.visible,"It comes back with the main menu")
 app.fullscreen_button.web_build=false;app._process(0)
 expect(not app.fullscreen_button.visible,"Desktop and phone apps do not show it")
 root.size=Vector2i(1280,720);app.show_start();await process_frame
 expect(app.face_preview.texture!=null,"Portrait creator reads local JAR art")
 # The original draws chin, eyes and hair apart, so each goes with every other.
 var table: Array=app.face_table()
 app.set_face_sex(false);app.face_skin=0;app.refresh_face()
 expect(app.face_counts().slice(0,4)==[2,table[4][0].size(),table[3][0].size(),table[2][0].size()],"A man's sheet offers both skins and every hair, eyes and chin of his column")
 var face_before: Array=app.face_layers.duplicate();app.step_face(1,1)
 expect(app.face_layers[4]!=face_before[4] and app.face_layers.slice(0,4)==face_before.slice(0,4) and app.face_layers[5]==face_before[5],"Stepping the hair changes the hair alone")
 face_before=app.face_layers.duplicate();app.step_face(2,1)
 expect(app.face_layers[3]!=face_before[3] and app.face_layers[2]==face_before[2] and app.face_layers[4]==face_before[4],"Stepping the eyes changes the eyes alone")
 app.close_modal();app.launch_game(false,"Engine test");await process_frame;await process_frame
 var game=current_scene
 expect(game!=null and not game.view.pack.enabled,"Native gameplay needs no material pack")
 expect(game.retro,"The original-style cargo and hull HUD is enabled when no preference was saved")
 expect(not game.graphics.depth_limits and not game.view.depth_limits,"A saved Off preference is preserved when starting the game")
 game.show_settings("gameplay");await process_frame
 panel_button(game.settings_panel,"Depth limit markers").get_node("List").item_selected.emit(1);await process_frame
 expect(game.graphics.depth_limits and not game.graphics.depth_limits_always and game.view.depth_limits and not game.view.depth_limits_always,"Choosing Near limits enables the conditional markers in the running game")
 game.close_page()
 game.set_process(false)
 game.close_page();game.show_dialogue([{"speaker":"Test","text":"Departure briefing"}],game.close_page)
 await process_frame;await process_frame
 expect(game.page=="dialogue" and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"A briefing opened after closing a menu retains the visible cursor")
 game.close_page();await process_frame
 expect(not game.suppress_fire_until_release,"Closing with no held buttons does not suppress the first shot")
 var hook=game.world.region.loadout.all_weapons().filter(func(weapon):return weapon.fishing)[0]
 expect(hook.request_fire(game.world.region.player.pose,40),"Freshly loaded fishing gear fires on the first request")
 game.world.region.events=[];game.world.region.active_transmission=null;game.world.region.pending_mission=null
 hook.remaining.fill(-1);hook.elapsed=hook.cooldown
 var launched: int=hook.launch_serial
 var right_click:=InputEventMouseButton.new();right_click.button_index=MOUSE_BUTTON_RIGHT;right_click.pressed=true
 game._input(right_click);right_click.pressed=false;game._input(right_click)
 game.world.accumulator=0;game.world.advance(.001,game.flight_input())
 expect(hook.launch_serial==launched,"Short click waits for a fixed simulation tick")
 game.world.advance(.04,game.flight_input())
 expect(hook.launch_serial==launched+1,"A quick hook click survives release and a render frame with no simulation step")
 hook.remaining.fill(-1);hook.elapsed=hook.cooldown;launched=hook.launch_serial
 var harpoon_key:=InputEventKey.new();harpoon_key.physical_keycode=game.key_bindings.harpoon;harpoon_key.keycode=harpoon_key.physical_keycode;harpoon_key.pressed=true
 game._input(harpoon_key)
 game.world.accumulator=0;game.world.advance(.04,game.flight_input())
 expect(hook.launch_serial==launched+1,"The harpoon key fires the harpoon")
 game.show_pause();expect(game.weapon_presses.is_empty() and game.world.weapon_pending.is_empty(),"Opening a menu clears pending weapon presses")
 game.set_process(true)
 game.close_page();game.world.depart();game.view._process(0);game._process(0);await process_frame
 expect(game.instruments.visible and not game.dashboard.visible,"Classic instruments with enhanced lighting")
 game.set_graphics_mode(false);game._process(0);await process_frame
 expect(game.instruments.visible and not game.dashboard.visible,"Classic instruments with classic lighting")
 for dimensions in [Vector2i(800,600),Vector2i(1280,720),Vector2i(3440,1440)]:
  root.size=dimensions;await process_frame;game.layout();await process_frame
  var gauge: Rect2=game.instruments.gauge_rect()
  expect(gauge.size.y>gauge.size.x*8 and gauge.position.x>game.ui.size.x*.8,"Depth instrument is a right-hand vertical column")
  expect(Rect2(Vector2.ZERO,game.ui.size).encloses(gauge),"Depth column fits the viewport")
  expect(not game.condition.get_global_rect().intersects(gauge),"Depth and ship status do not overlap")
  expect(game.classic_frame.imported_art.image("i_weight")!=null,"Cargo instrument uses owner-imported original icon")
 # Retro HUD: the cargo bar and the bottom row, clear of the standard HUD,
 # with the hold taken off the gauges' line.
 game.retro=true
 for dimensions in [Vector2i(800,600),Vector2i(1280,720),Vector2i(3440,1440)]:
  root.size=dimensions;await process_frame;game.layout();game._process(0);await process_frame
  var bands: Array[Rect2]=game.retro_hud.bands()
  expect(game.retro_hud.visible and bands.size()==2,"Retro HUD shows its cargo bar and bottom row in flight")
  var helm: Rect2=game.classic_frame.panel_rect()
  helm=Rect2(Vector2(game.ui.size.x*.5,game.ui.size.y-game.classic_frame.lift)+helm.position*game.classic_frame.scale_factor,helm.size*game.classic_frame.scale_factor)
  for band in bands:
   expect(Rect2(Vector2.ZERO,game.ui.size).encloses(band),"Retro bands fit the viewport")
   expect(not band.intersects(game.condition.get_global_rect()) and not band.intersects(game.instruments.gauge_rect()) and not band.intersects(helm),"Retro bands clear the gauges, depth column and helm strip")
  expect(not game.condition.info.contains("/%dt"%game.session.ship.capacity()),"The retro cargo bar takes the hold off the gauges' line")
  expect(game.condition.bars_hidden and game.objective_label.position.y<22+102*game.hud_scale(),"The retro bottom bars replace the top gauge rows")
 game.retro=false;game.layout();game._process(0);await process_frame
 expect(not game.retro_hud.visible and not game.condition.bars_hidden and game.classic_frame.lift==0.0 and game.condition.info.contains("/%dt"%game.session.ship.capacity()),"Retro HUD off restores the standard HUD")
 game.save_settings();game.retro=true;game.read_settings()
 expect(not game.retro,"An explicit saved choice to disable Retro HUD survives the new default")
 root.size=Vector2i(1280,720);await process_frame
 expect(game.camera.far==10000,"Open ocean retains 10 km visibility")
 expect(not game.graphics.station_smoothing,"Station smoothing defaults off")
 for modern in [false,true]:
  game.set_graphics_mode(modern);game.view._process(0)
  expect(not game.view.library.station_smoothing,"Lighting mode keeps the independent pixelated station setting")
  var station=game.view.station_nodes[0]
  var station_mesh: MeshInstance3D=station.figure.get_node("Mesh")
  var geometry: Mesh=station_mesh.mesh
  var collision_bodies: Array=station_mesh.find_children("*","StaticBody3D",false,false)
  expect(not collision_bodies.is_empty(),"Detailed station has ray collision bodies before filtering")
  var revision: int=game.view.revision
  var neighbor_root:=Node3D.new();game.view.add_child(neighbor_root)
  var neighbor=game.view.model(int(station.record.id),32,neighbor_root,false)
  neighbor.set_stream_visibility(.35)
  for smoothing in [true,false,true,false]:
   game.graphics.station_smoothing=smoothing;game.apply_graphics()
   expect(game.view.revision==revision and game.view.station_nodes[0]==station,"Filtering leaves the ocean scene and station identity intact")
   expect(station.figure.get_node("Mesh")==station_mesh and station_mesh.mesh==geometry,"Station filtering preserves mesh nodes and geometry")
   expect(collision_bodies.all(func(body):return is_instance_valid(body) and body.get_parent()==station_mesh),"Filtering preserves the attached station ray collision bodies")
   var shadow: MeshInstance3D=station.figure.get_node_or_null("StationShadow")
   expect((shadow!=null and shadow.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and station_mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) if modern else station_mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED,"Filtering preserves the active station shadow caster")
   expect(neighbor.stream_visibility==.35 and neighbor.get_parent()==neighbor_root,"Filtering preserves a streamed station's fade and parent")
   for visual in [station,neighbor]:
    var mesh: MeshInstance3D=visual.figure.get_node("Mesh")
    var mat: ShaderMaterial=mesh.get_surface_override_material(0)
    expect(mat.shader.code.contains("albedo : source_color, filter_linear_mipmap_anisotropic" if smoothing else "albedo : source_color, filter_nearest_mipmap"),"Current and distant stations use the selected texture filter in either lighting mode")
  neighbor_root.queue_free()
 for pair in [[KEY_P,KEY_T],[KEY_T,KEY_Y]]:
  game.key_bindings.autopilot=pair[0];game.key_bindings.time=pair[1];game.migrate_travel_bindings()
  expect(game.key_bindings.autopilot==KEY_R and game.key_bindings.time==KEY_T,"Previous default bindings migrate to R/T")
 game.key_bindings.autopilot=KEY_T;game.key_bindings.time=KEY_Y;game.key_bindings.dock=KEY_R;game.migrate_travel_bindings()
 expect(game.key_bindings.dock==KEY_R and game.key_bindings.autopilot==KEY_T,"Migration preserves an existing custom R binding")
 game.key_bindings.dock=KEY_E;game.migrate_travel_bindings()
 game.message.text="Time · 1×";game.notification_time=7;game.world.speed=2;game._process(0)
 expect(game.message.text=="Time · 2×","Time notice follows live simulation speed")
 game.notice("Time · 1×");game.notice("Time · 2×")
 expect(not game.notice_history.any(func(value):return value.label.text.begins_with("Time ·")),"Repeated speed changes do not stack stale time notices")
 expect(game.key_bindings.autopilot==KEY_R and game.key_bindings.time==KEY_T,"Autopilot R and time T defaults")
 await check_objective_destinations(game)
 game.show_settings("gameplay");await process_frame;await process_frame
 expect(panel_button(game.settings_panel,"Objective travel")!=null and panel_button(game.settings_panel,"Ship collisions")!=null,"Gameplay settings expose both travel styles and optional vessel contact")
 game.world.objective_travel_mode=1;game.world.ship_collisions=true;game.view.boost_fov=false;game.save_settings()
 game.world.objective_travel_mode=0;game.world.ship_collisions=false;game.view.boost_fov=true;game.read_settings()
 expect(game.world.objective_travel_mode==1 and game.world.ship_collisions and not game.view.boost_fov,"Travel, vessel contact and boost-view preferences survive a settings reload")
 game.show_destinations()
 var travel_choice:=named_button(game,"Objective travel · Open water")
 expect(travel_choice!=null,"Autopilot exposes the saved travel style beside its objective action")
 if travel_choice!=null:travel_choice.pressed.emit()
 expect(game.world.objective_travel_mode==0,"Autopilot can switch travel styles without leaving the menu")
 game.world.ship_collisions=false;game.view.boost_fov=true;game.save_settings()
 game.session.campaign.primary.kind=8;game.session.campaign.primary.destination=game.session.station_id
 game.show_destinations()
 for i in 6:await process_frame
 expect(named_button(game,"NEXT")==null and game.overlay.find_child("Pagination",true,false)==null,"Autopilot is one page")
 expect(game.column.find_children("*","Label",true,false).any(func(node):return node.text.contains("Hold R")),"Quest destination includes hold-R navigation guidance")
 expect(not game.column.find_children("*","Button",true,false).any(func(node):return node.text=="Back to flight"),"No redundant return-to-flight action")
 game.close_page()
 var key:=InputEventKey.new();key.physical_keycode=KEY_R;key.pressed=true;game._unhandled_input(key)
 expect(game.page.is_empty(),"T waits for tap versus hold")
 key.pressed=false;game._unhandled_input(key)
 expect(game.page=="destinations","R release opens autopilot")
 game.close_page();key.pressed=true;game._unhandled_input(key);game.autopilot_pressed_at-=500;game._process(0)
 expect(game.world.autopilot and game.page.is_empty(),"Hold R navigates the current objective without opening a menu")
 key.pressed=false;game._unhandled_input(key)
 key.pressed=true;game._unhandled_input(key)
 expect(not game.world.autopilot and game.page.is_empty(),"Pressing the autopilot key disengages immediately")
 key.pressed=false;game._unhandled_input(key)
 expect(game.page.is_empty() and game.autopilot_pressed_at<0,"Releasing a disengage press neither opens the menu nor queues a hold")
 game.world.route_to(game.session.station_id);game.perform("autopilot")
 expect(not game.world.autopilot and game.page.is_empty(),"Pad and touch autopilot actions disengage without a menu")
 game.show_settings("bindings")
 for i in 4:await process_frame
 expect(game.settings_panel.column.find_children("*","Button",true,false).any(func(node):return node.text.begins_with("Autopilot (tap / hold)") and node.is_visible_in_tree()),"Autopilot control is prominently visible")
 await check_key_rebinding(game)
 game.close_page()
 await check_chart_keyboard(game)
 game.show_map();await process_frame
 expect(game.map_widget!=null,"Searchable route map retained")
 for direction in [Vector3(1,0,0),Vector3(0,0,1),Vector3(-1,0,0),Vector3(0,0,-1),Vector3(1,1,-1)]:
  game.world.region.player.pose.face([direction.x*4096,direction.y*4096,direction.z*4096])
  expect(game.map_widget.heading().dot(Vector2(direction.x,direction.z).normalized())>.999,"Map heading follows actual planar ship orientation")
 game.world.region.player.pose.face([0,4096,0])
 expect(game.map_widget.heading()==Vector2.ZERO,"Vertical flight does not invent a north-facing map arrow")
 game.close_page();game._process(0)
 await check_chart_actions_fit(game)
 expect(not game.objective_label.get_parsed_text().contains("Time "),"Time acceleration is not mixed into mission instructions")
 expect(game.objective_label.bbcode_enabled and game.objective_label.get_parsed_text().contains("CURRENT OBJECTIVE"),"Quest panel distinguishes title, body, progress and navigation hint")
 var timed=game.world.region;var limit: int=timed.time_limit;var spent: int=timed.elapsed_ms
 timed.time_limit=spent+151000;game._process(0)
 expect(game.objective_label.get_parsed_text().contains("Time left · 02:31"),"A timed job counts down its remaining time on the HUD")
 timed.time_limit=spent+3725000;game._process(0)
 expect(game.objective_label.get_parsed_text().contains("01:02:05"),"The countdown shows hours once there are any")
 timed.time_limit=limit;game._process(0)
 expect(not game.objective_label.get_parsed_text().contains("Time left"),"Untimed jobs show no countdown")
 check_music_transitions(game)
 await check_dock_navigation(game)
 await check_departure(game)
 await check_enemy_cues(game)
 check_oblique_portals(game)
 await check_save_feedback(game)
 await check_confirmations(game)
 await check_option_focus(game)
 await check_gameplay_hints(game)
 check_settings_sanitizing(game)
 check_display_ratios(game)
 check_damage_bearings(game)
 await check_action_freeze(game)
 check_save_transfer(game)
 await check_controls_sections(game)
 await check_trade_quantity(game)
 await check_outside_safety(game)
 await check_notice_band(game)
 await check_travel_fade(game)
 check_motion_steering()
 check_touch_chase_and_gate_axis()
 check_free_look(game)
 check_gate_effects(game)
 await check_dock_notices(game)
 await check_flight_notices(game)
 await check_dialogue_history(game)
 await check_profile_portrait(game)
 await check_wheel_throttle(game)
 await check_station_availability(game)
 check_continuous_catch(game)
 check_source_weapon_audio(game)
 await check_catch_notice(game)
 await check_dialogue_keeps_auto_fire(game)
 await check_radio_chain(game)
 await check_auto_fire_banks(game)
 await check_catch_view(game)
 await check_limit_arrow(game)
 await check_load_slots(game)
 await check_docked_objective_route(game)
 game.queue_free();await process_frame
 DirAccess.remove_absolute("user://engine-ui-check.json");DirAccess.remove_absolute("user://engine-ui-check.json.bak");DirAccess.remove_absolute("user://engine-ui-check.cfg")
 print("ENGINE_UI ",failures," failures")
 quit(1 if failures else 0)

func chart_key(code: int, repeat_press := false) -> void:
 var key:=InputEventKey.new();key.keycode=code;key.physical_keycode=code;key.pressed=true;key.echo=repeat_press
 Input.parse_input_event(key);await process_frame
 key=key.duplicate();key.pressed=false;key.echo=false;Input.parse_input_event(key);await process_frame
func chart_hold(code: int, down: bool, echo: bool=false) -> void:
 var key:=InputEventKey.new();key.keycode=code;key.physical_keycode=code;key.pressed=down;key.echo=echo
 Input.parse_input_event(key);await process_frame

func check_chart_keyboard(game) -> void:
 var processing: bool=game.is_processing();game.set_process(false)
 var fire: int=game.key_bindings.fire;game.key_bindings.fire=KEY_F6
 game.show_map()
 for i in 3:await process_frame
 expect(root.gui_get_focus_owner()==game.map_widget,"The map opens with its reticle ready for keyboard navigation")
 var center: Vector2=game.map_widget.place_lens(Vector2(50,50))
 await chart_hold(KEY_RIGHT,true);game.map_pad(.04)
 expect(game.map_widget.lens_center.x>center.x and game.map_widget.has_focus(),"Right moves the reticle without switching to a station control")
 var first_step: float=game.map_widget.lens_center.x-center.x
 center=game.map_widget.lens_center;game.map_pad(.04)
 expect(is_equal_approx(game.map_widget.lens_center.x-center.x,first_step),"A held direction moves on the next frame without waiting for OS repeat")
 center=game.map_widget.lens_center;await chart_hold(KEY_RIGHT,true,true)
 expect(game.map_widget.lens_center==center,"Key-repeat events do not add extra reticle movement")
 await chart_hold(KEY_DOWN,true);game.map_pad(.04)
 var diagonal: Vector2=game.map_widget.lens_center-center
 expect(diagonal.x>0 and is_equal_approx(diagonal.x,diagonal.y) and is_equal_approx(diagonal.length(),first_step),"Two held directions move diagonally at the same total speed")
 await chart_hold(KEY_RIGHT,false);await chart_hold(KEY_DOWN,false);game.map_pad(.04)
 center=game.map_widget.lens_center;game.map_pad(.04)
 expect(game.map_widget.lens_center==center,"Releasing both directions stops the reticle immediately")
 await chart_hold(KEY_UP,true);await chart_hold(KEY_LEFT,true);game.map_pad(.04)
 expect(game.map_widget.lens_center.y<center.y and game.map_widget.lens_center.x<center.x,"Up and Left can be held together")
 await chart_hold(KEY_UP,false);await chart_hold(KEY_LEFT,false);game.map_pad(.04)
 await chart_hold(KEY_RIGHT,true);await chart_hold(KEY_LEFT,true)
 center=game.map_widget.lens_center;game.map_pad(.04)
 expect(game.map_widget.lens_center==center,"Opposing held directions cancel")
 await chart_hold(KEY_RIGHT,false);await chart_hold(KEY_LEFT,false)
 await chart_hold(KEY_DOWN,true);game.map_slice.grab_focus();game.map_widget.grab_focus()
 center=game.map_widget.lens_center;game.map_pad(.04)
 expect(game.map_widget.lens_center==center,"Leaving reticle focus clears held directions")
 await chart_hold(KEY_DOWN,false)
 var target := -1
 for station in game.session.stations:
  if station.id!=game.session.station_id and game.world.stream_denial(station.id).is_empty() and game.zone_stations(Vector2(station.x,station.y)).size()>1:
   target=station.id;break
 expect(target>=0,"A reachable group of stations is available for keyboard route selection")
 if target>=0:
  var station: Dictionary=game.session.stations[target]
  center=game.map_widget.place_lens(Vector2(station.x,station.y));game.map_widget.zone_moved.emit(center,-1)
  await chart_key(KEY_F6)
  expect(game.page=="map" and game.map_slice.has_focus() and game.map_widget.area_selected,"First Fire visibly marks the selected area and enters station selection")
  for code in [KEY_RIGHT,KEY_DOWN,KEY_LEFT,KEY_UP]:
   var ids: Array=game.map_slice.ids.duplicate();var at: int=ids.find(game.map_slice.selected_id)
   var step: int=1 if code in [KEY_RIGHT,KEY_DOWN] else -1
   await chart_key(code)
   expect(game.map_slice.selected_id==ids[posmod(at+step,ids.size())] and game.map_widget.lens_center==center,"Each direction cycles stations without moving the selected region")
  await chart_key(KEY_ESCAPE)
  expect(game.page=="map" and game.map_widget.has_focus() and not game.map_widget.area_selected,"Back returns to the reticle and clears the selected-area indicator")
  await chart_key(KEY_ENTER)
  expect(game.map_slice.has_focus(),"Enter also selects the region")
  game.map_slice.choose(target)
  await chart_key(KEY_F6)
  expect(game.page=="confirm" and not game.world.autopilot,"Second Fire asks to travel to the selected station")
  if named_button(game,"Travel")!=null:named_button(game,"Travel").pressed.emit()
  expect(game.world.autopilot and game.world.gate_navigation and game.world.stream_destination==target,"The confirmed chart destination guides the submarine to STREAM")
  game.world.cancel_autopilot();game.close_page()
  game.autonavigate_from_journal(target)
  if named_button(game,"Travel")!=null:named_button(game,"Travel").pressed.emit()
  expect(game.world.autopilot and game.world.gate_navigation and game.world.stream_destination==target,"A mission-journal destination in STREAM range uses the gate")
  game.world.cancel_autopilot();game.close_page()
  game.world.objective_travel_mode=game.World.ObjectiveTravel.OPEN_WATER
  game.map_destination=target;game.show_map()
  for i in 3:await process_frame
  await chart_key(KEY_ENTER);game.map_slice.choose(target);await chart_key(KEY_ENTER)
  if named_button(game,"Travel")!=null:named_button(game,"Travel").pressed.emit()
  expect(game.world.autopilot and game.world.destination==target and game.world.stream_destination<0 and not game.world.gate_navigation,"The open-water preference sends chart confirmation directly to the station")
  game.world.cancel_autopilot();game.close_page()
  game.autonavigate_from_journal(target)
  if named_button(game,"Travel")!=null:named_button(game,"Travel").pressed.emit()
  expect(game.world.autopilot and game.world.destination==target and game.world.stream_destination<0 and not game.world.gate_navigation,"The mission journal uses the same open-water preference")
  game.world.cancel_autopilot();game.close_page();game.world.objective_travel_mode=game.World.ObjectiveTravel.STREAM
 game.key_bindings.fire=fire;game.set_process(processing)

func check_station_availability(game) -> void:
 game.session.docked=true;game.session.notices.clear();game.gameplay_hints=false
 game.session.campaign.chapter=1;game.session.campaign.rebel_stations[game.session.station_id]=false
 game.show_station()
 for i in 4:await process_frame
 for key in ["MAP","TRADE"]:
  var node=named_button(game,key)
  expect(node!=null and not node.disabled and node.focus_mode==Control.FOCUS_ALL and not node.has_node("Availability"),"Locked station %s remains focusable and clickable without an extra status label"%key)
  expect(node.get_theme_color("font_color")==game.colours().faint,"Locked station %s keeps its dimmed appearance"%key)
  node.pressed.emit();await process_frame
  expect(game.page=="station" and game.message.text==game.session.text(game.session.service_denial(key.to_lower())),"Selecting locked %s shows the original refusal without opening the service"%key)
 game.show_station_missions();await process_frame
 var contracts=game.column.find_children("*","Button",true,false).filter(func(node):return node.accessibility_name=="Available contracts")
 expect(contracts.size()==1 and not contracts[0].disabled,"The dim contract board remains clickable")
 if contracts.size()==1:
  var reason: String=contracts[0].tooltip_text
  contracts[0].pressed.emit();await process_frame
  expect(game.message.text==reason and game.page!="market","The contract board answers its selection without opening an unavailable market")
 game.session.campaign.chapter=12;game.session.campaign.rebel_stations[game.session.station_id]=true
 game.show_station();await process_frame
 expect(not named_button(game,"MAP").disabled and not named_button(game,"TRADE").disabled,"Unlocked station services become enabled again")
 game.session.ship.equipment.clear()
 for id in [15,18,21,24,27]:game.session.ship.equipment.append(game.session.make_equipment(id))
 game.equipment_tab=1;game.market_category=""
 root.size=Vector2i(1280,600);game.layout();game.show_market("equipment")
 for i in 6:await process_frame
 var stock=game.column.find_child("StockRows_equipment1",true,false) as ScrollContainer
 expect(stock!=null and stock.find_children("Stock_*","Button",true,false).size()==5 and named_button(game,"NEXT")==null,"Fitted systems are one scrolling list without page buttons")
 if stock!=null:
  expect(game.overlay.get_global_rect().encloses(stock.get_global_rect()),"The list scrolls inside the frame")
  var bar: VScrollBar=stock.get_v_scroll_bar()
  if bar.max_value>bar.page:
   stock.scroll_vertical=int(bar.max_value);await process_frame
   var bottom: int=stock.scroll_vertical
   stock.find_child("Stock_4",true,false).pressed.emit()
   for i in 3:await process_frame
   stock=game.column.find_child("StockRows_equipment1",true,false)
   expect(game.market_selection==4 and stock.scroll_vertical==bottom,"Picking a row keeps the list where it was scrolled")
 game.session.credits=0;game.equipment_tab=0;game.show_market("equipment")
 for i in 4:await process_frame
 var buy=named_button(game,"Buy ·")
 if buy!=null:
  expect(not buy.disabled and not buy.tooltip_text.is_empty() and game.column.find_child("UnavailableReason",true,false)==null,"An unavailable purchase remains clickable without extra status text")
  var before: int=game.session.ship.equipment.size()
  var reason: String=buy.tooltip_text
  buy.pressed.emit();await process_frame
  expect(game.message.text==reason and game.session.credits==0 and game.session.ship.equipment.size()==before,"A refused purchase shows its original explanation without charging or installing anything")
 game.close_page()

func check_continuous_catch(game) -> void:
 var feedback_mode: int=game.fishing_feedback;game.fishing_feedback=game.SettingsMenu.FishingFeedback.LINE
 var region=game.world.region
 var fish=load("res://native/simulation/creature.gd").new()
 fish.struggle_total=5000;fish.struggle_remaining=5000;fish.struggle_time=0
 var hook=load("res://native/simulation/fishing.gd").new();hook.target=fish;hook.hooked=true
 var original: Array=region.fishing;region.fishing=[hook]
 game.update_catch_feedback(region,true)
 var first: float=game.struggle.value
 fish.struggle_time=800;game.update_catch_feedback(region,true)
 expect(game.struggle.visible and game.struggle.value>first and fish.struggle_remaining==5000,"Catch progress advances inside the two-second strength interval")
 var middle: float=game.struggle.value
 fish.struggle_time=840;game.update_catch_feedback(region,true)
 expect(game.struggle.value>middle and game.struggle.value-middle<1,"Catch progress resolves individual simulation steps rather than integer percentages")
 fish.struggle_total=2100;fish.struggle_remaining=100;fish.struggle_time=200
 game.update_catch_feedback(region,true)
 expect(game.struggle.value<75 and game.struggle.timer.text=="1.8 s","The final partial strength budget still has a full struggle interval; the countdown must not finish early")
 hook.towing=true;hook.capture_distance=400;hook.tow_start_distance=10000
 fish.pose.origin=region.player.pose.origin.duplicate();fish.pose.origin[0]+=5200
 game.update_catch_feedback(region,true)
 expect(game.struggle.visible and absf(game.struggle.value-50)<.1 and game.struggle.stage=="reel" and game.struggle.timer.text=="0.5 s","Reeling retains its diagram and countdown through collection")
 region.fishing=original;game.update_catch_feedback(region,false)
 game.fishing_feedback=feedback_mode

func check_catch_notice(game) -> void:
 # A catch names what went into the hold and its weight, not only "Caught".
 game.session.docked=false;game.close_page();await process_frame
 var region=game.world.region
 var fish=region.creatures.front() if not region.creatures.is_empty() else null
 if fish!=null:
  var queued: int=region.events.size()
  fish.events.append("caught");region.step(40)
  var caught: Array=region.events.slice(queued).filter(func(entry):return entry.get("goods",-1)==fish.species)
  expect(caught.size()==1 and caught[0].amount==fish.mass,"A catch event carries its species and weight")
 region.events.append({"kind":"notice","text":game.tr("Caught"),"goods":0,"amount":7})
 game.message.text="";game.notification_time=0
 game.consume_events()
 expect(game.message.text==game.tr("%s · %s %dt")%[game.tr("Caught"),game.item_name(0),7],"The catch notice names the catch and its weight: "+game.message.text)

func check_dialogue_keeps_auto_fire(game) -> void:
 # A transmission mid-fight pauses automatic fire; it resumes afterwards.
 game.session.docked=false;game.close_page();await process_frame
 game.auto_fire=true;game.touch.automatic_weapons["guns"]=true
 game.show_dialogue([{"speaker":"Radio","text":"Contact."}],game.close_page)
 expect(not game.auto_fire,"Automatic fire holds while a transmission is open")
 game.close_page()
 expect(game.auto_fire and game.touch.automatic_weapons.has("guns"),"Automatic fire resumes when the transmission ends")
 game.show_pause();game.close_page()
 expect(game.auto_fire and game.touch.automatic_weapons.has("guns"),"Pause preserves automatic fire as in the original")
 game.show_ship_status();game.close_page()
 expect(not game.auto_fire and not game.touch.automatic_weapons.has("guns"),"Opening another menu stops automatic fire")

func check_radio_chain(game) -> void:
 # cq holds the water through a whole exchange: a line waiting on the one
 # just read opens at once, with no tick of the dive between the windows.
 game.session.docked=false;game.close_page();await process_frame
 var region=game.world.region
 var Timeline=preload("res://native/simulation/timeline.gd")
 var first=Timeline.new().configure({"text_id":1,"speaker":1,"kind":5,"values":[0]})
 var second=Timeline.new().configure({"text_id":2,"speaker":0,"kind":6,"values":[0]})
 var saved_timeline: Array=region.timeline
 region.timeline=[first,second];region.events=[];region.active_transmission=null
 region.update_radio();game.consume_events()
 expect(game.page=="dialogue" and region.active_transmission==first,"The first radio line opens")
 var elapsed: int=region.elapsed_ms;var position: Array=region.player.pose.origin.duplicate()
 game.column.find_child("DialogueNext",true,false).pressed.emit()
 expect(game.page=="dialogue" and region.active_transmission==second,"The chained reply opens in the same frame")
 await process_frame;await process_frame
 expect(game.page=="dialogue" and region.elapsed_ms==elapsed and region.player.pose.origin==position,"No simulation runs between chained radio lines")
 game.column.find_child("DialogueNext",true,false).pressed.emit()
 expect(game.page.is_empty() and region.active_transmission==null,"The exchange closes after its last line")
 region.timeline=saved_timeline;region.events=[]

func check_auto_fire_banks(game) -> void:
 # Auto fire works the guns and never the harpoon. With the original weapon
 # controls it works the selected bank, so the bank switch starts and stops
 # it; the reticle says it is on.
 game.session.docked=false;game.close_page();await process_frame
 var loadout=game.world.region.loadout;var kept:=[loadout.groups,loadout.selected]
 var Weapon=load("res://native/simulation/weapon.gd")
 var gun=Weapon.new();var hook=Weapon.new();hook.fishing=true
 loadout.groups=[[gun],[hook]];loadout.selected=1;game.auto_fire=true;game.original_weapons=false
 var input: Dictionary=game.flight_input()
 expect(game.auto_firing() and input.get("guns",false) and not input.get("fire",false) and not input.get("hook",false),"Auto fire works the guns with the harpoon bank selected")
 game.original_weapons=true
 input=game.flight_input()
 expect(not game.auto_firing() and not input.get("fire",false) and not input.get("guns",false),"With the original controls auto fire waits while the harpoon bank is selected")
 game.crosshair.set_auto(1);expect(game.crosshair.auto==1,"The reticle shows auto fire waiting on the harpoon bank")
 loadout.selected=0
 input=game.flight_input()
 expect(game.auto_firing() and input.get("fire",false),"With the original controls auto fire resumes on the gun bank")
 # A shot latched for the next tick belongs to the bank it was fired on, and
 # fire held through a switch waits for a fresh press.
 game.world.weapon_pending.fire=true;game.perform("bank")
 expect(loadout.selected==1 and not game.world.weapon_pending.has("fire"),"Switching banks drops a shot still waiting for the gun bank")
 game.auto_fire=false;game.weapon_presses.fire=true
 expect(not game.flight_input().get("fire",false),"Fire held through a bank switch does not fire the harpoon")
 game.flight_input();game.weapon_presses.fire=true
 expect(game.flight_input().get("fire",false),"A fresh press after the switch fires the selected bank")
 game.auto_fire=true;loadout.selected=0
 loadout.groups=[[hook]];loadout.selected=0;game.original_weapons=false
 expect(not game.auto_firing(),"Without guns auto fire has nothing to fire")
 game.auto_fire=false;game.original_weapons=false;loadout.groups=kept[0];loadout.selected=kept[1];game.crosshair.set_auto(0)

func check_catch_view(game) -> void:
 # cx lets a struggling catch go once it leaves the screen, not a cone
 # round the bow that reaches far past the edges of a wide view.
 game.session.docked=false;game.close_page();game.view.camera_mode=0;game.view._process(.04)
 var eye: Camera3D=game.camera
 var sim:=func(at: Vector3) -> Array: return [at.x/.01,-at.y/.01,-at.z/.01]
 var ahead:Vector3=eye.global_position-eye.global_basis.z*80
 expect(game.catch_in_view(sim.call(ahead)),"A catch in the middle of the view is in view")
 expect(not game.catch_in_view(sim.call(eye.global_position+eye.global_basis.z*80)),"A catch behind the camera is out of view")
 expect(not game.catch_in_view(sim.call(ahead+eye.global_basis.x*400)),"A catch off the side of the screen is out of view")
 game.watch_catches(game.world.region)
 expect(game.world.region.fishing.all(func(hook): return hook.visible_to_camera==Callable(game,"catch_in_view")),"In flight the drawn view decides whether a catch is kept")

func check_limit_arrow(game) -> void:
 # The arrow stays until the hull is back within its limits, and points
 # straight back towards them, whatever the camera is doing.
 game.session.docked=false;game.close_page();game.view.camera_mode=0;game.view._process(.04)
 var player=game.world.region.player;var depth:int=player.depth
 player.depth=player.stats.maximum_depth+20;game.view.place_limit_arrow(Vector3.ZERO)
 expect(game.view.limit_arrow.visible and game.view.limit_arrow.global_basis.z.normalized().y<-.99,"Just past the deepest limit the arrow shows and points up")
 player.depth=maxi(0,player.stats.minimum_depth-20);game.view.place_limit_arrow(Vector3.ZERO)
 expect(player.stats.minimum_depth<20 or (game.view.limit_arrow.visible and game.view.limit_arrow.global_basis.z.normalized().y>.99),"Just above the shallowest limit the arrow shows and points down")
 player.depth=(player.stats.minimum_depth+player.stats.maximum_depth)/2;game.view.place_limit_arrow(Vector3.ZERO)
 expect(not game.view.limit_arrow.visible,"Within the limits there is no arrow")
 player.depth=depth

func check_load_slots(game) -> void:
 # The station's System menu loads a save without going through the main
 # menu, which would write the autosave over first.
 game.session.docked=true
 game.save_game(false)
 var credits: int=game.store.read(game.save_path,game.content.data).credits
 game.show_system();await process_frame
 var load_button=game.column.find_children("*","Button",true,false).filter(func(b):return b.text==game.tr("Load game"))
 expect(load_button.size()==1,"The System menu offers Load game")
 game.show_load_slots();await process_frame
 var rows: Array=game.column.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("4."))
 expect(rows.size()==1 and not rows[0].disabled,"The autosave is listed and can be loaded")
 game.dock_back();expect(game.page=="system","Back from Load game returns to System")
 var saved_text := FileAccess.get_file_as_string(game.save_path)
 game.session.credits=credits+12345
 game.show_load_slots();await process_frame
 rows=game.column.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("4."))
 rows[0].pressed.emit();await process_frame
 expect(game.page=="confirm","Loading asks first")
 game.reload_game(game.save_path);await process_frame
 expect(game.session.credits==credits and FileAccess.get_file_as_string(game.save_path)==saved_text,"Loading restores the save and leaves the autosave unwritten")

func check_source_weapon_audio(game) -> void:
 var audio=load("res://native/presentation/dive_audio.gd").new();root.add_child(audio);audio.set_process(false);audio.configure(game.world,game.content.root)
 var loadout=game.world.region.loadout;var original: Array=loadout.groups
 var weapons: Array=[]
 for id in [0,3,6,9,12,15]:weapons.append(loadout.create(game.session.make_equipment(id),game.content.data))
 loadout.groups=[weapons];audio.collect_launches(game.world.region)
 for weapon in weapons:weapon.launch_serial+=1
 var cues: Array=audio.collect_launches(game.world.region)
 expect(cues.map(func(event):return event.kind)==["gun","beam","plasma","mass","torpedo","harpoon"],"Each weapon family has its own recorded launch feedback")
 expect(audio.collect_launches(game.world.region).is_empty(),"A held trigger or repeated audio update cannot replay an unfired shot")
 for kind in audio.LAUNCH_CUES:
  expect(audio.source_paths[kind]=="res://audio/weapons/"+kind+"-1.wav" and audio.sounds[kind].get_length()<=2.2,"The %s launch uses its bounded prepared sample bank"%kind)
  expect(audio.launch_sounds[kind].size()==3,"The %s variations are ready before combat"%kind)
 audio.play_cue("pressure",1,10000)
 var priority: int=audio.priority_until
 expect(audio.play_cue("gun",1,10001) and audio.priority_until==priority,"A gun remains audible under an alert without replacing its priority window")
 expect(not audio.play_cue("gun",1,10002),"A simultaneous gun volley is coalesced")
 expect(audio.play_cue("gun",1,10100),"A subsequent launched shot is heard during the alert")
 expect(audio.played_log[-2].variation==0 and audio.played_log[-1].variation==1,"Successful shots vary; a suppressed volley does not consume a variation")
 audio.set_enabled(false)
 expect(not audio.play_cue("beam",1,10200),"Disabling sound silences the added firing cues too")
 audio.set_enabled(true)
 var original_region_weapons: Array=game.world.region.weapons
 var other=loadout.create(game.session.make_equipment(0),game.content.data)
 game.world.region.weapons=[other];audio.collect_launches(game.world.region)
 var pose=load("res://native/simulation/ship_transform.gd").new()
 pose.origin=game.world.region.player.pose.origin.duplicate();pose.origin[0]+=10000
 other.launch(pose,40)
 # Several NPCs share a pool: a distant shot later in the same frame must
 # not mask a nearby launch, and hearing it uses the muzzle, not the bullet.
 pose.origin[0]+=50000;other.launch(pose,40)
 var nearby: Array=audio.collect_launches(game.world.region)
 expect(nearby.size()==1 and nearby[0].kind=="gun" and nearby[0].gain>0 and nearby[0].gain<.65,"Nearby NPC fire is audible with distance attenuation even in a shared pool")
 other.launch(pose,40)
 expect(audio.collect_launches(game.world.region).is_empty(),"Distant weapon fire stays silent and cannot replay on approach")
 game.world.region.weapons=original_region_weapons
 var now:=0
 for pair in [["harpoon_hit","harpoon_hit.amr.wav"],["tow","traktor.amr.wav"],["explosion","explosion.amr.wav"],["creature_death","tiertot.amr.wav"]]:
  now+=5000;expect(audio.play_cue(pair[0],1,now),"Original %s cue remains playable"%pair[0])
  expect(audio.played_log.back().source.get_file()==pair[1],"The %s event uses its own imported cue"%pair[0])
 expect(not audio.play_cue("impact",1,now+5000),"A generic hit does not substitute a made-up sound for an original cue")
 loadout.groups=original;audio.queue_free()

func check_music_transitions(game) -> void:
 var music := MusicProbe.new();root.add_child(music);music.set_process(false)
 music.world=game.world
 for i in 300:music._process(1.0/60)
 expect(music.transitions.is_empty(),"Steady flight never recreates the browser music source")
 music.set_context("autopilot",false)
 for i in 300:music._process(1.0/60)
 expect(music.transitions==[true],"An open menu pauses music once, not once per frame")
 music.set_context("",false)
 for i in 300:music._process(1.0/60)
 expect(music.transitions==[true,false],"Closing a menu resumes music exactly once")
 music.music_gain=0;music._process(0);music._process(0)
 music.set_context("failure",false);music.music_gain=.65;music._process(0)
 expect(music.transitions==[true,false,true],"Mute and failure keep one paused source")
 music.set_context("dialogue",false);music._process(0);music._process(0)
 expect(music.transitions==[true,false,true,false],"Dialogue resumes the same music bed once")
 music.set_enabled(false);music.set_enabled(true);music.set_context("autopilot",false);music._process(0)
 expect(music.music_paused and music.transitions[-1],"Re-enabled music respects the current menu")
 var intro := AudioStreamWAV.new();var station := AudioStreamWAV.new()
 music.music_tracks={"intro":intro,"station":station}
 music.read_title_track({})
 expect(music.title_track()=="station","Imports without a music table keep the 1.0.8 title track")
 music.read_title_track({"music":["intro.mid","station.mid"]})
 expect(music.title_track()=="intro" and music.title_choice_text()=="Auto · Intro","Auto follows a 1.0.3 JAR's intro track")
 music.title_choice=2
 expect(music.title_track()=="station","The player can choose the station track")
 music.title_choice=1;music.read_title_track({"music":["station.mid","station.mid"]})
 expect(music.title_track()=="intro","The player can choose the intro track on a 1.0.8 JAR")
 music.music_tracks.erase("intro")
 expect(music.title_track()=="station","A missing intro track falls back to station")
 music.set_context("title",true);music._process(0)
 expect(music.stream==station,"The title screen plays the title track, not silence")
 music.queue_free()

func check_oblique_portals(game) -> void:
 game.set_process(false);game.view.set_process(false);game.close_page();game.session.docked=false
 while game.session.campaign.chapter<48:game.session.campaign.next_chapter(game.session.counters)
 game.session.campaign.primary.kind=-1
 for side in [1,-1]:
  game.world.enter_region(0);game.view.rebuild()
  for actor in game.world.region.enemies+game.world.region.friends:actor.health.hull=0;actor.health.enabled=false
  game.world.region.events=[];game.world.region.active_transmission=null
  var frame: Transform3D=game.view.gate_nodes[0].global_transform
  var point: Vector3=frame*Vector3(70,10,side*90)
  game.world.region.player.pose.origin=[roundi(point.x*100),roundi(-point.y*100),roundi(-point.z*100)]
  game.world.departure_gate=0;game.world.update_gates(1000)
  for station in game.session.stations:
   if station.id!=0 and game.world.stream_denial(station.id).is_empty():game.stream_selection=station.id;break
  var before: int=game.session.station_id
  # Opening and cancelling the chart pauses flight without changing thrust.
  game.world.region.player.set_throttle(75)
  game.show_stream_menu()
  expect(game.world.region.player.throttle_target==75,"The paused chart preserves the throttle setting")
  game.close_page()
  expect(game.world.region.player.throttle_target==75,"Backing out of STREAM retains manual thrust")
  game.world.region.player.set_throttle(0);game.show_stream_menu();game.close_page()
  expect(game.world.region.player.throttle_target==0,"Backing out at zero thrust does not apply the transit speed floor")
  game.world.region.player.set_throttle(75);game.show_stream_menu()
  game.begin_stream_transit()
  expect(game.page=="confirm" and game.session.station_id==before,"Initiating transit asks first, from side %d"%side)
  if named_button(game,"Cancel")!=null:named_button(game,"Cancel").pressed.emit()
  expect(game.page=="stream" and game.world.region.player.throttle_target==75,"Cancelling the travel question retains thrust on the chart")
  game.begin_stream_transit()
  if named_button(game,"Travel")!=null:named_button(game,"Travel").pressed.emit()
  # Confirming a destination is the crossing. Nothing is flown into the
  # aperture, so the far side has to be there before another frame is drawn.
  expect(game.session.station_id!=before,"Confirming a destination crosses at once, from side %d"%side)
  expect(game.page.is_empty(),"The chart closes onto the far side rather than waiting for a run-up")
  expect(game.view.transit_progress>=0,"Coming out of the far gate is framed from outside")
  expect(game.view.transit_emerging,"The shot sits at the far aperture the submarine is leaving")
  # Thrown clear of the aperture, not drifting out of it.
  expect(game.world.region.player.speed_factor>4.0,"The submarine leaves the aperture faster than it flies")
  var exit: Transform3D=game.view.gate_nodes[game.world.region.gate_index(1)].global_transform
  expect(exit.origin.distance_to(game.world.region.player.pose.godot_transform().origin)<60,"STREAM emerges at the visible exit aperture")
  # Every region lies on one side of its gate. Entering from either side has to
  # put the submarine down on that side, heading into the region, or it arrives
  # facing open water with the gate between it and everything else.
  var arrived: Transform3D=game.world.region.player.pose.godot_transform()
  var local: Vector3=exit.affine_inverse()*arrived.origin
  var station: Array=game.world.region.station.parts
  var station_local: Vector3=exit.affine_inverse()*Vector3(station[0].origin[0]/100.0,-station[0].origin[1]/100.0,-station[0].origin[2]/100.0)
  var heading: Vector3=exit.basis.inverse()*(-arrived.basis.z)
  expect(signf(station_local.z)==signf(heading.z),"The submarine emerges heading into the region rather than away from it")
  expect(absf(local.z)<40,"The submarine emerges at the aperture, not somewhere beyond it")
  # The crossing is an animation, not a cut: the submarine is clipped against the
  # gate plane on the way in and against the exit plane on the way out, and stays
  # clipped until it has cleared. Anything painted over the view hides all of it.
  expect(game.view.player_model.portal_enabled and game.stream_exit_active,"The submarine emerges clipped against the exit aperture rather than appearing whole")
  var covering: Array=game.ui.get_children().filter(func(node):return node.get_script()==preload("res://native/presentation/travel_fade.gd"))
  expect(covering.is_empty(),"Nothing is painted over the gate transition")
  if side==1:
   var old_fire: int=game.key_bindings.fire;game.key_bindings.fire=KEY_F6
   var fire:=InputEventKey.new();fire.pressed=true;fire.keycode=KEY_F6;fire.physical_keycode=KEY_F6
   game._input(fire)
   expect(game.view.transit_progress<0 and not game.view.transit_emerging,"The rebound Fire key immediately skips the STREAM exit camera")
   expect(game.world.region.player.throttle_target==75 and is_equal_approx(game.world.region.player.speed_factor,2.0),"Skipping STREAM restores the pre-transit thrust and speed multiplier")
   expect(game.weapon_presses.is_empty() and game.world.weapon_pending.is_empty() and game.suppress_fire_until_release,"The skip press does not also fire a weapon")
   game.key_bindings.fire=old_fire;game.suppress_fire_until_release=false
   game.view.begin_transit(exit,-1.0);game.view.transit_emerging=true
   var trigger:=InputEventJoypadMotion.new();trigger.device=0;trigger.axis=JOY_AXIS_TRIGGER_RIGHT;trigger.axis_value=.3
   game._input(trigger)
   expect(game.view.transit_progress<0 and not game.flight_input().guns,"A light trigger squeeze skips at the weapon firing threshold without shooting")
   trigger.axis_value=0;game._input(trigger);game.controller.reset()
   continue
  # Flying clear of the far gate hands the camera back; it must not hold.
  var exit_ticks:=0
  for i in 400:
   game.world.advance(.04);game.advance_transit_view(.04);exit_ticks+=1
   if game.view.transit_progress<0:break
  expect(game.view.transit_progress<0,"The shot hands the camera back once the submarine is clear")
  var exit_seconds := exit_ticks*.04
  expect(absf(exit_seconds-game.TRANSIT_EXIT_SECONDS)<.5,"The far side runs for its stated length, not a distance the submarine happens to cover")
  # The launch is a temporary multiplier. Leaving it on would make the rest of
  # the expedition fly at gate speed.
  expect(is_equal_approx(game.world.region.player.speed_factor,2.0),"Ordinary speed is handed back when the shot ends")
  expect(game.world.region.player.throttle_target==75,"The speed being flown before the chart is what the far side hands back")

func check_dock_notices(game) -> void:
 # Docking with a backlog of flight messages left the prompt that refused the
 # docking on screen, telling the player to approach a station they are inside,
 # and put anything the station had to say seven seconds a message behind it.
 game.close_page();game.session.docked=false
 game.world.enter_region(0);game.view.rebuild()
 game.world.region.events=[];game.world.region.active_transmission=null
 var berth: Array=[]
 for candidate in [[0,14999,0],[0,-14999,0],[14999,0,0],[-14999,0,0],[0,0,14999],[0,0,-14999]]:
  if game.world.region.station.can_dock(candidate): berth=candidate;break
 expect(not berth.is_empty(),"There is a point off the hull the submarine can dock from")
 game.world.region.player.pose.origin=berth.duplicate()
 expect(not game.world.at_gate(0),"The berth is not a gate")
 game.clear_notices()
 var contacts: Array=game.station_contacts()
 var station: Dictionary=contacts.filter(func(entry):return entry.key=="station")[0]
 expect(station.distance_position==Vector3.ZERO and station.position!=station.distance_position,"Station range uses the station origin while its label stays above the roof")
 # Autopilot docks at the berth the departure shot leaves from, arriving
 # along the door's line, not at whichever edge of the docking box it meets.
 game.view.update_berth()
 expect(game.world.berth!=null and game.world.berth_lead!=null,"The berth outside the hangar door is known once the station is drawn")
 if game.world.berth!=null:
  game.world.route_to(game.session.station_id)
  expect(game.world.local_target==game.world.berth,"Autopilot to dock heads for the berth")
  var held: Array=game.world.region.player.pose.origin.duplicate()
  game.world.region.player.pose.origin=game.world.berth.duplicate()
  expect(game.world.at_berth() and game.world.in_docking_area(),"The berth counts as the docking area")
  game.world.region.player.pose.origin=held;game.world.cancel_autopilot()
 game.notice("Approach the station's docking area.")
 game.notice("Route blocked by a station within safe depth")
 expect(game.notice_history.size()==1 and game.message.text=="Route blocked by a station within safe depth","Messages at sea show the latest answer with the previous one below it")
 game.perform("dock")
 await process_frame
 # br.a: the dock key asks "Dock to #?" (272) and waits on the answer.
 expect(game.page=="confirm" and not game.session.docked and game.column.find_children("*","Label",true,false).any(func(node):return node.text==game.session.text(272,game.session.stations[game.session.station_id].name)),"Pressing dock asks Dock to the station first")
 if named_button(game,game.session.text(45))!=null:named_button(game,game.session.text(45)).pressed.emit()
 await process_frame
 expect(game.session.docked,"Pressing dock at the berth docks")
 expect(game.notice_history.is_empty(),"Docking drops the previous flight messages")
 expect(not game.message.text.begins_with("Approach the station"),"A refused docking does not stay on screen while docked")
 # Docked, each answer replaces the last rather than waiting its turn: saving
 # must not report itself seven seconds after the key was pressed.
 game.notice("Berth secured")
 game.notice("Saved")
 expect(game.message.text=="Saved" and game.notice_history.is_empty(),"A message while docked answers the press that caused it")
 game.session.docked=false;game.clear_notices();game.close_page()
 game.world.enter_region(0);game.view.rebuild()
 game.world.region.events=[];game.world.region.active_transmission=null
 game.world.region.player.pose.origin=berth.duplicate()
 expect(game.world.route_to(game.session.station_id),"Station autopilot engages from the docking approach")
 var flight=game.world.region
 game.view.combat.hook_heads.multimesh.visible_instance_count=1
 var arrival_time: int=flight.elapsed_ms
 game._process(.25);await process_frame
 expect(game.session.docked and not game.world.autopilot,"Autopilot reaches the berth and disengages")
 expect(flight.elapsed_ms-arrival_time==game.world.STEP_MS,"The simulator stops advancing in the frame where autopilot docks")
 # View processing is disabled for this fixture.
 game.view.view_frame(.016)
 expect(game.world.region!=flight and game.view.revision==game.world.revision,"The station view replaces the flight on docking")
 expect(game.view.combat.hook_heads.multimesh.visible_instance_count==0,"Docking clears the last visible hook")
 # Medals won on the way in are announced first, one page each (ch.e), and
 # M.A.I.'s dock remarks after them.
 var announced := 0
 while game.page in ["medal","dialogue"] and announced<30:
  if game.page=="medal":expect(game.column.find_children("*","TextureRect",true,false).any(func(icon):return icon.texture!=null),"A new medal is shown with its sprite")
  game.dock_back();announced+=1
 expect(game.page=="station" and game.overlay.visible and game.column.find_children("*","Button",true,false).any(func(button):return button.text=="DEPART"),"Autopilot docking opens the station services instead of leaving only the exterior view")
 game.session.docked=false;game.clear_notices();game.close_page()

func check_flight_notices(game) -> void:
 var original_touch_mode: int=game.touch.mode
 game.close_page();game.session.docked=false;game.gameplay_hints=false;game.clear_notices()
 var messages := ["First arrival","Second arrival","Third arrival","Fourth arrival"]
 for text in messages:game.notice(text)
 expect(game.message.text==messages.back() and game.notice_history.size()==2,"A burst shows its newest message immediately and keeps a bounded stack")
 expect(game.notice_history[0].label.text==messages[2] and game.notice_history[1].label.text==messages[1],"Recent flight notices cascade in arrival order")
 expect(is_zero_approx(game.message.modulate.a),"A flight notice starts transparent")
 game.update_notices(.5)
 expect(is_equal_approx(game.message.modulate.a,.25),"Flight notices fade in over two seconds")
 for entry in game.notice_history:
  expect(entry.label.visible and entry.label.modulate.a<game.message.modulate.a,"Earlier notices remain visible with lower opacity")
 game.notice(messages.back())
 expect(game.notice_history.size()==2,"Repeating the current notice does not grow the stack")
 var remaining: float=game.notification_time
 game.notice(messages[2])
 expect(game.message.text==messages.back() and game.notice_history.size()==2 and game.notice_history[0].label.text==messages[2] and game.notification_time==remaining,"Repeating an earlier notice preserves message order and fade timing")
 game.update_notices(1.5)
 expect(is_equal_approx(game.message.modulate.a,1.0),"Flight notices reach full opacity after two seconds")
 var opacity: float=game.notice_history[0].label.modulate.a
 game.update_notices(.5)
 expect(game.notice_history[0].label.modulate.a<opacity,"Older messages fade with elapsed time")
 game.update_notices(1.0)
 expect(game.message.modulate.a>0 and game.message.modulate.a<1,"The latest message fades near the end of its lifetime")
 game.update_notices(.7)
 expect(game.message.text.is_empty() and not game.message.visible,"The stack empties without replaying expired messages")
 game.notice("Older warning");game.update_notices(1.25);game.notice("Latest warning");game.update_notices(2.8)
 expect(game.notice_history.is_empty() and game.message.visible,"A later notice keeps its own fade when an older one expires")
 game.clear_notices()
 game.flight_messages=false;game.notice("Entered Test station")
 expect(game.message.text.is_empty(),"The flight-message preference still hides routine arrivals")
 game.notice("Route blocked by a station within safe depth")
 expect(not game.message.text.is_empty(),"Warnings remain visible with routine messages off")
 game.flight_messages=true;game.clear_notices()
 game.notice("Long arrival message that needs to wrap without covering another notice or the docking prompt, even when the window is held upright.")
 game.notice("Short warning")
 for dimensions in [Vector2i(800,600),Vector2i(589,1280),Vector2i(1280,720)]:
  root.size=dimensions;game.touch.mode=1 if dimensions.x<dimensions.y else 2
  game.update_render_resolution();await process_frame;await process_frame;game.layout()
  var current: Rect2=game.message.get_global_rect()
  var older: Rect2=game.notice_history[0].label.get_global_rect()
  expect(game.ui.get_global_rect().encloses(current) and game.ui.get_global_rect().encloses(older),"Wrapped notice stack stays on screen at %s"%dimensions)
  expect(not current.intersects(older) and older.end.y<=game.dock_prompt.global_position.y,"Wrapped notices leave the next notice and dock prompt clear at %s"%dimensions)
  if dimensions.x<dimensions.y:
   var objective: Rect2=game.objective_label.get_global_rect()
   objective.size.y=minf(game.objective_label.size.y,game.objective_label.get_content_height())*game.objective_label.scale.y
   expect(not current.intersects(objective) and not older.intersects(objective),"Portrait notices leave the objective text clear")
   var depth: Rect2=game.instruments.gauge_rect()
   expect(game.message.position.x+game.message.size.x<depth.position.x-40,"Portrait notices keep the depth column and its numbers clear")
 game.clear_notices();game.notice("Time · 2×");game.notice("Manual control");game.notice("Time · 1×")
 expect(game.notice_history.size()==1 and game.notice_history[0].label.text=="Manual control","Time changes replace their stale entry in the stack")
 game.clear_notices();game.notice("Before pause");game.notice("After arrival");game.show_pause()
 expect(game.notice_history.is_empty(),"A menu clears the old flight stack")
 game.touch.mode=original_touch_mode;game.close_page();game.clear_notices();root.size=Vector2i(1280,720);await process_frame

func check_dialogue_history(game) -> void:
 var completed: Array=[]
 var entries := [{"speaker":game.session.name,"text":"First line"},{"speaker":"Test","text":"Second line"},{"speaker":"Test","text":"Last line"}]
 game.show_dialogue(entries,func():completed.append(true);game.close_page())
 await process_frame;await process_frame
 expect(game.column.find_child("DialoguePrevious",true,false).disabled,"The first dialogue line cannot go back")
 for i in 2:
  game.column.find_child("DialogueNext",true,false).pressed.emit();await process_frame;await process_frame
 expect(game.line_index==2 and completed.is_empty(),"Reading to the last line leaves completion pending")
 for i in 2:
  game.column.find_child("DialoguePrevious",true,false).pressed.emit();await process_frame;await process_frame
 expect(game.line_index==0 and completed.is_empty(),"Back rereads earlier dialogue without completing its event")
 expect(game.column.find_children("*","RichTextLabel",true,false)[0].get_parsed_text()=="First line","Back restores the earlier text")
 expect(game.column.find_child("DialoguePrevious",true,false).disabled,"Returning to the first line disables Back again")
 for i in 3:
  game.column.find_child("DialogueNext",true,false).pressed.emit();await process_frame;await process_frame
 expect(completed.size()==1 and game.page.is_empty(),"Continuing past the last line completes the event exactly once after rereading")

func check_profile_portrait(game) -> void:
 var original_face: Array=game.session.face_layers.duplicate()
 for dimensions in [Vector2i(589,1280),Vector2i(1280,720)]:
  root.size=dimensions;await process_frame;await process_frame
  for medals in [false,true]:
   game.show_profile(medals);await process_frame;await process_frame
   var portrait: TextureRect=game.column.find_child("PilotPortrait",true,false)
   expect(portrait!=null and portrait.texture==game.imported_art.portrait(game.session.face_layers),"Profile and medals show the expedition's own pilot portrait")
   if portrait!=null:expect(game.overlay.get_global_rect().encloses(portrait.get_global_rect()),"Pilot portrait fits the profile at %s"%dimensions)
 game.session.face_layers=[85,65,75,16,43,-1];game.show_profile();await process_frame;await process_frame
 expect(game.column.find_child("PilotPortrait",true,false).texture==game.imported_art.portrait(game.session.face_layers),"The profile follows the saved pilot's face layers")
 game.session.face_layers=original_face;game.close_page();root.size=Vector2i(1280,720);await process_frame

func check_wheel_throttle(game) -> void:
 var processing: bool=game.is_processing();game.set_process(false)
 game.touch.mode=2;game.session.docked=false;game.close_page();game.world.region.events=[];game.world.region.active_transmission=null;game.world.region.pending_mission=null
 var player=game.world.region.player
 var wheel:=InputEventMouseButton.new();wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.pressed=true
 player.set_throttle(50)
 expect(not game.mouse_wheel_throttle,"Mouse-wheel throttle starts disabled")
 game._unhandled_input(wheel)
 expect(player.throttle_target==50,"Wheel input has no flight effect until enabled")
 var stop:=InputEventKey.new();stop.physical_keycode=game.key_bindings.throttle_down;stop.keycode=stop.physical_keycode;stop.pressed=true
 player.throttle=50;game._unhandled_input(stop)
 expect(player.throttle_target==25 and player.throttle==50,"With wheel throttle off, pressing S lowers its target by one quarter without stopping immediately")
 player.set_throttle(50)
 game.show_settings("steering");await process_frame;await process_frame
 var row := panel_button(game.settings_panel,"Mouse wheel throttle")
 expect(row!=null and row.get_node("Value").text=="Off","Steering offers the optional mouse-wheel throttle switch")
 row.pressed.emit();await process_frame;await process_frame
 expect(game.mouse_wheel_throttle,"The wheel option applies immediately")
 game.save_settings();game.mouse_wheel_throttle=false;game.read_settings()
 expect(game.mouse_wheel_throttle,"Wheel throttle persists between settings loads")
 game._unhandled_input(wheel)
 expect(player.throttle_target==50,"Scrolling settings cannot move the submarine")
 game.show_settings("bindings");await process_frame;await process_frame
 expect(panel_button(game.settings_panel,"Stop")!=null,"Wheel throttle labels the saved throttle-down key as Stop")
 game.show_settings("reference");await process_frame;await process_frame
 expect(game.settings_panel.column.find_children("*","Label",true,false).any(func(label):return label.text.contains("S stop")),"The enabled control reference describes S as a stop")
 game.close_page();game._unhandled_input(wheel)
 expect(player.throttle_target==75,"Wheel up increases speed by one quarter")
 game._unhandled_input(wheel);game._unhandled_input(wheel)
 expect(player.throttle_target==100,"Wheel throttle stops at full speed")
 wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
 for i in 5:game._unhandled_input(wheel)
 expect(player.throttle_target==0,"Wheel down reaches a stop without reversing")
 wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.factor=.25
 for i in 3:game._unhandled_input(wheel)
 expect(player.throttle_target==0,"High-resolution wheel fractions wait for a full notch")
 game._unhandled_input(wheel)
 expect(player.throttle_target==25,"High-resolution wheel fractions accumulate into a throttle step")
 wheel.factor=1;game.world.fly_to([100000,0,0]);game._unhandled_input(wheel)
 expect(not game.world.autopilot and game.world.speed==1,"Using wheel throttle takes manual control from autopilot")
 game.session.docked=true;var previous: int=player.throttle_target;game._unhandled_input(wheel)
 expect(player.throttle_target==previous,"Docked wheel input leaves flight throttle alone")
 game.session.docked=false;game.world.fly_to([100000,0,0]);player.throttle=100;player.boost_active=true;player.speed_factor=3
 game._unhandled_input(stop)
 expect(player.throttle_target==0 and player.throttle==0 and player.stopped and not player.boost_active and not game.world.autopilot,"The stop key halts immediately, including boost and autopilot")
 Input.parse_input_event(stop);await process_frame
 player.set_throttle(50);player.throttle=50
 var held: Dictionary=game.flight_input()
 expect(held.throttle==0 and not held.boost and player.throttle_target==0 and player.throttle==0,"Holding S keeps an immediate stop with wheel throttle enabled")
 var release:=stop.duplicate();release.pressed=false;Input.parse_input_event(release);await process_frame
 var origin: Array=player.pose.origin.duplicate();player.collision_groups=[];player.advance(40)
 expect(player.pose.origin==origin,"The next simulation tick has no forward drift after stopping")
 var accelerate:=InputEventKey.new();accelerate.physical_keycode=game.key_bindings.throttle_up;accelerate.keycode=accelerate.physical_keycode;accelerate.pressed=true
 game._unhandled_input(accelerate)
 expect(player.throttle_target==25,"The acceleration key resumes from a full stop")
 var old_key: int=game.key_bindings.throttle_down;game.key_bindings.throttle_down=KEY_Z
 game._unhandled_input(stop)
 expect(player.throttle_target==25,"Rebinding Stop removes the action from its old key")
 stop.physical_keycode=KEY_Z;stop.keycode=KEY_Z;game._unhandled_input(stop)
 expect(player.throttle_target==0,"Stop follows its rebound key")
 game.key_bindings.throttle_down=old_key
 game.show_settings("steering");await process_frame;await process_frame
 panel_button(game.settings_panel,"Mouse wheel throttle").pressed.emit();await process_frame
 expect(not game.mouse_wheel_throttle,"The same option disables wheel throttle")
 game.show_settings("bindings");await process_frame;await process_frame
 expect(panel_button(game.settings_panel,"Throttle down")!=null and panel_button(game.settings_panel,"Stop")==null,"Disabling wheel throttle restores the throttle-down binding label")
 game.show_settings("reference");await process_frame;await process_frame
 expect(game.settings_panel.column.find_children("*","Label",true,false).any(func(label):return label.text.contains("W/S throttle")),"The disabled control reference describes graduated throttle")
 game.close_page();game._unhandled_input(wheel)
 expect(player.throttle_target==0,"Disabling wheel throttle restores inert wheel input")
 stop.physical_keycode=old_key;stop.keycode=old_key;player.set_throttle(75);player.throttle=75
 Input.parse_input_event(stop);await process_frame
 held=game.flight_input()
 expect(held.throttle==-1 and player.throttle_target==50 and player.throttle==75,"Holding S restores graduated throttle-down input when wheel throttle is disabled")
 player.adjust_throttle(held.throttle,240);player.adjust_throttle(held.throttle,240)
 expect(player.throttle_target==0 and player.throttle==75,"Held throttle-down reaches zero target while retaining gradual deceleration")
 release=stop.duplicate();release.pressed=false;Input.parse_input_event(release);await process_frame
 game.touch.mode=0;game.clear_notices();game.set_process(processing)

func check_bridge_glass(cockpit,model) -> void:
 var lib=preload("res://scripts/model_library.gd")
 var id: int=cockpit.hull_id
 var title: String=cockpit.hull_name
 var actual:=PackedVector3Array()
 var solid:=PackedVector3Array()
 for child in cockpit.get_children():
  if child is MeshInstance3D and child.material_override==cockpit.canopy:
   actual=child.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
  if child is MeshInstance3D and child.material_override==cockpit.finish:
   solid=child.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 expect(not actual.is_empty() and not solid.is_empty(),title+" builds the canopy and frame")
 var bones: Array=[]
 for i in model.source.bones.size():
  for j in int(model.source.bones[i].vertices):bones.append(i)
 # Check the clipped panes on the original exterior planes, with the
 # correct bone per face. Large, dark front panes can exceed the light mask.
 var hull:=PackedVector3Array()
 for poly in model.source.polygons:
  var frame: Transform3D=lib.matrix(model.current_bones[bones[poly.indices[0]]])
  for index in poly.indices:hull.append(frame*lib.point(model.source.vertices,int(index)*3))
 for i in range(0,actual.size(),3):
  var center: Vector3=(actual[i]+actual[i+1]+actual[i+2])/3.
  var point: Vector3=cockpit.Layout.EYES[id]+center*cockpit.Layout.FIT[id]
  var found:=false
  for j in range(0,hull.size(),3):
   var a:=hull[j];var b:=hull[j+1];var c:=hull[j+2]
   var normal: Vector3=(b-a).cross(c-a).normalized()
   if absf(normal.dot(point-a))>.001:continue
   if Geometry3D.segment_intersects_triangle(point+normal*.002,point-normal*.002,a,b,c)!=null:
    found=true;break
  expect(found,title+" interior pane lies on its exterior triangle")
 if id==0:expect(actual.size()==30,"Ino retains all ten exterior glass triangles")
 for ray in [Vector3(.003,.002,-1),Vector3(-.34,.04,-1),Vector3(.34,.04,-1),Vector3(.01,-.11,-1),Vector3(-.02,.21,-1)]:
  var clear:=false
  for i in range(0,actual.size(),3):
   if Geometry3D.ray_intersects_triangle(Vector3.ZERO,ray,actual[i],actual[i+1],actual[i+2])!=null:
    clear=true;break
  expect(clear,title+" forward viewing cone reaches glass "+str(ray))
 var blocked:=false
 for i in range(0,solid.size(),3):
  if Geometry3D.ray_intersects_triangle(Vector3.ZERO,Vector3.FORWARD,solid[i],solid[i+1],solid[i+2])!=null:
   blocked=true;break
 expect(not blocked,title+" has an unobstructed view through the reticle")

func check_free_look(game) -> void:
 # Alt or Ctrl with the mouse swings the chase camera round the hull instead
 # of steering, hides the reticle, and lets go when the key is released.
 game.close_page();game.session.docked=false;game.view.camera_mode=0
 game.view.look_offset=Vector2.ZERO;game.view.look_held=false;game.view._process(.04)
 var hull:Transform3D=game.view.player_model.global_transform
 var behind:Vector3=hull.affine_inverse()*game.view.camera.global_position
 expect(behind.z>0 and absf(behind.x)<1,"The chase camera starts behind the hull")
 # j.a: the reticle marks the hull's line of fire 204.8 m ahead, and shots
 # converge on whatever lies under it.
 var pose:Transform3D=game.world.render_pose(game.world.region.player)
 var mark:Vector3=game.view.reticle_point()
 expect(absf((mark-pose.origin).dot(-pose.basis.z.normalized())-204.8)<.01 and (mark-pose.origin).cross(-pose.basis.z).length()<.01,"The reticle sits on the hull's line of fire")
 game.view.jolt_strength=0;game.view._process(0);game.layout()
 var centre:Vector2=root.get_visible_rect().get_center()
 var original_id: int=game.session.ship.id
 game.perform("cockpit")
 for id in game.content.data.tables.ships.size():
  game.session.ship.id=id
  game.update_cockpit(.04);game.view._process(.04)
  var title: String=game.content.ship_name(id)
  expect(game.view.in_cockpit() and game.cockpit.visible and not game.view.player_model.visible,title+" interior replaces the exterior in flight")
  var exterior=game.view.model(id)
  check_bridge_glass(game.cockpit,exterior)
  expect(game.cockpit.mai_face!=null and game.cockpit.mai_face==game.imported_art.portrait([-1]),title+" displays the imported M.A.I. portrait")
  exterior.free()
  expect(game.cockpit.hull_id==id and game.cockpit.hull_name==title.to_upper(),title+" selects its own bridge")
  expect(game.cockpit.get_world_3d()==game.camera.get_world_3d() and game.camera.global_position.distance_to(game.cockpit.global_position)<.01,title+" pilot and cockpit share the ocean scene")
  expect(game.camera.unproject_position(mark).distance_to(centre)<.1,title+" looks through the forward reticle")
  game.update_markers()
  expect(game.marker_layer.get_parent()==game.contact_canvas and game.cockpit.projector.visible,title+" projects markers behind the window frame")
  var pane:=Rect2(Vector2.ZERO,Vector2(game.contact_canvas.size))
  for marker in game.markers:
   if marker.visible:
    var area:=Rect2(game.contact_canvas.canvas_transform*marker.position,marker.size*marker.scale)
    expect(pane.encloses(area),title+" keeps the entire contact label on the glass")
 game.session.ship.id=original_id
 game.update_cockpit(.04);game.view._process(.04)
 var region=game.world.region
 var hooks: Array=region.fishing
 var feedback: int=game.fishing_feedback
 var hook=load("res://native/simulation/fishing.gd").new()
 hook.target=load("res://native/simulation/creature.gd").new()
 hook.target.struggle_total=5000;hook.target.struggle_remaining=3000;hook.hooked=true
 region.fishing=[hook];game.fishing_feedback=game.SettingsMenu.FishingFeedback.BOTH
 game.update_catch_feedback(region,true);game.update_catch_counter();game.update_cockpit(.1)
 expect(not game.struggle.visible and not game.catch_counter.visible and "%" in game.cockpit.data.bank,"Cockpit shows catch progress on the CRT without overlaying the line or countdown")
 region.fishing=hooks;game.fishing_feedback=feedback;game.update_catch_feedback(region,false)
 var cabin: Transform3D=game.cockpit.global_transform
 game.view.look_held=true;game.view.turn_look(Vector2(PI/2,0));game.view._process(.04)
 expect(game.cockpit.global_transform.is_equal_approx(cabin) and -game.camera.global_basis.z.dot(cabin.basis.x)>.99,"Look right turns the head independently of the cabin")
 game.view.look_held=false;game.perform("camera");game.update_cockpit(.04);game.view._process(.04)
 expect(game.marker_layer.get_parent()==game.ui and game.crosshair.get_parent()==game.ui,"Chase returns navigation to the HUD")
 expect(game.view.camera_mode==0 and not game.cockpit.visible and game.view.player_model.visible and is_equal_approx(game.camera.near,.5),"Chase restores the exterior and original near plane")
 expect(game.view.camera.unproject_position(mark).distance_to(centre)<.1,"The chase camera centres the hull's firing point")
 expect(game.crosshair.get_global_rect().get_center().distance_to(centre)<1,"The reticle is centred in the viewport")
 var aim=game.view.aim_point()
 var eye:Vector3=game.view.camera.global_position
 # With nothing under it each launcher fires along the hull, as the original did.
 expect(aim==null or (aim is Array and (Vector3(aim[0],-aim[1],-aim[2])*.01-eye).normalized().dot((mark-eye).normalized())>.9999),"Shots converge on what is under the reticle, else fly along the hull")
 game.view.look_held=true;game.view.turn_look(Vector2(PI/2,0));game.view._process(.04)
 var beside:Vector3=hull.affine_inverse()*game.view.camera.global_position
 expect(beside.x>10 and absf(beside.z)<10,"Mouse right swings the camera round to the hull's starboard side")
 expect(game.view.aim_point()==null,"Weapons fire straight ahead while looking around")
 game.view.turn_look(Vector2(0,-9));expect(game.view.look_offset.y>=-1.26,"The look pitch stops short of the pole")
 game.view.look_offset=Vector2(PI/2,0);game.view.look_held=false
 for i in 40:game.view._process(.05)
 var back:Vector3=hull.affine_inverse()*game.view.camera.global_position
 expect(not game.view.looking_around() and back.z>0 and absf(back.x)<1,"The camera eases back behind the hull once the key is released")

func check_gate_effects(game) -> void:
 # The gate model carries the original's own additive effects: the flare in the
 # aperture and the trails that stream off the arms as they swing out. They were
 # discarded for years by a rule written to hide the glow meshes on submarine
 # hulls, whose id range ran past the hulls and took the gate with it.
 game.world.enter_region(0);game.view.rebuild()
 var gate=game.view.gate_nodes[0]
 expect(int(gate.record.id)>=12,"The S.T.R.E.A.M. gate is not a submarine hull")
 game.view._process(.04)
 var mesh: MeshInstance3D=null
 var pending: Array[Node]=[gate]
 while not pending.is_empty():
  var part: Node=pending.pop_front()
  if part is MeshInstance3D and part.mesh!=null and part.material_override==null: mesh=part;break
  pending.append_array(part.get_children())
 expect(mesh!=null,"The gate figure is built from imported geometry")
 var additive:=0
 for i in mesh.mesh.get_surface_count():
  var applied=mesh.get_active_material(i)
  if applied is ShaderMaterial and applied.shader!=null and applied.shader.code.contains("blend_add"):
   additive+=1
   expect(bool(applied.get_shader_parameter("source_glow_visible")),"The gate's own effects are drawn rather than discarded as hull glow")
 expect(additive>0,"The gate model has additive effect geometry to draw")
 # Toned to the rest of the game's effects they are invisible, which is what
 # kept them unnoticed. The gate is the one place they are the point.
 gate.effect_boost=game.view.GATE_EFFECT_BOOST;gate.refresh()
 var boosted:=0
 for i in mesh.mesh.get_surface_count():
  var applied=mesh.get_active_material(i)
  if applied is ShaderMaterial and applied.shader!=null and applied.shader.code.contains("blend_add"):
   if float(applied.get_shader_parameter("effect_glow"))>game.view.library.effect_glow+1.0: boosted+=1
 expect(boosted>0,"A gate's effect level reaches the material that draws it")

func check_dock_navigation(game) -> void:
 game.session.docked=true;game.show_station()
 var services=game.column.find_child("Services",true,false)
 expect(services.get_children().map(func(node):return node.text)==["HANGAR","MISSIONS","MAP","TRADE","STATUS","SYSTEM"],"Dock separates hangar, missions, trade, status and system")
 var identity=game.column.find_child("StationIdentity",true,false)
 expect(identity.find_children("*","TextureRect",true,false)[0].texture!=null,"Station faction uses an imported emblem")
 var labels=identity.find_children("*","Label",true,false).map(func(node):return node.text)
 expect(labels[1].contains("Tech level %d"%game.session.stations[game.session.station_id].tech),"Station tech level comes from current station metadata")
 var owner: bool=game.session.campaign.rebel_stations[game.session.station_id]
 game.session.campaign.rebel_stations[game.session.station_id]=not owner;game.show_station()
 identity=game.column.find_child("StationIdentity",true,false)
 expect(identity.find_children("*","Label",true,false)[0].text==("Colonists" if owner else "Rebels"),"Dock ownership follows campaign control")
 game.session.campaign.rebel_stations[game.session.station_id]=owner
 # The yard stocks nought to three hulls by the session's draw; the dealer's
 # showroom is what is under test, so make sure there is a hull to show.
 var yard: Dictionary=game.session.stations[game.session.station_id]
 var economy=load("res://native/simulation/economy.gd").new();economy.configure(game.session)
 while yard.ships.is_empty(): yard.ships=economy.generate_ships(yard)
 game.show_hangar();game.show_market("ships")
 for i in 5:await process_frame
 var preview=game.column.find_child("ShipPreview",true,false)
 expect(preview!=null and preview.vessel!=null and preview.viewport.own_world_3d,"Ship dealer renders an isolated imported vessel in the central viewport")
 var station: Dictionary=game.session.stations[game.session.station_id]
 expect(preview.selected_id==station.ships[game.market_selection].id,"Dealer preview matches the selected sale hull")
 var phase: float=preview.elapsed;preview._process(.5)
 expect(preview.elapsed>phase and preview.wake.instance_count==32,"Preview animates its sea and wake while gameplay is paused")
 if station.ships.size()>1:
  game.market_selection=1;game.show_market("ships")
  var updated=game.column.find_child("ShipPreview",true,false)
  expect(updated.selected_id==station.ships[1].id,"Selecting a different ship updates the 3D preview")
 var old=weakref(preview);game.dock_back()
 for i in 3:await process_frame
 expect(game.page=="hangar" and old.get_ref()==null,"Back returns to Hangar and frees the old showroom")
 var back:=InputEventJoypadButton.new();back.pressed=true;back.button_index=JOY_BUTTON_B;game._input(back)
 expect(game.page=="station","Gamepad B returns from Hangar to the dock")
 # The shop's ship line opens the ship page, and Back returns to the shop.
 game.equipment_tab=0;game.market_category="";game.show_market("equipment")
 game.column.find_child("ShipEquipmentTab",true,false).pressed.emit()
 expect(game.equipment_tab==1 and game.column.find_child("ShipEquipmentTab",true,false).button_pressed,"The installed equipment tab stays selected when the shop redraws")
 game.column.find_child("ShipLine",true,false).pressed.emit()
 expect(game.page=="ship_status","The equipment shop's ship line opens the ship page")
 game.dock_back()
 expect(game.page=="market" and game.market_category=="equipment" and game.equipment_tab==1,"Back from ship details preserves the equipment tab")
 # LB/RB walk Shop, Ship equipment and the ship page as one tab row.
 var shoulder:=InputEventJoypadButton.new();shoulder.device=3;shoulder.button_index=JOY_BUTTON_RIGHT_SHOULDER;shoulder.pressed=true
 game._input(shoulder)
 expect(game.page=="ship_status" and game.ship_status_from_equipment,"RB moves from Ship equipment to the ship page")
 shoulder=shoulder.duplicate();game._input(shoulder)
 expect(game.page=="market" and game.market_category=="equipment" and game.equipment_tab==0,"RB wraps from the ship page to Shop")
 shoulder=shoulder.duplicate();shoulder.button_index=JOY_BUTTON_LEFT_SHOULDER;game._input(shoulder)
 expect(game.page=="ship_status" and game.ship_status_from_equipment,"LB wraps from Shop to the ship page")
 shoulder=shoulder.duplicate();game._input(shoulder)
 expect(game.page=="market" and game.market_category=="equipment" and game.equipment_tab==1,"LB returns from the ship page to Ship equipment")
 game.dock_back()
 var shop=game.column.find_children("*","Button",true,false).filter(func(node):return node.accessibility_name=="Equipment shop")
 expect(game.page=="hangar" and shop.size()==1,"The hangar offers the equipment shop again")
 if shop.size()==1:shop[0].pressed.emit()
 expect(game.equipment_tab==0 and game.market_selection==0 and game.column.find_child("ShopTab",true,false).button_pressed,"Reopening the equipment shop starts on Shop")
 game.show_ship_status()
 var ship=game.column.find_child("CurrentShip",true,false)
 expect(ship.find_children("*","TextureRect",true,false)[0].texture==game.imported_art.item(game.session.ship.id,"ships"),"Ship and cargo uses the current owned hull icon")
 game.show_system();game.show_settings();game.settings_panel.back();expect(game.page=="system","Settings return to System at the dock")
 game.session.docked=false;game.close_page()

func check_departure(game) -> void:
 game.session.campaign.rebel_stations[game.session.station_id]=false
 game.session.ship.set_cargo([game.session.make_goods(0,3)])
 var before:int=game.session.credits;var payment:int=3*game.session.make_goods(0,3).minimum_price
 game.session.arrive();game.show_station()
 expect(game.session.ship.cargo_used==0 and game.session.credits==before+payment,"Colonist docking takes the fish at the floor price at once")
 # ch: the sale comes up as a message over the station (as the pirate
 # bounty does), not as a line that pushes Depart down the page.
 expect(game.page=="dialogue" and game.lines.size()==1 and str(game.lines[0].text).contains("Fish") and str(game.lines[0].text).contains(str(payment)),"The colonists' purchase is a message over the station")
 game.lines=[];game.dialogue_done.call()
 expect(game.page=="station" and game.column.find_child("CargoReceipt",true,false)==null,"The station page has no sale line pushing Depart down")
 game.show_hangar();game.show_station()
 expect(game.page=="station","The sale message is shown once")
 # Preserve a visible approach bank in the interpolation state. Departure
 # replaces the flight actor, and must replace this old rendered angle too.
 game.world.region.player.visual_bank=384;game.world.previous_render_bank=384
 game.session.docked=true;game.depart()
 expect(game.page=="departure" and not game.session.docked,"Depart starts an exterior sequence before the briefing")
 expect(game.world.region.player.visual_bank==0 and game.world.previous_render_bank==0,"Departure does not retain the angled docking approach")
 expect(game.view.departure_hangar!=null and game.view.departure_hangar.is_hangar(),"Departure selects the station's hangar")
 expect(game.view.departure_frame.basis.y.dot(Vector3.UP)>.99,"The departure shot keeps the station's upright frame, so its camera sits above the berth")
 game.view.place_departure(.1);game.view._process(.016);game.abyss._process(.016)
 expect(game.view.player_clip_enabled and game.abyss.lamps.all(func(lamp):return not lamp.visible),"While the hull waits behind the door its lamps are behind the sill and off: no light before the ship")
 game.view.place_departure(.6);game.view._process(.016);game.abyss._process(.016)
 expect(game.view.player_clip_enabled and game.abyss.lamps.all(func(lamp):return lamp.visible) and game.abyss.beams[0].material_override.get_shader_parameter("clip_enabled")==true,"Once the nose crosses the sill the lamps are on and the beams are clipped by the door plane")
 game.view.place_departure(0)
 var elapsed: int=game.world.region.elapsed_ms
 var previous: Array=game.world.region.player.pose.origin.duplicate()
 for i in 12:
  game._process(.1);game.view._process(.1)
  var port:Transform3D=game.view.departure_frame
  var local:Vector3=port.affine_inverse()*game.view.Library.point(game.world.region.player.pose.origin)
  expect(absf(local.x)<.01 and absf(local.y)<.01,"Departure stays centered on the blue-lit hangar aperture")
 expect(game.world.region.player.pose.origin!=previous and game.world.region.elapsed_ms==elapsed,"Ship leaves the berth while encounter simulation remains paused")
 expect(game.view.combat.player_wake.size()>0,"Departure has a visible movement wake")
 game.view.place_departure(1);game.view._process(0)
 expect(not game.world.region.station.contains(game.world.region.player.pose.origin) and game.view.departure_hangar.hangar_open==0,"Departure clears station and closes the hangar")
 var camera: Transform3D=game.camera.global_transform
 game.view.departure_progress=-1;game.view._process(0)
 expect(camera.origin.distance_to(game.camera.global_position)<.01,"Departure camera joins the selected flight camera continuously")
 var skip:=InputEventKey.new();skip.pressed=true;skip.keycode=KEY_ENTER;game._input(skip)
 expect(game.page=="" and game.view.departure_progress<0,"Skip completes the departure")
 # Its briefing waits for the shot to settle, as the phone game's does.
 game.world.region.radio_hold_ms=game.RADIO_SETTLE_MS;game.consume_events()
 expect(game.page=="" and game.world.region.events.any(func(e):return e.kind=="departure_briefing"),"The post-departure briefing waits while the departure settles")
 game.world.region.radio_hold_ms=0;game.consume_events()
 expect(game.world.region.events.is_empty() and game.page in ["dialogue",""],"The post-departure briefing follows once it has settled")
 if game.page=="dialogue":expect(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Post-departure briefing keeps the cursor visible")
 game.close_page();game.world.region.events.clear()
 # An encounter's end waits for the explosion that ended it.
 var region_now=game.world.region
 region_now.visual_events.append({"kind":"explosion","creature":false,"time":region_now.elapsed_ms,"duration":4000,"position":[0,0,0],"delays":[0],"offsets":[[0,0,0]]})
 region_now.events.append({"kind":"mission_failed","text":"Mission failed."})
 game.consume_events()
 expect(game.page=="" and region_now.events.size()==1,"A failure waits while the explosion that caused it plays")
 region_now.elapsed_ms+=game.AFTERMATH_MS;game.consume_events()
 expect(game.page=="failure" and region_now.events.is_empty(),"The failure page follows the explosion")
 game.close_page();region_now.visual_events.pop_back();region_now.elapsed_ms-=game.AFTERMATH_MS
 # The chart opens at the dock from the seventh chapter.
 var chapter_before: int=game.session.campaign.chapter;game.session.campaign.chapter=maxi(chapter_before,7)
 game.session.docked=true;game.show_map();game.select_station(game.session.station_id)
 for action in game.column.find_children("*","Button",true,false):
  if action.get_meta("option","")=="map_route":action.pressed.emit();break
 game.session.campaign.chapter=chapter_before
 expect(game.page=="departure" and game.departure_destination==game.map_destination,"Map autopilot queues its destination through departure")
 game.finish_departure()
 expect(game.world.autopilot and game.view.departure_progress<0,"Queued map navigation begins after the departure camera releases control")
 game.world.cancel_autopilot();game.close_page()

func check_docked_objective_route(game) -> void:
 game.set_process(false);game.close_page();game.world.cancel_autopilot()
 game.session.new_game(game.content.data,"Journal route",91)
 while game.session.campaign.chapter<48:game.session.campaign.next_chapter(game.session.counters)
 game.session.campaign.primary.kind=-1
 game.world.enter_region(0);game.view.rebuild();game.session.docked=true
 var remote := -1
 for station in game.session.stations:
  if station.id!=game.session.station_id and game.world.stream_denial(station.id).is_empty():remote=station.id;break
 expect(remote>=0,"There is a reachable remote destination for a docked journal departure")
 if remote<0:return
 var mission=load("res://native/simulation/mission.gd").new();mission.kind=14;mission.destination=remote;mission.destination_name=game.session.stations[remote].name
 game.session.campaign.secondary=mission;game.show_journal();await process_frame
 var routes: Array=game.column.find_children("*","Button",true,false).filter(func(node):return node.get_meta("journal_destination",-1)==remote)
 expect(routes.size()==1,"The docked journal offers the contract's departure action")
 if routes.is_empty():return
 routes[0].pressed.emit()
 expect(game.page=="confirm","A docked mission route asks before departing")
 if named_button(game,"Travel")!=null:named_button(game,"Travel").pressed.emit()
 expect(game.page=="departure" and game.departure_destination==remote and game.departure_route=="objective","The mission-board route is retained through the departure shot")
 game.finish_departure()
 expect(game.world.autopilot and game.world.gate_navigation and game.world.stream_destination==remote,"Finishing the mission-board departure starts a route to the STREAM gate")
 game.world.cancel_autopilot();game.close_page();game.world.region.events.clear()

func check_enemy_cues(game) -> void:
 var marker=load("res://native/presentation/contact_marker.gd").new();game.ui.add_child(marker)
 await process_frame
 marker.position=Vector2(230,220);marker.display("Enemy · ","150 m","",Color.CORAL,75)
 marker.track_enemy(Vector2(200,200),24,false)
 expect(marker.enemy_ring and not marker.edge_square and marker.ring_center+marker.position==Vector2(200,200),"Enemy ring remains anchored to the projected ship, independently of its label")
 marker.track_enemy(Vector2(1250,300),24,true)
 expect(marker.edge_square and not marker.enemy_ring and not marker.label.visible and marker.size==Vector2(14,14),"Offscreen enemy becomes a compact square without a floating label")
 marker.display("Station · ","300 m","",Color.CYAN,-1)
 expect(not marker.enemy_ring and not marker.edge_square and marker.label.visible,"Reused contact controls restore the normal station marker")
 var scanner=load("res://native/presentation/scanner.gd")
 expect(scanner.edge_position(Vector2(3000,360),Vector2(1280,720),false,true).x==1260,"Offscreen threat square reaches the right screen margin")
 marker.queue_free();await process_frame

func named_button(game, caption: String) -> Button:
 for node in game.column.find_children("*","Button",true,false):
  if str(node.text).begins_with(caption):return node
 return null

func check_confirmations(game) -> void:
 # Losing a dive is the sort of thing a menu should ask about first.
 game.session.docked=false;game.show_pause();await process_frame
 named_button(game,"Return to main menu").pressed.emit();await process_frame
 expect(game.page=="confirm","Returning to the menu asks before discarding the dive")
 expect(game.overlay.get_combined_minimum_size().y>0 and named_button(game,"Cancel")!=null,"The confirmation offers a way back")
 named_button(game,"Cancel").pressed.emit();await process_frame
 expect(game.page=="pause","Cancelling a confirmation returns to the menu it came from")
 named_button(game,"Reload station checkpoint").pressed.emit();await process_frame
 expect(game.page=="confirm","Reloading a checkpoint asks before discarding progress")
 named_button(game,"Cancel").pressed.emit();await process_frame
 expect(game.page=="pause","Declining a reload leaves the dive untouched")
 game.session.docked=true
 var accepted: Array=[]
 for route in ["cancel","header","escape","gamepad"]:
  game.confirm(game.store.slot_title(0),game.session.text(31),game.session.text(45),func():accepted.append(true),game.show_save_slots)
  await process_frame
  if route=="cancel":named_button(game,"Cancel").pressed.emit()
  elif route=="header":toolbar_button(game.overlay,"BACK").pressed.emit()
  elif route=="escape":
   var key:=InputEventKey.new();key.pressed=true;key.physical_keycode=KEY_ESCAPE;key.keycode=KEY_ESCAPE;game._unhandled_input(key)
  else:
   var pad:=InputEventJoypadButton.new();pad.pressed=true;pad.button_index=JOY_BUTTON_B;game._input(pad)
  expect(game.page=="save_slots" and accepted.is_empty(),"Overwrite %s cancels to the save list without writing"%route)
 game.session.docked=false
 game.close_page()

func check_option_focus(game) -> void:
 # A long settings list that jumps back to the top on every toggle is unusable
 # on a pad. Focus has to stay on the row the player just changed.
 game.show_settings("steering");await process_frame;await process_frame
 var before: bool=game.invert_mouse
 var row := panel_button(game.settings_panel,"Invert vertical mouse")
 expect(row!=null and row.get_meta("option","")=="invert_mouse","Settings rows carry the key focus returns to")
 row.pressed.emit();await process_frame;await process_frame
 expect(game.invert_mouse!=before,"The row still performs its setting")
 var focused := root.gui_get_focus_owner()
 expect(focused!=null and focused.get_meta("option","")=="invert_mouse","Focus stays on the toggled row instead of the top of the list")
 expect(game.settings_panel.subpage=="steering","A setting rebuilds its own section rather than dropping to the section list")
 row=panel_button(game.settings_panel,"Invert vertical mouse");row.pressed.emit();await process_frame;await process_frame
 expect(game.invert_mouse==before,"Toggling back restores the original setting")
 game.close_page()

func check_gameplay_hints(game) -> void:
 game.close_page();game.gameplay_hints=true
 game.session.hints_said.erase("regression_hint")
 expect(game.say_hint("regression_hint","One-time guidance"),"An enabled unseen hint is shown")
 expect(game.session.hints_said.has("regression_hint") and game.page=="dialogue","Showing a hint records it in the expedition")
 game.close_page()
 expect(not game.say_hint("regression_hint","One-time guidance"),"A recorded hint is not repeated in the same expedition")
 game.session.hints_said.erase("disabled_hint");game.gameplay_hints=false
 expect(not game.say_hint("disabled_hint","Suppressed guidance") and not game.session.hints_said.has("disabled_hint"),"Disabled hints neither interrupt play nor consume unseen guidance")
 game.hints.show();game.session.docked=false;game._process(0)
 expect(not game.hints.visible,"Disabling hints hides the flight control reminder")
 game.save_settings()
 var config:=ConfigFile.new();config.load(game.settings_path)
 expect(not bool(config.get_value("interface","hints",true)),"The in-game hint preference is saved")
 game.show_settings("gameplay");await process_frame;await process_frame
 var toggle:=panel_button(game.settings_panel,"Gameplay tips & control hints")
 expect(toggle!=null and toggle.get_node("Value").text=="Off","Settings expose the gameplay hint switch")
 toggle.pressed.emit();await process_frame;await process_frame
 expect(game.gameplay_hints,"The in-game switch can restore hints")
 game.close_page()

func check_settings_sanitizing(game) -> void:
 # A settings file is text a player can edit, and older builds wrote other shapes.
 var config := ConfigFile.new()
 config.set_value("audio","music","loud")
 config.set_value("audio","effects",INF)
 config.set_value("keys","mouse_sensitivity",NAN)
 config.set_value("view","resolution_v5",99)
 config.set_value("view","camera",-4)
 config.set_value("keys","fire",-1)
 expect(game.setting_number(config,"audio","music",0.65,0,1)==0.65,"A non-numeric volume falls back to the default")
 expect(game.setting_number(config,"audio","effects",0.75,0,1)==0.75,"An infinite volume falls back rather than reaching the mixer")
 expect(game.setting_number(config,"keys","mouse_sensitivity",0.8,0.2,2.0)==0.8,"A NAN sensitivity never becomes a steering multiplier")
 expect(game.setting_index(config,"view","resolution_v5",2,2)==2,"An out-of-range resolution is clamped to a real option")
 expect(game.setting_index(config,"view","camera",0,3)==0,"A negative camera index is clamped")
 expect(game.setting_keycode(config,"fire",KEY_SPACE)==KEY_SPACE,"An impossible keycode keeps the action reachable")
 expect(game.setting_number(config,"audio","missing",0.4,0,1)==0.4,"A missing value uses its default")

func check_chart_actions_fit(game) -> void:
 # The chart's actions keep to one row: the full labels where they fit, the
 # short ones once a label would wrap the row, as a 90% interface on a 20:9
 # phone in Russian did.
 var rows := func() -> int:
  var tops := {}
  for node in game.stream_button.get_parent().get_children():
   if node.visible:tops[int(node.position.y)]=true
  return tops.size()
 var original_touch_mode: int=game.touch.mode
 root.size=Vector2i(2400,1080);game.touch.mode=2
 for scale in [100,90,80]:
  game.ui_scale=scale;game.update_render_resolution();game.layout()
  game.show_map()
  for i in 3:await process_frame
  expect(rows.call()==1,"Chart actions keep to one row at a %d%% interface"%scale)
 game.stream_button.text="Plan a S.T.R.E.A.M. transfer through every gate on the way ".repeat(4)
 for i in 3:await process_frame
 expect(game.stream_button.text==game.tr("S.T.R.E.A.M. transfer") and game.map_route_button.text==game.tr("Autopilot") and rows.call()==1,"A label too long for the row switches the chart to its short labels")
 game.close_page();game.ui_scale=100;game.touch.mode=original_touch_mode;root.size=Vector2i(1280,720);game.update_render_resolution();game.layout()
 await process_frame

func check_display_ratios(game) -> void:
 var display=preload("res://native/presentation/display_settings.gd")
 expect(display.valid("nonsense")=="auto","An unknown picture ratio falls back to filling the window")
 var window := root.get_window()
 var previous: String=game.aspect_ratio
 game.aspect_ratio="4:3";game.update_render_resolution()
 expect(window.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_KEEP and window.content_scale_size==display.RATIOS["4:3"],"A fixed ratio pins the picture shape")
 game.aspect_ratio="auto";game.update_render_resolution()
 expect(window.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND,"Auto returns the picture to the window")
 # A smaller interface is a larger canvas over the same, still filled, window.
 var full: Vector2i=window.content_scale_size
 game.ui_scale=80;game.update_render_resolution()
 expect(window.content_scale_aspect==Window.CONTENT_SCALE_ASPECT_EXPAND and window.content_scale_size==Vector2i((Vector2(full)/.8).round()),"Interface size scales the canvas without letterboxing")
 var config := ConfigFile.new();config.set_value("view","ui_scale",33)
 expect(display.ui_scale(config)==100,"An unknown interface size falls back to 100%")
 game.ui_scale=100
 game.aspect_ratio=previous;game.update_render_resolution()

func check_damage_bearings(game) -> void:
 var feedback=game.damage_feedback
 feedback.clear()
 var here: Vector3=game.camera.global_transform.origin
 feedback.record(game.camera,here-game.camera.global_transform.basis.z*60,here)
 expect(feedback.marks.size()==1,"A hit leaves a bearing to read")
 var ahead: float=feedback.marks[0].angle
 feedback.record(game.camera,here-game.camera.global_transform.basis.z*62,here)
 expect(feedback.marks.size()==1,"A second hit from the same bearing reinforces the first")
 feedback.record(game.camera,here+game.camera.global_transform.basis.z*60,here)
 expect(feedback.marks.size()==2,"A hit from behind is a separate bearing")
 expect(absf(angle_difference(feedback.marks[1].angle,ahead))>1.5,"Front and rear hits do not share a direction")
 feedback.advance(10.0)
 expect(feedback.marks.is_empty(),"Bearings fade instead of accumulating")
 feedback.record(null,here,here)
 expect(feedback.marks.is_empty(),"No camera means no invented bearing")
 # bd: a drop in hull percentage blinks the readout for three seconds.
 feedback.update_hull(100,true);feedback.update_hull(58,true)
 expect(feedback.readout_time>2.9 and not feedback.low,"A hull drop shows its percentage")
 feedback.update_hull(20,true)
 expect(feedback.low,"A nearly lost hull pulses the edges")
 feedback.update_hull(0,false)
 expect(not feedback.low and feedback.readout_time==0.0,"A lost hull ends the warnings")
 feedback.update_hull(100,true)
 feedback.hit(.8)
 expect(feedback.flash>=.8,"Any damage flashes the edges")
 feedback.clear()
 feedback.readout_enabled=false;feedback.pulse_enabled=false
 feedback.update_hull(100,true);feedback.update_hull(20,true)
 expect(feedback.readout_time==0.0 and not feedback.low,"The hull readout and pulse can be turned off")
 feedback.readout_enabled=true;feedback.pulse_enabled=true;feedback.update_hull(100,true)
 # A hit the shield takes shows lighter than one that reaches the hull.
 if game.world.region!=null:
  var health=game.world.region.player.health
  var saved:=[health.hull,health.shield,health.armor]
  health.shield=maxi(health.shield,20);health.hull=maxi(health.hull,20)
  game.hull_seen=-1;game.check_hull_buzz();feedback.clear()
  health.shield-=10;game.check_hull_buzz()
  var light: float=feedback.flash
  feedback.clear();health.shield=0;health.armor=0;game.check_hull_buzz();feedback.clear()
  health.hull-=10;game.check_hull_buzz()
  expect(light>0.0 and light<=.5 and feedback.flash>=.45,"Shield hits flash lightly, hull hits fully")
  health.hull=saved[0];health.shield=saved[1];health.armor=saved[2];game.hull_seen=-1;feedback.clear();game.view.jolt_strength=0.0

func toolbar_button(node: Node, caption: String) -> Button:
 for child in node.find_children("*","Button",true,false):
  if str(child.text)==caption:return child
 return null

func check_action_freeze(game) -> void:
 var original_headlights: int=game.headlight_mode
 game.headlight_mode=game.Headlights.Mode.CLASSIC;game.apply_headlights()
 game.session.docked=false;game.close_page()
 var before: Transform3D=game.camera.global_transform
 var elapsed: int=game.world.region.elapsed_ms
 game.auto_fire=true;game.touch.automatic_weapons["guns"]=true;game.touch.automatic_weapons["hook"]=true
 game.show_pause();game.show_action_freeze();await process_frame;await process_frame
 expect(game.page=="freeze" and is_instance_valid(game.freeze_view),"Action freeze takes over from the flight view")
 expect(not game.auto_fire and game.touch.automatic_weapons.is_empty(),"Automatic weapons hold during Action freeze")
 # Without a visible way out, a touch player is stranded in the frozen scene.
 var bar: Control=game.freeze_view.toolbar
 for dimensions in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2000,1175)]:
  root.size=dimensions;await process_frame;await process_frame
  expect(Rect2(Vector2.ZERO,game.freeze_view.size).encloses(bar.get_global_rect()),"Action freeze controls stay on screen at %s"%dimensions)
 root.size=Vector2i(1280,720);await process_frame;await process_frame
 expect(toolbar_button(bar,"Resume")!=null and toolbar_button(bar,"Back to pause")!=null,"Action freeze offers a way out that needs no keyboard")
 expect(game.view.process_mode==Node.PROCESS_MODE_DISABLED,"The flight view stops driving the camera while frozen")
 game.freeze_view.toggle_lights()
 expect(game.view.library.headlight_mode==game.Headlights.Mode.OFF and game.headlight_mode==game.Headlights.Mode.CLASSIC,"Action freeze can hide Classic beams without changing the saved choice")
 var freeze=game.freeze_view
 var home: Transform3D=game.camera.global_transform
 for step in 48:
  var previous: Basis=game.camera.global_basis
  freeze.orbit(Vector2(0,PI/12/.006))
  var current: Transform3D=game.camera.global_transform
  expect(absf(previous.z.angle_to(current.basis.z)-PI/12)<.0001,"Every vertical orbit step passes the old pitch limit")
  expect(current.basis.is_finite() and absf(current.basis.determinant()-1.0)<.0001,"Orbit stays orthonormal at the poles")
  expect(current.origin.distance_to(freeze.pivot+current.basis.z*freeze.distance)<.001,"Full orbit keeps its subject and distance")
 expect(game.camera.global_transform.is_equal_approx(home),"Two full orbits return to the starting view")
 freeze.roll_camera(PI/2)
 expect(game.camera.global_position.is_equal_approx(home.origin) and absf(home.basis.x.dot(game.camera.global_basis.x))<.0001,"Roll rotates the image without moving the camera")
 var rolled: Basis=game.camera.global_basis
 var pivot: Vector3=freeze.pivot
 freeze.pan(Vector2(20,30));freeze.zoom(1.1)
 expect(game.camera.global_basis.is_equal_approx(rolled),"Pan and zoom retain camera roll")
 expect((freeze.pivot-pivot).is_equal_approx((rolled.x*-20+rolled.y*30)*freeze.distance/1.1*.0015),"Pan follows the rolled camera's screen axes")
 freeze.reset_camera()
 expect(game.camera.global_transform.is_equal_approx(home),"Reset removes orbit, pan, zoom and roll")
 toolbar_button(bar,"Roll left").pressed.emit()
 expect(not game.camera.global_basis.is_equal_approx(home.basis),"The touch-accessible roll button rotates the camera")
 toolbar_button(bar,"Roll right").pressed.emit()
 expect(game.camera.global_basis.is_equal_approx(home.basis),"The opposite roll button restores the angle")
 game.freeze_view.orbit(Vector2(120,0));game.freeze_view.zoom(1.4)
 expect(game.camera.global_transform!=before,"The frozen camera actually moves")
 game._process(0.2)
 expect(game.world.region.elapsed_ms==elapsed,"Nothing is simulated while the dive is frozen")
 # Escape has to leave the freeze without reaching the dive or the scene behind it.
 var escape:=InputEventKey.new();escape.pressed=true;escape.keycode=KEY_ESCAPE;escape.physical_keycode=KEY_ESCAPE
 game.freeze_view._input(escape);await process_frame;await process_frame
 expect(game.page=="pause" and game.freeze_view==null,"Escape leaves the freeze and returns to the pause menu")
 expect(game.view.process_mode==Node.PROCESS_MODE_INHERIT,"The flight view takes the camera back")
 expect(game.camera.global_transform.is_equal_approx(before),"Leaving restores the flight camera exactly")
 expect(game.view.library.headlight_mode==game.Headlights.Mode.CLASSIC and not game.abyss.headlights_enabled,"Leaving action freeze restores Classic beams without adding enhanced lights")
 # And the on-screen button does the same thing, for players with no keyboard.
 game.close_page()
 expect(game.auto_fire and game.touch.automatic_weapons.has("guns") and game.touch.automatic_weapons.has("hook"),"Resuming through pause restores desktop and both touch automatic weapons after Action freeze")
 game.show_pause();game.show_action_freeze();await process_frame;await process_frame
 toolbar_button(game.freeze_view.toolbar,"Resume").pressed.emit();await process_frame;await process_frame
 expect(game.page=="" and game.freeze_view==null,"The Resume control returns to the dive")
 expect(game.auto_fire and game.touch.automatic_weapons.has("guns"),"Action freeze Resume restores the firing mode captured before opening pause")
 expect(game.camera.global_transform.is_equal_approx(before),"Resuming restores the flight camera exactly")
 game.auto_fire=false;game.touch.automatic_weapons.clear();game.show_action_freeze();game.end_action_freeze(true)
 expect(not game.auto_fire and game.touch.automatic_weapons.is_empty(),"Action freeze preserves an inactive firing mode")
 game.auto_fire=true;game.touch.automatic_weapons["guns"]=true
 game.show_pause();game.show_ship_status();game.show_pause();game.show_action_freeze();game.end_action_freeze(true)
 expect(not game.auto_fire and game.touch.automatic_weapons.is_empty(),"Opening another menu discards the old pre-pause automatic weapons")
 game.headlight_mode=original_headlights;game.apply_headlights()

func check_save_transfer(game) -> void:
 var transfer=preload("res://native/simulation/save_transfer.gd").new()
 var path := "user://engine-ui-transfer.json"
 var export_path := "user://engine-ui-transfer.abyssave"
 game.session.docked=true
 expect(game.store.write(path,game.session),"A checkpoint can be written for export")
 var record: Dictionary=transfer.collect(game.content.data,path)
 expect(not record.is_empty() and record.format=="abyssal-native-save","An expedition exports as a data-only record")
 expect(record.content_id==game.content.data.jar_sha256,"An export names the content it was played on")
 expect(transfer.write(export_path,record),"The export reaches a file")
 var reread: Dictionary=transfer.read_export(game.content.data,export_path)
 expect(not reread.is_empty() and reread.save.name==game.session.name,"An export reads back as the same expedition")
 var foreign: Dictionary=record.duplicate(true);foreign.content_id="0".repeat(64);foreign.save.jar_sha256="0".repeat(64);foreign.save.rules_id="0".repeat(64)
 expect(transfer.validate(game.content.data,foreign).is_empty(),"An export from other game content is refused")
 foreign.save.rules_id=game.content.data.rules_id
 expect(not transfer.validate(game.content.data,foreign).is_empty(),"An export from a JAR that differs only in text is accepted")
 expect(transfer.validate(game.content.data,{"format":"something-else","version":1}).is_empty(),"An unrelated file is refused")
 var damaged: Dictionary=record.duplicate(true);damaged.save=damaged.save.duplicate(true);damaged.save.erase("ship")
 expect(transfer.validate(game.content.data,damaged).is_empty(),"An incomplete expedition is refused")
 # Importing replaces the local expedition and keeps the displaced one.
 var displaced := "user://engine-ui-displaced.json"
 game.store.write(displaced,game.session)
 expect(transfer.install(game.content.data,displaced,record),"An import installs over the local expedition")
 expect(FileAccess.file_exists(displaced+".bak"),"The replaced expedition is kept as the backup")
 # The backup is what an unreadable save falls through to.
 var broken := FileAccess.open(displaced,FileAccess.WRITE);broken.store_string("{ not json");broken.close()
 var store=preload("res://native/simulation/save_store.gd").new()
 var recovered=store.read(displaced,game.content.data)
 expect(recovered!=null and store.recovered,"An unreadable save falls back to the checkpoint beside it")
 expect(store.failure.is_empty(),"A successful recovery reports no failure")
 for name in [path,path+".bak",export_path,displaced,displaced+".bak"]:DirAccess.remove_absolute(name)

func check_save_feedback(game) -> void:
 # Saving from a menu has to answer where the player is looking. The notice
 # draws above everything, so an open panel must be given room rather than
 # drawn through: a confirmation landing on a menu row reads as a fault.
 # Only the docked flag matters here; rebuilding the docked view would replace
 # a live region the earlier checks are still using.
 game.session.docked=true
 for i in 3:await process_frame
 for dimensions in [Vector2i(1280,720),Vector2i(1280,560),Vector2i(1920,1080),Vector2i(2000,919)]:
  root.size=dimensions
  for i in 4:await process_frame
  game.show_system()
  for i in 3:await process_frame
  game.message.text="";game.notification_time=0
  game.save_game(true)
  for i in 2:await process_frame
  expect(game.message.text==game.session.text(32),"Saving an expedition says so at %s"%dimensions)
  expect(game.message.visible,"The save confirmation is actually shown at %s"%dimensions)
  var notice_rect := Rect2(game.message.position,game.message.size)
  expect(Rect2(Vector2.ZERO,game.ui.size).encloses(notice_rect),"The confirmation stays on screen at %s"%dimensions)
  var covered: Array = []
  for row in game.column.find_children("*","Button",true,false):
   if row.is_visible_in_tree() and row.get_global_rect().intersects(notice_rect): covered.append(row.text)
  expect(covered.is_empty(),"The confirmation covers no menu row at %s: %s"%[dimensions,covered])
  game.close_page();await process_frame
 root.size=Vector2i(1280,720)
 for i in 3:await process_frame
 # Away from a station there is nothing to save, and that has to be said too.
 game.session.docked=false;game.message.text="";game.notification_time=0
 game.save_game(true)
 expect(game.message.text.begins_with("Dock at a station"),"Saving away from a station explains why it cannot")

func check_controls_sections(game) -> void:
 # Every control on one page was longer than a pad could comfortably walk, and
 # the sliders sat at the bottom of it.
 game.session.docked=false;game.show_settings("controls");await process_frame;await process_frame
 var panel=game.settings_panel
 expect(game.page=="settings" and panel.visible and panel.subpage.is_empty(),"Controls opens on its list of sections")
 for key in ["steering","gamepad","touch","bindings","reference"]:
  expect(panel.find_option(panel.column,key)!=null,"Controls lists the %s section"%key)
 expect(panel.column.find_children("*","HSlider",true,false).is_empty(),"The section list carries no settings of its own")
 for key in ["steering","gamepad","touch","bindings","reference"]:
  expect(panel.find_option(panel.column,key).get_node_or_null("Value")==null,"The %s row opens a page, so it shows no value that reads as a choice"%key)
 panel.find_option(panel.column,"touch").pressed.emit();await process_frame;await process_frame
 expect(panel.subpage=="touch","A section row opens that section")
 expect(panel_button(panel,"Touch controls")!=null,"The touch section carries the touch settings")
 panel.back();await process_frame;await process_frame
 expect(panel.subpage.is_empty() and panel.visible,"Back inside Controls returns to the section list, not out of settings")
 var focused := root.gui_get_focus_owner()
 expect(focused!=null and focused.get_meta("option","")=="touch","Leaving a section puts focus back on the row that opened it")
 game.show_settings("steering");await process_frame;await process_frame
 expect(panel_button(panel,"Steer by tilting")!=null,"Tilt steering is offered beside the other steering settings")
 expect(panel_button(panel,"Tilt sensitivity")==null,"Tilt settings stay hidden until tilt steering is on")
 # One panel for every place: the pause menu and System lead to it, not to
 # separate Controls, Graphics and World pages.
 game.show_pause();await process_frame
 var rows: Array=game.column.find_children("*","Button",true,false).map(func(node):return node.text)
 expect("Settings" in rows and not ("Graphics" in rows or "World" in rows or "Controls" in rows),"The pause menu has one Settings entry")
 for id in ["audio","graphics","display","controls","gameplay"]:
  game.show_settings(id);await process_frame
  expect(panel.section==id and panel.find_child("Tab_"+id,true,false)!=null,"Settings opens on the %s tab"%id)
 game.show_settings("audio");await process_frame
 var pad:=InputEventJoypadButton.new();pad.button_index=JOY_BUTTON_RIGHT_SHOULDER;pad.pressed=true;panel._input(pad)
 expect(panel.section=="graphics","RB steps to the next settings tab")
 pad.button_index=JOY_BUTTON_LEFT_SHOULDER;panel._input(pad);panel._input(pad)
 expect(panel.section=="gameplay","LB steps back round to the last tab")
 game.show_settings("audio");await process_frame
 var music:=panel_button(panel,"Menu and opening music")
 expect(music!=null and music.get_node("Value").text.begins_with("Auto"),"Audio offers the menu music choice")
 var tracks: OptionButton=music.get_node("List")
 music.pressed.emit();await process_frame
 expect(tracks.get_popup().visible,"The music row opens its list")
 tracks.get_popup().hide();tracks.select(1);tracks.item_selected.emit(1);await process_frame
 expect(game.dive_audio.title_choice==1,"Choosing Intro reaches the dive's music")
 tracks=panel_button(panel,"Menu and opening music").get_node("List");tracks.select(0);tracks.item_selected.emit(0);await process_frame
 expect(game.dive_audio.title_choice==0,"Auto can be chosen again")
 game.close_page()
 expect(not panel.visible,"Closing the page closes the panel with it")
 game.fullscreen_button.web_build=true
 game.show_pause();game._process(0)
 expect(game.fullscreen_button.visible,"The browser pause menu shows the corner fullscreen switch")
 game.show_settings();game._process(0)
 expect(not game.fullscreen_button.visible,"Other pages do not show it")
 game.close_page();game._process(0)
 expect(not game.fullscreen_button.visible,"Flight does not show it")
 game.fullscreen_supported=false;game.message.text=""
 game.fullscreen_button.pressed.emit()
 expect(game.message.text.contains("Add to Home Screen"),"Without the Fullscreen API the switch explains the home-screen route")
 game.fullscreen_supported=true;game.fullscreen_button.web_build=false

func check_key_rebinding(game) -> void:
 var panel=game.settings_panel
 for action in ["bank","harpoon","free_look","save","fullscreen"]:
  expect(panel.find_option(panel.column,"key_"+action)!=null,"The %s key can be rebound"%action)
 var Settings=load("res://native/presentation/settings_menu.gd");var saved:=ConfigFile.new()
 saved.set_value("keys","lights",KEY_F)
 expect(Settings.default_key(saved,"harpoon")==KEY_G,"A key added by an update skips one a saved layout already uses")
 saved.set_value("keys","harpoon",KEY_F)
 expect(Settings.default_key(saved,"harpoon")==KEY_F,"A saved binding keeps its own default")
 panel.find_option(panel.column,"key_camera").pressed.emit();await process_frame
 expect(panel.binding=="camera","Choosing an action waits for its key")
 var key:=InputEventKey.new();key.physical_keycode=KEY_V;key.keycode=KEY_V;key.pressed=true;panel._input(key);await process_frame
 expect(game.key_bindings.camera==KEY_V and panel.binding.is_empty(),"The pressed key is bound and reaches the dive")
 panel.find_option(panel.column,"key_camera").pressed.emit();await process_frame
 key.physical_keycode=KEY_M;key.keycode=KEY_M;panel._input(key);await process_frame
 expect(game.key_bindings.camera==KEY_V and not panel.binding_notice.is_empty(),"A key already in use is refused with a reason")
 panel.find_option(panel.column,"key_camera").pressed.emit();await process_frame
 key.physical_keycode=KEY_C;key.keycode=KEY_C;panel._input(key);await process_frame
 expect(game.key_bindings.camera==KEY_C,"The default comes back the same way")

func panel_button(panel, caption: String) -> Button:
 for node in panel.column.find_children("*","Button",true,false):
  if str(node.text).begins_with(caption):return node
 return null

func check_notice_band(game) -> void:
 # A notice given while a menu is open moves to the flight band when it closes.
 game.session.docked=false
 game.show_destinations();await process_frame
 game.notice("Manual control");await process_frame
 game.close_page();await process_frame
 expect(game.message.position.y<=game.flight_notice_top()+1,"A notice left from a menu moves to the top band in flight")
 game.message.text="";game.notification_time=0

func check_outside_safety(game) -> void:
 # The original's chart warns (255) and asks (247) before a trip outside the
 # hull's depth limits; it does not refuse one.
 game.session.docked=false
 var target:=-1
 for station in game.session.stations:
  if station.id!=game.session.station_id and (station.depth<game.session.ship.minimum_depth or station.depth>game.session.ship.maximum_depth): target=station.id;break
 if target<0:
  expect(false,"Some station lies outside the starting hull's depth limits");return
 expect(game.world.outside_safety(target),"A station beyond the hull's limits is outside the safety zone")
 expect(game.world.route_denial(target).is_empty(),"Autopilot is not refused for depth")
 game.world.cancel_autopilot()
 game.map_destination=target;game.map_autopilot();await process_frame
 expect(game.page=="confirm" and not game.world.autopilot,"Choosing it asks first and sets no course yet")
 expect(game.column.find_children("*","Label",true,false).any(func(node):return node.text.contains(game.session.text(255))),"The question carries the original warning")
 for frame in 4:await process_frame
 expect(named_button(game,"NEXT")==null and named_button(game,"Cancel")!=null,"A two-answer question has both answers on one page")
 named_button(game,"Cancel").pressed.emit();await process_frame
 expect(game.page=="map" and not game.world.autopilot,"Cancel returns to the chart without a course")
 game.map_destination=target;game.map_autopilot();await process_frame
 named_button(game,"Travel").pressed.emit();await process_frame
 expect(game.world.autopilot and game.world.destination==target,"Confirming sets the course anyway")
 game.world.cancel_autopilot();game.close_page()

func check_objective_destinations(game) -> void:
 var Campaign=load("res://native/simulation/campaign.gd")
 var Mission=load("res://native/simulation/mission.gd")
 var Map=load("res://native/presentation/overworld_map.gd")
 var previous_campaign=game.session.campaign
 var previous_counters: Dictionary=game.session.counters.duplicate()
 var processing: bool=game.is_processing();game.set_process(false)
 var campaign=Campaign.new();campaign.configure(game.session.data);game.session.campaign=campaign
 # The imported counter and tutorial records all carry a station placeholder.
 for chapter in [1,3,4,9,15,16,26]:
  while campaign.chapter<chapter:campaign.next_chapter(game.session.counters)
  var mission=campaign.primary
  expect(not mission.destination_name.is_empty(),"Chapter %d reproduces a stored station placeholder"%chapter)
  expect(Map.objectives(game.world,mission.destination).is_empty() and not Map.marker(game.world,game.session.stations[mission.destination]).objective,"Chapter %d does not mark its placeholder on the chart or depth view"%chapter)
  expect(not game.station_contacts().any(func(contact):return contact.quest),"Chapter %d has no false quest station in flight"%chapter)
  expect(not game.objective_has_location(mission),"Chapter %d offers no objective autopilot"%chapter)
  game.show_journal();await process_frame
  expect(not game.column.find_children("*","Label",true,false).any(func(node):return node.text.begins_with("Destination: ")),"Chapter %d has no destination line in the journal"%chapter)
  expect(not game.column.find_children("*","Button",true,false).any(func(node):return node.has_meta("journal_destination")),"Chapter %d has no journal route to its placeholder"%chapter)
  game.show_destinations();await process_frame
  expect(named_button(game,"Navigate to quest objective").disabled,"Chapter %d disables navigation for an objective without a location"%chapter)
 # Reproduce Espionage at two of five discoveries, then its real next chapter.
 campaign=Campaign.new();campaign.configure(game.session.data);game.session.campaign=campaign
 while campaign.chapter<16:campaign.next_chapter(game.session.counters)
 var milestone=campaign.primary
 game.session.counters.m+=2
 game.show_journal();await process_frame
 expect(game.column.find_children("*","Label",true,false).any(func(node):return node.text=="Stations discovered: 2 / 5 · 3 remaining"),"Espionage retains discovery progress while hiding Gosu")
 expect(campaign.completion(true,0,game.session.station_id,game.session.ship,game.session.counters)==null,"Two discoveries do not finish the five-station objective")
 # A separate accepted delivery keeps its own destination during the milestone.
 var contract=Mission.new();contract.kind=14;contract.destination=1;contract.destination_name=game.session.stations[1].name
 campaign.secondary=contract
 expect(Map.objectives(game.world,contract.destination)==[game.session.title(contract)],"A contract still marks its destination during a story milestone")
 expect(game.station_contacts().any(func(contact):return contact.quest and contact.name==contract.destination_name),"The active contract retains its quest marker in flight")
 game.show_journal();await process_frame
 var routes: Array=game.column.find_children("*","Button",true,false).filter(func(node):return node.has_meta("journal_destination"))
 expect(routes.size()==1 and routes[0].get_meta("journal_destination")==contract.destination,"Only the contract offers a journal route during Espionage")
 contract.failed=true
 expect(Map.objectives(game.world,contract.destination).is_empty(),"A failed contract removes its map objective")
 campaign.secondary=Mission.new()
 game.session.counters.m=milestone.threshold
 expect(campaign.completion(true,0,game.session.station_id,game.session.ship,game.session.counters)==milestone,"Discovering all five stations completes Espionage")
 campaign.next_chapter(game.session.counters)
 expect(campaign.chapter==17 and campaign.primary.kind==8,"The discovery milestone advances to the next travel objective")
 expect(Map.objectives(game.world,campaign.primary.destination)==[game.session.title(campaign.primary)],"The next chapter marks its actual destination")
 game.show_journal();await process_frame
 expect(game.column.find_children("*","Button",true,false).any(func(node):return node.get_meta("journal_destination",-1)==campaign.primary.destination),"The next chapter restores journal navigation")
 game.session.campaign=previous_campaign;game.session.counters=previous_counters
 game.close_page();game.set_process(processing)

func check_trade_quantity(game) -> void:
 # Filling a hold one tonne per press was the longest chore in the game.
 game.session.docked=true
 # Trade is a rebel service, and a shelf may be empty: stock one line.
 game.session.campaign.rebel_stations[game.session.station_id]=true
 var station: Dictionary=game.session.stations[game.session.station_id]
 if station.cargo.is_empty():station.cargo=[game.session.make_goods(33,10)]
 var stocked: Array=game.economy.market(station).filter(func(entry):return entry.stock>0 and entry.price>0)
 if stocked.is_empty():
  expect(false,"The station offers cargo to trade")
  return
 var item=stocked[0]
 game.session.credits=1000000
 var space: int=game.session.ship.capacity()-game.session.ship.cargo_used
 expect(game.buy_limit(item)==mini(int(item.stock),mini(game.session.credits/int(item.price),space)),"The buy limit is whichever of purse, hold and shelf runs out first")
 var carried: int=game.session.ship.cargo_used
 var wanted: int=mini(3,game.buy_limit(item))
 expect(wanted>1,"The station stocks enough to test a bulk purchase")
 game.trade_amount(station,item,true,wanted)
 expect(game.session.ship.cargo_used==carried+wanted,"Buying an amount moves that many tonnes from one press")
 var held=game.economy.market(station).filter(func(entry):return entry.id==item.id)[0]
 game.trade_amount(station,held,false,int(held.owned))
 expect(game.session.ship.cargo_used==carried,"Selling what is held empties it again")
 # An order the purse cannot start must not report a purchase it did not make.
 game.session.credits=0
 game.trade_amount(station,item,true,4)
 expect(game.session.ship.cargo_used==carried,"A trade that cannot start moves nothing")
 expect(game.buy_limit(item)==0,"No credits means no buy limit")
 game.session.credits=1000000
 game.market_category="";game.show_market("trade");await process_frame;await process_frame
 expect(named_button(game,"Buy all")!=null and named_button(game,"Sell all")!=null,"Trade offers the whole lot either way")
 var exchange=game.column.find_child("Exchange",true,false)
 var sell_one=exchange.find_child("SellOne",true,false) if exchange!=null else null
 var buy_one=exchange.find_child("BuyOne",true,false) if exchange!=null else null
 expect(sell_one!=null and buy_one!=null and sell_one.global_position.x<buy_one.global_position.x,"Station stock and its arrow on the left, the hold and its arrow on the right")
 var before_buy: int=game.session.ship.cargo_used
 buy_one.pressed.emit();await process_frame;await process_frame
 expect(game.session.ship.cargo_used==before_buy+1,"The right arrow moves one tonne into the hold")
 expect(game.get_viewport().gui_get_focus_owner()!=null and game.get_viewport().gui_get_focus_owner().name=="BuyOne","The arrow keeps focus for the next tonne")
 game.column.find_child("SellOne",true,false).pressed.emit();await process_frame;await process_frame
 expect(game.session.ship.cargo_used==before_buy,"The left arrow moves one tonne back to the station")
 named_button(game,"Buy all").pressed.emit();await process_frame;await process_frame
 expect(game.session.ship.cargo_used>before_buy+1,"Buy all fills what the purse, hold and shelf allow")
 named_button(game,"Sell all").pressed.emit();await process_frame;await process_frame
 expect(game.session.ship.cargo_used<=before_buy,"Sell all empties that good from the hold")
 game.close_page();game.session.docked=false

func check_travel_fade(game) -> void:
 # A stream crossing swaps every piece of scenery on a single frame.
 var Fade=load("res://native/presentation/travel_fade.gd")
 var before: int=game.ui.get_child_count()
 Fade.uncover(game.ui,.05)
 expect(game.ui.get_child_count()==before+1,"The cover is placed over the view it hides")
 var cover=game.ui.get_child(game.ui.get_child_count()-1)
 expect(cover.color.a==1.0,"The cover starts opaque, on the frame the swap landed")
 expect(cover.mouse_filter==Control.MOUSE_FILTER_IGNORE,"The cover never takes a press from a player who is still flying")
 expect(cover.size==game.ui.size,"The cover reaches the whole view")
 var lifted:=false
 for i in 300:
  await process_frame
  if game.ui.get_child_count()==before:lifted=true;break
 expect(lifted,"The cover fades out and frees itself rather than staying over the dive")

func check_motion_steering() -> void:
 # None of this can be held in a hand here, so the arithmetic is what gets checked.
 var Motion=load("res://native/input/motion_steering.gd")
 var tilt=Motion.new()
 for reading in [
  Motion.screen_gravity(Vector3(0,9.8,0),0),
  Motion.screen_gravity(Vector3(9.8,0,0),90),
  Motion.screen_gravity(Vector3(-9.8,0,0),-90)]:
  expect(reading.distance_to(Vector3(0,-9.8,0))<.01,"Portrait and both iPhone landscape orientations share screen-space neutral")
 expect(Motion.angles(Motion.screen_gravity(Vector3(9,-4,0),90)).x<0,"Landscape-left sensor roll steers left")
 expect(Motion.angles(Motion.screen_gravity(Vector3(-9,4,0),-90)).x<0,"Landscape-right sensor roll steers left")
 expect(Motion.angles(Vector3(0,-9.8,0)).is_zero_approx(),"A device held level reads as centred")
 expect(Motion.angles(Vector3(-4,-9,0)).x<0,"Rolling left steers left, like a stick pushed left")
 expect(tilt.sample(Vector3.ZERO,.1,.5)==Vector2.ZERO,"A sensor with nothing to say steers nothing")
 tilt.sample(Vector3(0,-9.8,0),1.0,.5)
 expect(tilt.calibrated,"The first reading becomes the centre, so an uncalibrated player still steers")
 expect(tilt.sample(Vector3(0,-9.8,0),1.0,.5).length()<.01,"Held where it was centred, it steers nothing")
 var deflection: Vector2=Vector2.ZERO
 for i in 40: deflection=tilt.sample(Vector3(-6,-8,0),.05,.5)
 expect(deflection.x<-.2,"Tilting away from centre steers, and goes on steering")
 expect(absf(deflection.x)<=1.0 and absf(deflection.y)<=1.0,"Deflection stays inside the range a stick reports")
 tilt.filtered=Vector2.ZERO
 expect(tilt.sample(Vector3(0,-9.8,0).rotated(Vector3(0,0,1),deg_to_rad(1.0)),.05,.5).is_zero_approx(),"A wobble smaller than the deadband is a hand, not an instruction")

func check_touch_chase_and_gate_axis() -> void:
 var View=load("res://native/presentation/world_view.gd")
 var ship=load("res://native/simulation/ship_transform.gd").new()
 # Sustained diagonal thumb input adds genuine simulation roll even without
 # gyro. The touch camera should preserve heading and pitch without passing
 # that roll to every station and gate in the picture.
 for i in 100:
  ship.rotate_local("yaw",8);ship.rotate_local("pitch",5)
 var hull: Basis=ship.godot_transform().basis
 var chase: Basis=View.touch_chase_basis(hull)
 var up: Vector3=(Vector3.UP-hull.z*Vector3.UP.dot(hull.z)).normalized()
 expect(hull.y.dot(up)<.9,"Diagonal steering reproduces the large flight camera roll")
 expect(chase.y.dot(up)>.999 and chase.z.dot(hull.z)>.999,"Touch chase preserves the horizon and travel direction during diagonal steering")
 for angle in [deg_to_rad(80),deg_to_rad(90),deg_to_rad(100)]:
  var loop: Basis=Basis(Vector3.RIGHT,angle)
  var frame: Basis=View.touch_chase_basis(loop)
  expect(frame.is_finite() and absf(frame.determinant()-1.0)<.001 and frame.z.dot(loop.z)>.999,"Touch chase remains a valid frame through a vertical loop")
 var rest:=Transform3D(Basis(Vector3.UP,deg_to_rad(42)),Vector3(12,3,-5))
 var spun: Transform3D=View.gate_idle_transform(rest,512)
 var relative: Basis=rest.basis.inverse()*spun.basis
 expect(spun.origin==rest.origin and relative.z.dot(Vector3.BACK)>.999,"The gate spins in its own plane without orbiting or tumbling")
 expect(relative.x.y<0,"Gate idle spin follows the imported source's positive Z rotation after axis conversion")
