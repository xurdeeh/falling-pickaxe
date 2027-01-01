extends SceneTree
# Native collection navigation on actual game scene, isolated model only.
var checks:=0
var bad:=0
var stamp:=1000
var g
func ck(ok:bool,msg:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",msg)
func _initialize()->void:_run.call_deferred()
func tap_pos(pos:Vector2)->void:
    stamp+=200
    var e=InputEventScreenTouch.new()
    e.position=pos;e.index=0;e.pressed=true
    g.mobile.handle_event(e,stamp)
    e=InputEventScreenTouch.new();e.position=pos;e.index=0;e.pressed=false
    g.mobile.handle_event(e,stamp+80)
func tap_key(book,id:String)->void:
    var rect:Rect2=book._hits().get(id,Rect2())
    ck(rect.has_area(),id+" visible target")
    if not rect.has_area():return
    var local:Vector2=book.fit(g.mobile.safe_area)*rect.get_center()
    ck(g.tap_target(local)==id,id+" exclusive native route")
    tap_pos(local)
func _run()->void:
    g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var book=g.front.collection
    var state:Dictionary=g.progression.snapshot()
    var records_api:bool=book.has_method("pick_record_rows") and book.has_method("badge_icon_id") and book.has_method("badge_is_secret")
    ck(records_api,"actual pick records and achievement icon routing APIs")
    tap_pos(g.front.menu_action_rect("collection",g.mobile.safe_area).get_center())
    ck(book.opened and g.menu_open,"real menu action opens Collection")
    tap_key(book,"tab2")
    ck(book.tab==2 and book.get("stats_page")==0,"Statistics initially page 1")
    ck(book._hits().has("prev") and book._hits().has("next"),"existing style page navigation targets")
    for safe:Rect2 in [Rect2(0,0,480,1040),Rect2(24,60,432,920),Rect2(40,100,400,840)]:
        g.mobile.safe_area=safe
        g.mobile.gesture.invalidate_active()
        if book._hits().has("next"):
            tap_key(book,"next")
            ck(book.get("stats_page")==1,"actual next to personal depths")
            tap_key(book,"next")
            ck(book.get("stats_page")==0,"native pagination wraps")
            tap_key(book,"prev")
            ck(book.get("stats_page")==1,"previous wraps")
            tap_key(book,"prev")
            ck(book.get("stats_page")==0,"previous returns overall")
        for id:String in ["prev","next","back","tab0","tab1","tab2","tab3","tab4"]:
            var r:Rect2=book._hits().get(id,Rect2())
            if not r.has_area():continue
            var t:Transform2D=book.fit(safe)
            ck(safe.encloses(Rect2(t*r.position,t.basis_xform(r.size))),id+" entirely in safe viewport")
    g.mobile.safe_area=Rect2(0,0,480,1040)
    g.mobile.gesture.invalidate_active()
    if book._hits().has("next"):
        tap_key(book,"next")
        tap_key(book,"tab1")
        tap_key(book,"tab2")
        ck(book.get("stats_page")==1,"keep Statistics page across tabs")
    if records_api:
        var rows:Array=book.pick_record_rows()
        ck(rows.size()==10,"all ten permanent tool rows")
        for r:Dictionary in rows:
            ck(r.value=="—",r.id+" fresh record unknown, not invented")
            if r.id=="legendary":
                ck(r.name=="Неизвестная кирка" and r.texture==null,"hidden Legendary identity")
            else:ck(r.texture is Texture2D and r.name==String(g.progression.Defs.TOOLS[r.id].name),"native named glyph "+r.id)
        # Fill only the read-only UI profile view to exercise display edge cases;
        # committed records/migration are covered by separate model tests.
        book.profile.tool_records={}
        for id:String in g.progression.Defs.TOOLS:book.profile.tool_records[id]=0
        book.profile.tool_records.wood=47
        book.profile.tool_records.stone=91
        rows=book.pick_record_rows()
        ck(rows[0].value=="47 м" and rows[1].value=="—","known owned depth; locked tool stays unknown")
        book.profile.tools.stone.owned=true
        ck(book.pick_record_rows()[1].value=="91 м","permanent Stone record independent of equipped")
        book.profile.tools.void.owned=true
        book.profile.tools.void.durability_rank=6;book.profile.tools.void.efficiency_rank=6;book.profile.tools.void.mastery_rank=6
        book.profile.worlds.temple=true
        for id:String in g.progression.Artifacts.ITEMS:book.profile.collection.artifacts[id]={"attempts":1,"depth":g.progression.Artifacts.ITEMS[id].min}
        rows=book.pick_record_rows()
        ck(rows[-1].name=="Эхо глубин" and rows[-1].texture is Texture2D and rows[-1].value=="—","exact reveal gate, no historical invented record")
        book.profile.tools.legendary.owned=true
        book.profile.tool_records.legendary=320
        rows=book.pick_record_rows()
        ck(rows[-1].value=="320 м" and rows[0].value=="47 м","actual display of saved values without model writes")
        for r:Dictionary in rows:
            ck(r.texture==book.pick_record_rows()[rows.find(r)].texture,"retained native texture "+r.id)
        var aliases={"collector50":"collector","echo_craft":"arsenal","echo_max":"all","endless280":"deep","restoration40":"workshop"}
        for id:String in aliases:
            ck(id in book.ICON_IDS and book.badge_icon_id(id)==aliases[id],"new achievement retains unique id with native art "+id)
        ck(not book.badge_is_secret(["Эхо глубин","Создай",0,1,"echo_craft"]),"known Echo achievement revealed with legitimate gates")
        book.profile=state.duplicate(true)
        ck(book.badge_is_secret(["Эхо глубин","Создай",0,1,"echo_craft"]) and book.badge_is_secret(["Легендарный мастер","Прокачай",0,12,"echo_max"]),"before gates Echo achievements keep mystery")
    tap_key(book,"tab1")
    var badges:Array=book.achievements()
    ck(badges.size()==60,"45 legacy plus 15 new achievements")
    if badges.size()==60:
        for i in range(8):tap_key(book,"next")
        ck(book.badge_page==8,"ninth existing-style badge page")
        var seq:=["collector50","echo_craft","echo_max","endless280","restoration40"]
        for i in range(5):ck(badges[40+i][4]==seq[i],"appended exact id order")
        for i in [9,10,11,0]:
            tap_key(book,"next");ck(book.badge_page==i,"appended page and twelve-page wrap")
        tap_key(book,"prev");ck(book.badge_page==11,"previous final page")
    tap_key(book,"tab2")
    ck(g.mobile.handle_back_request(false) and not book.opened and g.menu_open,"Android Back from Statistics preserves existing main route")
    tap_pos(g.front.menu_action_rect("collection",g.mobile.safe_area).get_center())
    tap_key(book,"tab2")
    ck(book.get("stats_page")==0,"reopen resets page 1")
    ck(g.progression.snapshot()==state and not g.progression.active(),"all browsing read-only")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free();await process_frame
    OS.delay_msec(250);await process_frame
    print("Collection pick records native ",checks-bad,"/",checks)
    quit(1 if bad else 0)
