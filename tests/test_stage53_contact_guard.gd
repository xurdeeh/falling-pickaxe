extends SceneTree
# Test-only rejected transaction injection. The physical contact, normal,
# existing partial damage and resolver are real; no forged body signal.
class RejectedGame:
    extends "res://scripts/game.gd"
    var rejected:=false
    var rejected_rebound:=false
    var observed_contact:=false
    var in_rejected_resolution:=false
    var no_mutation:=false
    var saved_cell:=Vector2i(-1,-1)
    var saved_hp:=0
    var saved_wear:=0
    var saved_destroyed:=0
    func _apply_block_strike(c:Vector2i,power:int,budget:float,strength:int=-1)->bool:
        if not rejected and block_damage.damaged.has(c):
            observed_contact=pick.get_colliding_bodies().has(colliders.get(c))
            if observed_contact:
                saved_cell=c;saved_hp=block_hp_remaining(c);saved_wear=_health_units();saved_destroyed=destroyed_count
                rejected=true;in_rejected_resolution=true;return false
        return super._apply_block_strike(c,power,budget,strength)
    func _partial_rebound(c:Vector2i,contact:Dictionary={})->void:
        if in_rejected_resolution:rejected_rebound=true
        super._partial_rebound(c,contact)
    func _resolve_contacts()->void:
        super._resolve_contacts()
        if in_rejected_resolution:
            no_mutation=block_hp_remaining(saved_cell)==saved_hp and _health_units()==saved_wear and destroyed_count==saved_destroyed
            in_rejected_resolution=false
var passed:=0
var checks:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if ok:passed+=1
    else:push_error(label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g:=RejectedGame.new();g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await physics_frame
    g.progression._state.seed_salt="53b01a5edb625f4931c348e0cf09d341"
    g.reset_run();await physics_frame;g.drop()
    for i in range(2500):
        if g.rejected:break
        await physics_frame
    check(g.rejected and g.observed_contact,"actual repeated physical contact reached deliberate rejected transaction")
    check(g.no_mutation,"rejected partial transaction changes no HP/damage/loot")
    check(not g.rejected_rebound,"rejected partial transaction cannot cause extra rebound")
    g.sfx.stop_all();g.queue_free();await process_frame;OS.delay_msec(100);await process_frame
    print("Stage53 rejected-contact guard: %d/%d"%[passed,checks]);quit(0 if passed==checks else 1)
