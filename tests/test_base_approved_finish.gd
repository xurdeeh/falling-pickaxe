extends SceneTree

# Actual base transactions/geometry on exact Godot scene, fake profile only.
const Model:=preload("res://scripts/progression.gd")
const Modules:=["forge","lift","storage","repair"]
const Expected:Dictionary={
    "forge":["Износ −0,6%","Износ −1,2%","Износ −1,8%","Износ −2,4%","Износ −3%","Износ −3,6%","Износ −4,2%","Износ −4,8%","Износ −5,4%","Износ −6%",""],
    "lift":["Прочность +0,4%","Прочность +0,8%","Прочность +1,2%","Прочность +1,6%","Прочность +2%","Прочность +2,4%","Прочность +2,8%","Прочность +3,2%","Прочность +3,6%","Прочность +4%",""],
    "repair":["Ремонт 15,5%","Ремонт 16%","Ремонт 16,5%","Ремонт 17%","Ремонт 17,5%","Ремонт 18%","Ремонт 18,5%","Ремонт 19%","Ремонт 19,5%","Ремонт 20%",""],
    "storage":["10 блоков за 80","10 блоков за 77","10 блоков за 74","10 блоков за 70","10 блоков за 67","10 блоков за 64","10 блоков за 60","10 блоков за 57","10 блоков за 54","10 блоков за 50",""]
}
const SafeAreas:=[Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(60,185,360,600),Rect2(80,295,320,450)]
var checks:=0
var bad:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;print("FAIL ",label)
func bank(p,amount:int)->void:
    for id:String in p._state.resources:p._state.resources[id]=amount
func levels(p,rank:int)->void:
    for id:String in Modules:p._state.base_levels[id]=rank
    # Test-only reset replaces prior completion, unlike monotonic gameplay.
    p._state.unread_achievements.erase("restoration40")
func total(p)->int:
    var result:=0
    for id:String in Modules:result+=int(p.base_levels()[id])
    return result
func run()->void:
    var g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame;g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression;var v=g.front.base_view
    var late:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    p._state=late;g.reset_run();g.menu_open=true
    bank(p,1000000);check(g.open_base(),"native base opened")
    var value_api:bool=v.has_method("upgrade_bonus_text")
    check(value_api,"approved future bonus API exists")
    for id:String in Modules:
        v.selected=id
        for rank:int in range(11):
            levels(p,0);p._state.base_levels[id]=rank;bank(p,1000000)
            if value_api:check(v.upgrade_bonus_text(id,rank)==Expected[id][rank],id+" exact next bonus rank "+str(rank))
            var hits:Dictionary=v.local_hits()
            check(hits.has("base_upgrade")== (rank<10),id+" rank10 removes CTA "+str(rank))
            if rank<10:
                var expected:=Rect2(19,910,230 if id=="storage" and rank>=1 else 402,72)
                check(hits.base_upgrade==expected,id+" exact approved upgrade target "+str(rank))
                check(p.base_can_upgrade(id),id+" affordable CTA semantics "+str(rank))
                for safe:Rect2 in SafeAreas:
                    var rect:Rect2=v.action_rect("base_upgrade",safe)
                    check(safe.encloses(rect) and v.target(rect.get_center(),safe)=="base_upgrade",id+" physical target "+str(rank))
                bank(p,0);var before:=int(p.base_levels()[id])
                check(not p.base_can_upgrade(id) and v.action(g,"base_upgrade") and int(p.base_levels()[id])==before,id+" disabled transaction cannot mutate "+str(rank))
            if id=="storage":check(hits.has("base_exchange")== (rank>=1),"warehouse exchange mapping "+str(rank))
    if value_api:
        check(v.upgrade_bonus_text("invalid",1)=="" and v.upgrade_bonus_text("forge",-1)=="" and v.upgrade_bonus_text("storage",11)=="","invalid/max no future")
    var celebration_api:bool=v.has_method("completion_active") and v.has_method("completion_phase")
    check(celebration_api,"completion animation API exists")
    if celebration_api:
        # Ordinary purchase, shortage at 39, and actual failed write may
        # never start the completion presentation.
        levels(p,0);v.selected="forge";bank(p,1000000)
        check(v.action(g,"base_upgrade") and total(p)==1 and not v.completion_active(),"ordinary rank upgrade only local pulse")
        levels(p,10);p._state.base_levels.repair=9;v.selected="repair";bank(p,0)
        check(v.action(g,"base_upgrade") and total(p)==39 and not v.completion_active(),"shortage at 39 cannot celebrate")
        bank(p,1000000);p._path="user://base-approved-missing-dir-%d/save.json"%Time.get_ticks_usec()
        check(p.base_can_upgrade("repair") and v.action(g,"base_upgrade") and total(p)==39 and not v.completion_active(),"failed actual persistence at 39 cannot celebrate")
        p._path=""
        # All possible final modules, actual 39->40 transaction. One case
        # writes a real isolated save and independently reopens it.
        for last:String in Modules:
            if not v.opened:check(g.open_base(),"reopen before fixture "+last)
            levels(p,10);p._state.base_levels[last]=9;v.selected=last;bank(p,1000000)
            if last=="repair":
                p._path="user://base-approved-final-%d.json"%Time.get_ticks_usec()
                check(p._commit(p.snapshot()),"write exact fixture 39/40")
            check(v.action(g,"base_upgrade") and total(p)==40 and v.completion_active(),"only real completion triggers "+last)
            for i in range(11):await process_frame
            var phase:float=v.completion_phase()
            check(phase>0.0 and phase<.3,"bounded early phase "+last)
            check(v.upgrade_pulse_strength(last)>0.0,"existing 300ms local pulse coexists "+last)
            check(not v.action(g,"base_upgrade") and v.completion_active() and v.completion_phase()>=phase,"rank10 cannot re-trigger "+last)
            check(v.action(g,"base_storage") and v.completion_active() and v.completion_phase()>=phase,"module selection doesn't replay/block "+last)
            if last=="forge":
                for i in range(150):await process_frame
                check(not v.completion_active() and v.completion_phase()==0.0,"2.167s effect finishes")
            elif last=="storage":
                check(v.action(g,"base_exchange") and not v.completion_active(),"exchange immediately cancels particles")
                check(v.action(g,"base_back") and not v.completion_active(),"return from exchange no replay")
            if last=="repair":
                var reopened:=Model.new(p._path)
                check(total(reopened)==40,"persistent completion verified by reread")
                p._path=""
            check(v.action(g,"base_back") and not v.completion_active() and v.completion_phase()==0.0,"close clears animation "+last)
            check(g.open_base() and total(p)==40 and not v.completion_active(),"reenter already40 never replays "+last)
    if v.opened:v.action(g,"base_back")
    g.queue_free();await process_frame
    print("Base approved finish ",checks-bad,"/",checks)
    quit(0 if bad==0 else 1)