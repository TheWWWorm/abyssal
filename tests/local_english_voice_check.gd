extends SceneTree
const Content=preload("res://native/content.gd")
const Session=preload("res://native/simulation/session.gd")
const Save=preload("res://native/simulation/save_store.gd")
const Game=preload("res://native/gameplay.gd")
var failures:=0
var checks:=0
func expect(ok: bool, why: String):
 checks+=1
 if not ok:
  failures+=1
  push_error(why)
func _initialize():call_deferred("run")
func run():
 var args:=OS.get_cmdline_user_args()
 var cache:=args[0]
 var partial:=args.has("--partial")
 var continuity:=args.has("--continuity")
 var c=Content.new()
 if not c.load_cache(cache):
  push_error(c.failure);quit(2);return
 var g=Game.new()
 g.content=c;g.player_name="Testing Pilot";g.settings_path="user://radio-test-settings.cfg";g.save_path="user://radio-test-slot.json"
 root.add_child(g)
 current_scene=g
 await process_frame
 g.set_process(false);g.set_physics_process(false)
 var shot_option := args.find("--snapshot")
 if shot_option>=0 and shot_option+1<args.size():
  var cap:=AudioEffectCapture.new()
  cap.buffer_length=2.0
  AudioServer.add_bus_effect(AudioServer.get_bus_index("Abyssal Dialogue"),cap)
  g.radio_voice.play_line(g.lines[g.line_index].get("voice_refs",[]))
  await create_timer(1.05).timeout
  var frames:=cap.get_buffer(cap.get_frames_available())
  var peak:=0.
  for item in frames:peak=maxf(peak,maxf(absf(item.x),absf(item.y)))
  print("IN-GAME RADIO WAVEFORM ",frames.size()," frames peak ",peak)
  await process_frame
  await RenderingServer.frame_post_draw
  var image:=root.get_texture().get_image()
  var saved:=image.save_png(args[shot_option+1])
  g.close_page()
  quit(0 if saved==OK and peak>.018 else 8)
  return
 expect(not g.radio_voice.clips.is_empty(),"Local sidecar loads")
 expect(g.radio_voice.bus=="Abyssal Dialogue","Dialogue uses its own playback bus")
 var source_refs={}
 for group in c.data.constants.bo:
  for lines in c.data.constants.bo[group]:
   for i in range(0,lines.size()-1,2):
    if int(lines[i+1])<=0:continue
    var ref := [int(lines[i]),int(lines[i+1])]
    source_refs["%d:%d"%ref]=ref
 for timeline in c.data.timelines.values():
  for line in timeline:
   var ref := [int(line.speaker),int(line.text_id)]
   if ref[1]<=0:continue
   source_refs["%d:%d"%ref]=ref
 var coverage := 0
 for ref in source_refs.values():
  if not g.radio_voice.clip_path(ref).is_empty():coverage+=1
 print("ABYSSAL STORY VOICE COVERAGE ",coverage,"/",source_refs.size(),"; indexed ",g.radio_voice.clips.size())
 if continuity:
  expect(g.radio_voice.directory.ends_with("voices-en-v2"),"Continuity pack is selected")
 if not partial:
  expect(coverage==source_refs.size(),"Every named English story or live-radio reference has a recording for this JAR")
  expect(g.radio_voice.clips.size()==(655 if continuity else 475),"Expected count of character dialogue and radio clips")
  if continuity:
   for key in ["6:257","6:284","6:285","6:286","6:287","1:139","13:92","13:228"]:
    expect(not g.radio_voice.clips.has(key),"System-only cue is absent from the ship voice pack: "+key)
  var decoded := 0
  for key in g.radio_voice.clips:
   var ids:PackedStringArray=str(key).split(":")
   if ids.size()!=2:continue
   var clip_file:String = g.radio_voice.clip_path([int(ids[0]),int(ids[1])])
   if not clip_file.is_empty():
    var clip:=AudioStreamOggVorbis.load_from_file(clip_file)
    if clip!=null and clip.get_length()>.2:decoded+=1
  expect(decoded==(655 if continuity else 475),"Godot decodes the complete voice pack")
 expect(g.radio_voice.clip_path([0,635])!="","A known English pilot line resolves")
 expect(g.radio_voice.clip_path(["0",635])=="","Non-numeric overrides do not resolve")
 if continuity:
  var pilot_refs: Array=[[0,635]]
  var male:Array[String]=g.radio_voice.line_paths(pilot_refs)
  g.radio_voice.pilot_female=true
  var female:Array[String]=g.radio_voice.line_paths(pilot_refs)
  expect(female.size()==1 and female[0].ends_with("s14_t0635.ogg") and male!=female,"Female pilot selects a different fixed voice on the same caption")
  g.show_dialogue([{"speaker":"Testing Pilot","text":c.text(635),"voice_refs":pilot_refs}],g.close_page)
  expect(g.radio_voice.playing and g.dialogue_body.text.contains(c.text(635)),"Female pilot plays at the real dialogue entry point")
  g.close_page()
  if g.radio_voice.clips.has("14:635"):
   var female_record=g.radio_voice.clips["14:635"]
   g.radio_voice.clips.erase("14:635")
   expect(g.radio_voice.line_paths(pilot_refs).is_empty(),"Missing female clip never plays the male pilot")
   g.radio_voice.clips["14:635"]=female_record
  var table: Array=c.data.constants.ab["a:[[[B"]
  var profile=Session.new();profile.new_game(c.data,"Diver",123)
  profile.face_layers=[87,int(table[2][2][0]),int(table[1][2][0]),int(table[3][2][0]),int(table[4][2][0]),-1]
  profile.pilot_female=true
  var saved:=Save.capture(profile)
  var restored=Save.new().restore(c.data,saved)
  expect(restored!=null and restored.pilot_female,"Saved female pilot retains her voice after a reload")
  saved.erase("pilot_female")
  restored=Save.new().restore(c.data,saved)
  expect(restored!=null and restored.pilot_female,"Legacy drawn female portrait restores the correct pilot voice")
  g.radio_voice.pilot_female=false
 if args.has("--copyedited"):
  var copy_session=Session.new();copy_session.new_game(c.data,"Diver",123)
  copy_session.campaign.chapter=3
  var weapon:Array=copy_session.dialogue(copy_session.campaign.primary,1)
  var corrected:Array=weapon.filter(func(line): return line.get("text_id")==639)
  expect(corrected.size()==1 and corrected[0].text.contains("be careful") and not corrected[0].text.contains("carful"),"Weapon completion uses the corrected caption")
  if not corrected.is_empty():
   g.show_dialogue(corrected,g.close_page)
   expect(g.dialogue_body.text.contains("be careful") and g.radio_voice.playing,"Corrected weapon caption still resolves and plays")
   g.close_page()
  copy_session.campaign.chapter=4
  var briefing:Array=copy_session.dialogue(copy_session.campaign.primary,0)
  var search:Array=briefing.filter(func(line): return line.get("text_id")==640)
  expect(search.size()==1,"Pirate-search briefing exposes the reported line")
  if not search.is_empty():
   g.show_dialogue(search,g.close_page)
   expect(g.dialogue_body.text.contains("Where are the pirates") and g.radio_voice.playing and g.overlay.find_child("DialogueReplayVoice",true,false) is Button,"Pirate-search briefing plays M.A.I. with Replay voice")
   g.close_page()
 var old = g.radio_voice.clips["0:635"].duplicate()
 g.radio_voice.clips["0:635"].file="../forged.ogg"
 expect(g.radio_voice.clip_path([0,635])=="","Manifest cannot select outside its sidecar")
 g.radio_voice.clips["0:635"]=old
 var line=[{"speaker":"Testing Pilot","text_id":635,"voice_refs":[[0,635]]},{"speaker":"M.A.I.","text":"silent test card"}]
 g.show_dialogue(line, g.close_page)
 expect(g.radio_voice.stream is AudioStreamOggVorbis and g.radio_voice.playing,"Opening the pilot subtitle starts audible Ogg")
 expect(g.dialogue_body.text.contains(c.text(635)),"Original subtitle remains the source of truth")
 var button = g.overlay.find_child("DialogueReplayVoice",true,false)
 expect(button is Button,"A voiced transmission offers replay")
 g.radio_voice.stop()
 if button is Button:
  button.pressed.emit()
  expect(g.line_index==0 and g.radio_voice.playing,"Replay leaves dialogue focus and page index intact")
 var next = g.overlay.find_child("DialogueNext",true,false)
 if next is Button: next.pressed.emit()
 expect(g.line_index==1 and g.radio_voice.stream==null and not g.radio_voice.playing,"Unvoiced next line stops the old clip")
 g.show_dialogue([line[0]],g.close_page)
 g.close_page()
 expect(g.radio_voice.stream==null,"Close clears playback and queued speech")
 g.radio_voice.set_level(0.,true)
 g.show_dialogue([line[0]],g.close_page)
 expect(g.radio_voice.stream==null and g.dialogue_body.text.contains(c.text(635)),"Muting dialogue preserves readable captions")
 g.radio_voice.set_level(.93,true)
 if not partial:
  var sx=Session.new();sx.new_game(c.data,"Diver",123)
  var mission=preload("res://native/simulation/mission.gd").new()
  mission.kind=1;mission.sponsor="Station dispatcher"
  for phase in 3:
   var built=sx.dialogue(mission,phase)
   expect(built.size()==1 and g.radio_voice.line_paths(built[0].voice_refs).size()==(2 if phase==0 else 1),"Contract speech omits system status but keeps character dialogue")
  var receipt_case=Session.new();receipt_case.new_game(c.data,"Diver",123)
  var fish_item=preload("res://native/simulation/creature.gd").new()
  fish_item.species=0;fish_item.mass=1
  expect(fish_item.capture(receipt_case),"A real fish enters the receipt fixture")
  receipt_case.settle_colonist_cargo()
  var cargo_notices:Array=receipt_case.notices.filter(func(n): return n.get("kind")=="cargo_settlement")
  expect(cargo_notices.size()==1 and not cargo_notices[0].has("voice_refs"),"Actual cargo settlement only creates a text receipt")
  if not cargo_notices.is_empty():
   g.session.notices=cargo_notices
   g.show_station()
   expect(g.page=="dialogue" and not g.radio_voice.playing and g.overlay.find_child("DialogueReplayVoice",true,false)==null,"Station receipt stays visible without a voice or replay button")
   g.close_page()
  g.show_dialogue([{"speaker":"Dispatcher","text":"Test queue","voice_refs":[[13,195],[13,215]]}],g.close_page)
  expect(g.radio_voice.stream!=null and g.radio_voice.pending.size()==1,"Compound transmissions queue the next original phrase")
  g.radio_voice.stop();g.radio_voice.play_next()
  expect(g.radio_voice.playing and g.radio_voice.pending.is_empty(),"Second phrase plays after the first")
  g.close_page()
  if continuity:
   var r=g.world.region
   var ship=g.session.ship
   g.session.docked=false
   r.pressure_hold=false
   r.player.health.hull=r.player.health.max_hull
   r.player.depth=ship.minimum_depth
   ship.cargo_used=0
   for cue in [9000,9001,9002,9003]:
    g.reset_mai_radio()
    if cue==9000:r.player.health.hull=1
    if cue==9001:r.player.depth=ship.minimum_depth-1
    if cue==9002:r.player.depth=ship.maximum_depth+1
    if cue==9003:ship.cargo_used=ship.capacity()
    g.update_mai_radio(.1)
    expect(g.page.is_empty() and g.radio_voice.playing and g.mai_announced.has(cue),"Non-blocking warning %d"%cue)
    g.radio_voice.clear_line()
    g.update_mai_radio(40.)
    expect(not g.radio_voice.playing,"No looping warning %d"%cue)
    r.player.health.hull=r.player.health.max_hull
    r.player.depth=ship.minimum_depth
    ship.cargo_used=0
   g.reset_mai_radio()
   g.notification_time=0
   r.player.stopped=false
   r.player.throttle=100
   r.enemies.clear()
   g.update_mai_radio(91.)
   expect(g.page.is_empty() and g.radio_voice.playing and g.mai_last_remark>=9010,"Cruising remark leaves controls live")
   var chatter=g.commentary
   chatter.reset(20)
   chatter.advance(.1,21,true,true,true)
   chatter.advance(8.,23,false,false,true)
   expect(chatter.pending=="","No victory remark while enemies are nearby")
   chatter.advance(4.,23,false,false,false)
   expect(chatter.pending=="close_fight","Close call takes precedence over a large fight")
   chatter.reset(23)
   chatter.advance(.1,26,false,false,true)
   chatter.advance(4.,26,false,false,false)
   expect(chatter.pending=="big_fight","Three defeats in one engagement trigger a reaction")
   chatter.reset(26)
   r.events.append({"kind":"notice","text":"Caught","outcome":"close_catch"})
   g.consume_events()
   expect(chatter.pending=="close_catch","Close catches reach the radio without pausing")
   chatter.advance(13.,26,false,false,false)
   expect(chatter.pending=="","Old reactions expire")
   for event in chatter.TAKES:
    var first=chatter.pick(event)
    expect(first!=chatter.pick(event) and g.radio_voice.clip_path([1,first])!="","Distinct takes for "+event)
  g.world.region.events.clear()
  g.world.region.events.append({"kind":"transmission","entry":{"speaker":3,"text_id":788}})
  g.consume_events()
  expect(g.page=="dialogue" and g.radio_voice.playing and g.lines[0].voice_refs==[[3,788]],"Live region transmission selects Raymond's recording")
  g.close_page()
  g.session.campaign.chapter=47
  var finale=g.session.dialogue(g.session.campaign.primary,0)
  expect(not finale.is_empty(),"Final offensive has briefing")
  if not finale.is_empty():
   g.show_dialogue(finale,g.close_page)
   expect(g.radio_voice.playing and g.lines[0].voice_refs==[[2,1017]],"Final offensive plays Ayumi's opening line without changing the caption")
   g.close_page()
 var rv=preload("res://native/presentation/radio_voice.gd").new()
 root.add_child(rv)
 rv.configure(cache,"7".repeat(64),c.data)
 expect((rv.clip_path([0,635])!="")==g.radio_voice.verified_layout,"Another JAR digest requires a verified dialogue layout")
 var incompatible: Dictionary=c.data.duplicate(true)
 incompatible.constants.bo["a:[[S"][0].append(99)
 rv.configure(cache,"7".repeat(64),incompatible)
 expect(rv.clip_path([0,635])=="","Another JAR with different cue numbering cannot use this pack")
 print("ABYSSAL VOICE CHECKS ",checks," FAILURES ",failures)
 quit(failures)
