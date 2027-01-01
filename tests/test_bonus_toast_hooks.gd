extends SceneTree
# Real generated pickups; bypass the contact collector only to select
# particular existing cells deterministically. All strike transactions real.
var checks:=0
var bad:=0
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        bad+=1
        print("FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
    var g=load("res://game.tscn").instantiate()
    g.start_in_menu=false;g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    check("bonus_toast" in g,"live pickup toast owner")
    if not "bonus_toast" in g:
        g.queue_free();await process_frame;quit(1);return
    g.sfx.set_enabled(false);g.feedback.set_preferences(false,false)
    g._activate_buff(g.WORKBENCH)
    check(float(g.bonus_toast.snapshot().remaining)==0.0,"restore-style direct state application never announces pickup")
    g.reset_run();g.drop();g.set_physics_process(false)
    var benches:Array[Vector2i]=[]
    var anvils:Array[Vector2i]=[]
    for c:Vector2i in g.layout.specials:
        if g.layout.specials[c]==43:anvils.append(c)
        if g.layout.specials[c]==44:benches.append(c)
        g._load_chunk(g.RunLayout.chunk_index(c.y))
    check(anvils.size()==3 and benches.size()==3,"real legacy specials")
    if anvils.size()>=3 and not benches.is_empty():
        check(g._apply_block_strike(anvils[0],g._strike_power(false),5),"full anvil consumed")
        var state:Dictionary=g.bonus_toast.snapshot()
        check(state.title=="Наковальня" and state.detail=="Прочность уже полная","anvil reports full truthfully")
        check(is_equal_approx(float(state.remaining),2.0),"pickup starts 2 seconds")
        g._set_health_units(g._health_units()-15750)
        check(g._apply_block_strike(anvils[1],g._strike_power(false),5),"damaged anvil consumed")
        state=g.bonus_toast.snapshot()
        check(state.detail=="+15 прочности","toast equals visible HP increase, not hidden fraction")
        g._set_health_units(g._health_units()-250)
        check(g._apply_block_strike(anvils[2],g._strike_power(false),5),"fraction-only actual heal" )
        check(g.bonus_toast.snapshot().detail=="Прочность восстановлена","nonzero sub-HP heal without false zero or full claim")
        check(g._apply_block_strike(benches[0],g._strike_power(false),5),"bench consumed")
        state=g.bonus_toast.snapshot()
        check(state.title=="Верстак" and state.detail=="Каменная · на забег" and g.effective_tool=="stone","toast reflects actual temporary tier")
    var found:Dictionary={53:[],54:[],55:[],56:[]}
    for pair in 16:
        var overlay:Dictionary=g.layout.energy_overlay(pair)
        for c:Vector2i in overlay:
            if found.has(overlay[c]):found[overlay[c]].append(c)
    check(found[53].size()>=2 and found[55].size()>=2 and not found[54].is_empty() and not found[56].is_empty(),"real energy blocks for all outcomes")
    if found[53].size()>=2 and found[55].size()>=2 and not found[54].is_empty() and not found[56].is_empty():
        g._commit_energy_pose(g.START,Vector2.ZERO)
        var growth:Vector2i=found[53][0]
        g._load_chunk(g.RunLayout.chunk_index(growth.y))
        check(g._apply_block_strike(growth,g._strike_power(false),5),"growth pickup")
        var state:Dictionary=g.bonus_toast.snapshot()
        check(state.title=="Рост" and state.detail=="Размер +20% · +1 цель · 5 сек" and g._energy_size==1.2,"actual growth accurately shown")
        g.bonus_toast.set_context(Rect2(0,0,480,1040),true)
        g.bonus_toast.advance(0.25)
        var remaining:float=g.bonus_toast.snapshot().remaining
        check(not g._apply_block_strike(growth,g._strike_power(false),5) and g.bonus_toast.snapshot().remaining==remaining,"duplicate destroyed cell does not restart toast")
        g.energy.reset();g._sync_energy_size()
        var pending:Vector2i=found[53][1]
        g._load_chunk(g.RunLayout.chunk_index(pending.y))
        var solid:=Vector2i(-1,-1)
        for c:Vector2i in g.tiles:
            if c.y<8 or c==pending:continue
            if g.tiles.has(c+Vector2i.UP) and g.tiles.has(c+Vector2i.DOWN) and g.tiles.has(c+Vector2i.LEFT) and g.tiles.has(c+Vector2i.RIGHT):
                solid=c;break
        check(solid.x>=0,"solid geometry for deferred growth")
        if solid.x>=0:
            g._commit_energy_pose(g.cell_to_local(solid)+Vector2.ONE*30.0,Vector2.ZERO)
            check(g._apply_block_strike(pending,g._strike_power(false),5),"blocked growth pickup")
            state=g.bonus_toast.snapshot()
            check(g._energy_size==1.0 and state.detail=="Ожидает свободного места","unsafe growth not falsely announced as applied")
        g.energy.reset();g._sync_energy_size()
        for kind in [54,56]:
            var cell:Vector2i=found[kind][0]
            g._load_chunk(g.RunLayout.chunk_index(cell.y))
            check(g._apply_block_strike(cell,g._strike_power(false),5),"direct energy "+str(kind))
            state=g.bonus_toast.snapshot()
            if kind==54:check(state.title=="Ярость" and state.detail=="Урон +3 · 6 ударов" and g.energy.rage_hits==6,"rage result")
            else:check(state.title=="Щит" and state.detail=="6 ударов без износа" and g.energy.shield_hits==6,"shield result")
        g._commit_energy_pose(g.START,Vector2.ZERO)
        var invalid:Vector2i=found[55][0]
        g._load_chunk(g.RunLayout.chunk_index(invalid.y))
        var initial_pos:Vector2=g.pick.position
        g.bonus_toast.clear()
        check(not g._apply_block_strike(invalid,g._strike_power(false),5),"noncontact warp is not consumed")
        state=g.bonus_toast.snapshot()
        check(float(state.remaining)==0.0 and g.tiles.has(invalid) and g.pick.position==initial_pos,"no misleading failure label or movement")
        var valid:Vector2i=found[55][1]
        g._load_chunk(g.RunLayout.chunk_index(valid.y))
        initial_pos=g.cell_to_local(valid)+Vector2.ONE*30.0
        g._commit_energy_pose(initial_pos,Vector2(0,120))
        check(g._apply_block_strike(valid,g._strike_power(false),5),"valid warp")
        check(g.warp_vfx.active() and g.warp_vfx.has_pending_notice() and g.bonus_toast.snapshot().remaining==0.0,"warp notice waits for visual arrival")
        # More actual generated pickups while the portal is presenting: these
        # are the same authoritative strike/consume hooks, not manual toast calls.
        check(found[56].size()>1 and found[54].size()>1,"two additional real buff fixtures")
        if found[56].size()>1 and found[54].size()>1:
            for kind in [56,54]:
                var extra:Vector2i=found[kind][1]
                g._load_chunk(g.RunLayout.chunk_index(extra.y))
                check(g._apply_block_strike(extra,g._strike_power(false),5),"additional real pickup during warp "+str(kind))
        g.warp_vfx.advance(.63)
        state=g.bonus_toast.snapshot()
        var vertical:float=(g.pick.position.y-initial_pos.y)/g.CELL
        check(vertical>=2.0 and vertical<=4.0 and state.title=="Разлом" and state.detail=="Вперёд "+("%.1f"%vertical).replace(".",",")+" м · +"+str(g._last_warp_award)+" ресурсов","actual warp distance accurately shown")
        g.warp_vfx.advance(.91)
        check(g.bonus_toast.snapshot().title=="Щит","first additional actual buff still shown after Warp")
        g.warp_vfx.advance(.91)
        check(g.bonus_toast.snapshot().title=="Ярость","second additional actual buff still shown after Warp")
        g.warp_vfx.advance(.91)
        check(not g.warp_vfx.has_pending_notice(),"real burst fully delivered")

    g.bonus_toast.clear()
    var tnt:=Vector2i(-1,-1)
    for c:Vector2i in g.tiles:
        if g.tiles[c]==5:tnt=c;break
    check(tnt.x>=0,"TNT exists")
    if tnt.x>=0:
        g._apply_block_strike(tnt,g._strike_power(false),5)
        check(float(g.bonus_toast.snapshot().remaining)==0.0,"TNT never emits pickup toast")
    g._finish(false)
    check(float(g.bonus_toast.snapshot().remaining)==0.0,"finished run clears toast")
    print("BONUS TOAST HOOKS ",checks-bad,"/",checks)
    g.queue_free();await process_frame;await process_frame
    quit(1 if bad else 0)
