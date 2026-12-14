extends SceneTree
const Content=preload("res://native/content.gd")
const Dive=preload("res://native/gameplay.gd")
const Creature=preload("res://native/simulation/creature.gd")
var checks:=0
var failures:=0
func expect(ok: bool, why: String) -> void:
 checks+=1
 if not ok:failures+=1;push_error(why)
func _initialize() -> void:call_deferred("run")
func dock_key(game) -> void:
 var event:=InputEventKey.new()
 event.physical_keycode=game.key_bindings.dock;event.keycode=event.physical_keycode;event.pressed=true
 root.push_input(event,true)
 event=event.duplicate();event.pressed=false;root.push_input(event,true)
func dismiss_dialogue(game) -> void:
 var next: Button=game.column.find_child("DialogueNext",true,false)
 if next!=null:next.pressed.emit()
func run() -> void:
 preload("decline_reconstruction.gd").attach(self)
 var content:=Content.new()
 if not content.load_cache(OS.get_cmdline_user_args()[0]):
  push_error(content.failure);quit(1);return
 for ticks in [1,80]:
  var game:=Dive.new()
  game.content=content;game.player_name="Dock checkpoint regression"
  game.save_path="user://dock-milestone-%s.json"%ticks
  game.settings_path="user://dock-milestone.cfg"
  root.add_child(game);current_scene=game
  game.set_process(false);game.close_page()
  var world:=game.world
  var region=world.region
  var chapter=game.session.campaign.primary
  expect(game.session.campaign.chapter==1 and chapter.kind==20,"Uses the real opening cargo objective")
  region.timeline=[];region.events=[];region.active_transmission=null;region.radio_hold_ms=0
  region.player.pose.origin=[0,0,-14000]
  expect(world.in_docking_area(),"Dock key starts within the station's docking area")
  dock_key(game)
  expect(not game.session.docked and game.page!="confirm","Without a catch the first objective still blocks docking")
  var fish:=Creature.new();fish.species=0;fish.mass=1
  expect(fish.capture(game.session) and game.session.ship.cargo_used==1,"One real catch enters the hold")
  for i in ticks:world.advance(.04)
  expect(chapter.completed,"The running simulation records the cargo threshold before docking")
  expect((region.pending_mission==chapter)==(ticks>1),"Covers docking both before and after the completion event is queued")
  region.player.pose.origin=[0,0,-14000]
  dock_key(game)
  expect(game.page=="confirm","The real dock action offers confirmation after the catch")
  if game.page=="confirm":
   var accept: Button=game.column.find_children("*","Button",true,false)[0]
   accept.pressed.emit()
  expect(game.session.docked and game.session.ship.cargo.is_empty(),"Gosu buys the hold before the station tells the next story beat")
  var checkpoint=game.store.read(game.save_path,content.data)
  expect(checkpoint!=null and checkpoint.campaign.primary.completed,"The berth checkpoint keeps the earned objective after the hold is emptied")
  if ticks>1:
   var saved_path:=game.save_path
   game.queue_free();await process_frame
   game=Dive.new()
   game.content=content;game.continue_save=true;game.save_path=saved_path
   game.settings_path="user://dock-milestone.cfg"
   root.add_child(game);current_scene=game
   game.set_process(false)
   expect(game.session.docked and game.session.ship.cargo.is_empty(),"Continuing from the berth restores the existing dock, not a second dive")
  var continued:=false
  for i in 45:
   if game.session.campaign.chapter>1:
    continued=true;break
   game._process(0.0)
   if game.page=="dialogue":dismiss_dialogue(game)
  expect(continued and game.session.docked and game.session.counters.h==1,"The tutorial dialogue and next chapter appear at the dock without a second catch")
  game.queue_free();await process_frame
 print("DOCK_MILESTONE ",checks," checks; ",failures," failures")
 quit(1 if failures else 0)
