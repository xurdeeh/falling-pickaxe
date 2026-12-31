extends SceneTree
# Original image assets plus actual native screen model, no disk profile.
const Scene=preload("res://scripts/base_scene.gd")
const Menu=preload("res://scripts/main_menu_ui.gd")
const AREAS:=[Rect2(0,0,480,1040),Rect2(18,65,444,915),Rect2(55,160,370,700),Rect2(60,185,360,600),Rect2(80,295,320,450)]
var checks:=0
var bad:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;print("FAIL ",label)
func geometry(v,tag:String)->void:
    for safe in AREAS:
        var l:Dictionary=v.layout(safe)
        check(safe.encloses(l.panel),tag+" entire panel enclosed")
        var hits:Dictionary=l.hits
        for id:String in hits:
            var r:Rect2=hits[id]
            check(safe.encloses(r) and v.target(r.get_center(),safe)==id,tag+" actionable geometry "+id)
            for other:String in hits:
                if id<other:check(not r.intersects(hits[other]),tag+" exclusive "+id+" / "+other)
func art()->void:
    # Each source frame is actual painted physical geometry, not a rank
    # number. Independent unique crop hashes and major-stage pixel change.
    for id:String in Scene.ORDER:
        var path:="res://assets/base_restore/%s.png"%id
        var raw:=Image.new()
        check(raw.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK,id+" exact source readable")
        check(raw.get_size()==Vector2i(Scene.atlas_size(id)),id+" tight native HD 4×3 atlas")
        var imported:Texture2D=load(path)
        check(imported.get_size()==Scene.atlas_size(id),id+" imported native dimensions")
        var seen:Dictionary={}
        var prior:Image
        for rank in range(11):
            var source:=Scene.sprite_source(id,rank)
            var img:=raw.get_region(Rect2i(source))
            var bytes:=img.get_data()
            var digest:=bytes.hex_encode().sha256_text()
            check(Rect2(Vector2.ZERO,Vector2(raw.get_size())).encloses(source) and not seen.has(digest) and img.get_used_rect().has_area(),id+" physically different sprite "+str(rank))
            seen[digest]=true
            if rank in [0,3,6,10]:
                if prior!=null:
                    var diff:=0
                    var old:=prior.get_data()
                    for i in range(0,bytes.size(),4):
                        if bytes[i]!=old[i] or bytes[i+1]!=old[i+1] or bytes[i+2]!=old[i+2] or bytes[i+3]!=old[i+3]:diff+=1
                    check(diff>1000,id+" major restoration visibly changes >1000 physical pixels "+str(rank))
                prior=img
    var cave:Texture2D=load("res://assets/base_restore/cavern.png")
    check(cave.get_size()==Vector2(940,1028),"literal A cavern dimensions/native aspect")
    var markers:Texture2D=load("res://assets/base_restore/markers.png")
    check(markers.get_size()==Vector2(288,88),"four independently drawn original wrench sprites")
    var thumbnails:Texture2D=load("res://assets/base_restore/thumbnails.png")
    check(thumbnails.get_size()==Vector2(1328,1212),"44 original clean rank miniatures")
    var thumb_raw:=Image.new()
    check(thumb_raw.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/base_restore/thumbnails.png"))==OK,"clean detail atlas source readable")
    for id:String in Scene.ORDER:
        var seen:Dictionary={}
        for rank in range(11):
            var source:=Scene.thumbnail_source(id,rank)
            var img:=thumb_raw.get_region(Rect2i(source))
            var digest:=img.get_data().hex_encode().sha256_text()
            check(Rect2(Vector2.ZERO,Vector2(thumb_raw.get_size())).encloses(source) and img.get_used_rect().has_area() and not seen.has(digest),"actual distinct clean detail "+id+" rank "+str(rank))
            seen[digest]=true
    var scene_rect:=Rect2(8,132,424,424.0*514.0/470.0)
    for id:String in Scene.ORDER:
        check(Scene.module_rect(id,scene_rect).encloses(Scene.marker_rect(id,scene_rect)),"actual wrench within matching hit")
        check(is_equal_approx(Scene._map(Scene.PATCHES[id],scene_rect).size.aspect(),(Scene.PATCHES[id] as Rect2).size.aspect()),"no source distortion")
func run()->void:
    art()
    var g=load("res://game.tscn").instantiate();g.progress_path="";g.feedback_path=""
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression;var v=g.front.get("base_view")
    check(v!=null,"dedicated native base screen")
    if v!=null:
        check(not v.opened and not g.open_base(),"fresh profile locked")
        for safe in AREAS:
            check(g.front.main_menu_layout(safe).hits==Menu.layout(safe).hits and not g.front.menu_action_rect("base",safe).has_area(),"all original geometry unchanged when locked")
        var late:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
        for id:String in late.resources:
            if id!="tnt":late.resources[id]=1000000
        p._state=late;g.reset_run();g.menu_open=true
        for safe in AREAS:
            var hit:Rect2=g.front.menu_action_rect("base",safe)
            var content:Dictionary=g.front.menu_button_content("base",safe)
            check(hit.has_area() and safe.encloses(hit) and content.record=="Восстановлено: 0/40","separate actual base card")
            var menu_l:Dictionary=g.front.main_menu_layout(safe)
            check(not (menu_l.title as Rect2).intersects(hit) and not g.front.menu_notice_rect(safe).intersects(hit),"real title / notice never cover the new card")
            if not content.is_empty():
                check(content.visual.encloses(content.icon) and content.visual.encloses(content.text_rect) and content.visual.encloses(content.record_rect),"base title/record contain")
                check(not content.text_rect.intersects(content.record_rect) and not content.icon.intersects(content.record_rect),"base label and glyph disjoint")
            for id:String in ["play","endless","settings","workshop","collection"]:
                check(not hit.intersects(g.front.menu_action_rect(id,safe)),"base separate from "+id)
        var empty:Dictionary=p.snapshot()
        check(g.open_base() and v.opened and p.snapshot()==empty,"entering base never spends")
        geometry(v,"restoration")
        # Exact material chips are passive; touching cannot open a modal
        # or spend. The no-tooltip request leaves Back returning normally.
        var before_chips:Dictionary=p.snapshot()
        var transform:Transform2D=v.layout(AREAS[0]).transform
        for card:Dictionary in v.cost_cards(g):
            var point:Vector2=transform*(card.rect as Rect2).get_center()
            check(v.target(point,AREAS[0]).is_empty() and g.tap_target(point)=="blocked","passive cost chip no hit")
            check(not g.base_action("base_cost_"+String(card.id)),"forged old tooltip action rejected")
            check(card.needed==p.base_next_cost("forge")[card.id] and card.have==before_chips.resources[card.id],"exact price and shortage input")
        check(p.snapshot()==before_chips and g.base_action("base_back") and not g.base_open(),"no hidden modal, Back exits base")
        check(g.open_base() and p.snapshot()==before_chips,"re-open base no debit")
        check(g.front._fitting_size(g.front.HEALTH_FONT,"2470",24,67.0)>=20,"large exact amount fits mockup card")
        # Selected actual module, 10 paid improvements, never hidden rank cap.
        for id:String in Scene.ORDER:
            check(g.base_action("base_"+id) and v.selected==id,"select actual "+id)
            if id=="storage":check(not v.action_rect("base_exchange",AREAS[0]).has_area(),"exchange locked at storage 0")
            for rank in range(10):
                var before:Dictionary=p.snapshot()
                var cost:Dictionary=p.base_next_cost(id)
                var cards:Array=v.cost_cards(g)
                check(cards.size()==cost.size(),"one card per recipe item")
                var cells:Array[Rect2]=[]
                for card in cards:
                    var box:Rect2=card.rect
                    check(Rect2(19,750,402,140).encloses(box),"materials fit between bonus and actions")
                    check(card.have==before.resources[card.id] and card.needed==cost[card.id],"available and required amounts")
                    for other in cells:check(not box.intersects(other),"material cards do not overlap")
                    cells.append(box)
                check(v.action_rect("base_upgrade",AREAS[0]).has_area() and cost.size()>=3 and cost.size()<=5,id+" actual costs at rank "+str(rank))
                check(g.base_action("base_upgrade") and int(p.base_levels()[id])==rank+1 and v.status_ok,id+" valid paid upgrade")
                for mat:String in cost:before.resources[mat]-=cost[mat]
                before.base_levels[id]+=1
                if before.base_levels=={"forge":10,"storage":10,"lift":10,"repair":10}:before.unread_achievements.restoration40=true
                check(before==p.snapshot(),"only expected debit, rank and final restoration notification")
            check(not v.action_rect("base_upgrade",AREAS[0]).has_area(),id+" max level no hidden upgrade")
        check(p.base_levels()=={"forge":10,"storage":10,"lift":10,"repair":10},"40/40 complete")
        check(g.base_action("base_storage") and g.base_action("base_exchange") and v.exchange_open,"storage opens actual exchange")
        geometry(v,"exchange")
        for _i in range(p.base_exchange_options().size()):
            var pair:Dictionary=v._pair(g)
            check(pair.from!=pair.to and p.BaseDefs.exchange_pair(pair.from,pair.to),"same world distinct eligible")
            var n:int=v._choices(g).size()
            for j in range(n):
                check(g.base_action("base_choose_from"),"select From directly")
                var cells:Array=v.exchange_grid(g)
                check(cells.size()==n,"all common choices visible")
                var from_cell:Dictionary=cells[j]
                if from_cell.enabled:
                    check(g.base_action(from_cell.action) and v._pair(g).from==from_cell.id and v._pair(g).from!=v._pair(g).to,"direct From skips disabled To")
                else:check(not g.base_action(from_cell.action),"same To disabled")
                check(g.base_action("base_choose_to"),"select To directly")
                cells=v.exchange_grid(g)
                var to_cell:Dictionary=cells[(j+1)%n]
                if to_cell.enabled:
                    check(g.base_action(to_cell.action) and v._pair(g).to==to_cell.id and v._pair(g).from!=v._pair(g).to,"direct To skips disabled From")
                else:check(not g.base_action(to_cell.action),"same From disabled")
            check(g.base_action("base_world_next"),"cycle actual common group")
        check(g.base_action("base_qty_10") and v.quantity==10,"explicit output quantity")
        var before:Dictionary=p.snapshot()
        check(g.base_action("base_exchange_review") and not v.confirmation.is_empty() and p.snapshot()==before,"review is intent, no debit")
        geometry(v,"confirmation")
        check(not v.action_rect("base_world_next",AREAS[0]).has_area() and not v.action_rect("base_exchange_review",AREAS[0]).has_area(),"exclusive modal")
        check(g.base_action("base_exchange_cancel") and v.confirmation.is_empty() and p.snapshot()==before,"cancel never debits")
        check(g.base_action("base_exchange_review"),"open second confirmation")
        var intent:Dictionary=v.confirmation.duplicate(true)
        check(intent.qty==10 and intent.debit==50 and intent.rank==10,"exact selected maximum warehouse rate")
        check(g.base_action("base_exchange_commit") and v.confirmation.is_empty(),"commit exactly once")
        before.resources[intent.from]-=intent.debit;before.resources[intent.to]+=intent.qty
        check(p.snapshot()==before and not g.base_action("base_exchange_commit"),"only selected pair debited/credited, no duplicate confirm")
        check(g.base_action("base_back") and g.base_open() and not v.exchange_open,"Back exchange returns to base")
        check(g.base_action("base_back") and not g.base_open() and g.menu_open and p.snapshot()==before,"Back base returns only to menu")
        check(g.front.menu_button_content("base",AREAS[0]).record=="Восстановлено: 40/40","actual total appears on menu")
    g.sfx.stop_all();g.feedback.set_active(false);g.queue_free()
    await process_frame;await process_frame;OS.delay_msec(150);await process_frame
    print("Base UI ",checks-bad,"/",checks);quit(0 if bad==0 else 1)
