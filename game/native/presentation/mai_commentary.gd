extends RefCounted
## A single short-lived reaction, never a backlog of radio messages.
const TAKES := {
	"close_fight":[9020,9021,9022,9023], "big_fight":[9024,9025,9026,9027],
	"close_catch":[9028,9029,9030,9031], "salvaged":[9032,9033,9034],
	"rescued":[9035,9036,9037], "below_radiation":[9038,9039],
	"safe_pressure":[9040,9041], "escaped":[9042,9043,9044],
	"cruise":[9010,9011,9012,9013,9014,9015,9045,9046,9047,9048,9049]
}
var rng:=RandomNumberGenerator.new()
var last: Dictionary={}
var cooldown: Dictionary={}
var pending:=""
var expiry:=0.
var last_kills:=0
var fight_kills:=0
var quiet:=0.
var close_call:=false
var fighting:=false

func reset(kills: int) -> void:
	last_kills=kills
	fight_kills=0
	fighting=false
	close_call=false
	quiet=0.
	pending=""
	cooldown.clear()

func react(event: String) -> void:
	if not TAKES.has(event) or cooldown.get(event,0.)>0:return
	if pending in ["close_fight","big_fight","rescued","close_catch"]:return
	pending=event
	expiry=12.

func advance(delta: float,kills: int,hit: bool,critical: bool,hostiles: bool) -> void:
	for key in cooldown:cooldown[key]=maxf(0.,cooldown[key]-delta)
	expiry-=delta
	if expiry<=0:pending=""
	var defeated:=maxi(0,kills-last_kills)
	last_kills=kills
	if hit or defeated>0:
		fighting=true
		fight_kills+=defeated
		quiet=0.
	if not fighting:return
	if critical and (hit or defeated>0):close_call=true
	quiet=0. if hostiles else quiet+delta
	if quiet<4.:return
	if close_call:react("close_fight")
	elif fight_kills>=3:react("big_fight")
	fight_kills=0
	fighting=false
	close_call=false

func pick(event: String) -> int:
	var pool: Array=TAKES[event].duplicate()
	pool.erase(last.get(event,-1))
	var cue: int=pool[rng.randi_range(0,pool.size()-1)]
	last[event]=cue
	cooldown[event]=45.
	pending=""
	return cue
