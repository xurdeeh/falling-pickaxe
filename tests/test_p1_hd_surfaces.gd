extends SceneTree
# Approved P1 surfaces are native high-resolution artwork, not enlarged SD.
# The shared Temple panorama and Collection PLINTH must be left intact.
var checks:=0
var bad:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL ",label)
func _initialize()->void:run.call_deferred()
func texture(path:String,size:Vector2i,digest:String)->void:
    var tex:Texture2D=load(path)
    ck(tex!=null and Vector2i(tex.get_size())==size,"native imported size "+path)
    ck(FileAccess.get_sha256(path)==digest,"approved generated PNG identity "+path)
func run()->void:
    texture("res://assets/background_temple_surface_hd.png",Vector2i(868,1811),"332b112b38633e55e356ce11f015ae82d4ad2c525d2b5d191c21713f9f0136af")
    texture("res://assets/background_endless.png",Vector2i(887,1774),"fab7e5480e4df652fb39b6e238324688727a28f22860243624915afa51630396")
    texture("res://assets/base_restore/exchange_background_hd.png",Vector2i(915,1719),"5be2c4ce5b77423c5b6f2523e0593fff2517d51e81305476d55890193bebc804")
    ck(load("res://assets/background_temple.png").get_size()==Vector2(1024,916),"original Temple panorama untouched")
    ck(load("res://assets/collection.png").get_size()==Vector2(1536,1024),"original Collection plinth untouched")
    var g=load("res://game.tscn").instantiate()
    g.progress_path="";g.feedback_path="";g.start_in_menu=true
    root.add_child(g);await process_frame
    g.sfx.stop_all();g.feedback.set_preferences(false,false)
    var p=g.progression
    var late:Dictionary=p._normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/base-v12-before.json")))
    for id:String in late.resources:
        if id!="tnt":late.resources[id]=460
    p._state=late
    ck(p.select_world("temple"),"Temple selectable from fixture")
    g.reset_run();g.menu_open=true
    g.mobile.focus_lost=false;g.mobile.app_paused=false;g.mobile.resume_required=false
    ck(g.menu_play(),"Temple Ready native")
    await process_frame
    ck(g.active_world=="temple" and p.get_world_defs().temple.texture=="res://assets/background_temple.png","original panorama retained for progression routing")
    ck(g.bg_tex!=null and g.bg_tex.resource_path=="res://assets/background_temple_surface_hd.png","sole gameplay texture is dedicated Temple HD surface")
    ck(g.back.phase==0.0,"Temple surface phase unchanged")
    ck(g.open_main_menu(false) and g.menu_endless(),"Endless actual ready entry")
    await process_frame
    ck(g.bg_tex.resource_path=="res://assets/background_endless.png","Endless uses new standalone, gameplay replaces Temple texture")
    var dim:Vector2=g.bg_tex.get_size()
    for y in [-315.0,0.0,2000.0,10000.0]:
        var src:Rect2=g.back.endless_source(dim,y)
        ck(Rect2(Vector2.ZERO,dim).encloses(src) and is_equal_approx(src.size.aspect(),480.0/1040.0),"Endless uniform crop/overscan "+str(y))
    ck(g.open_main_menu(false),"return to menu")
    p._state.base_levels={"forge":10,"lift":10,"storage":2,"repair":10}
    ck(g.open_base() and g.base_action("base_storage"),"real storage entry")
    var v=g.front.base_view
    ck(v._exchange_body==null,"HD exchange initially released")
    ck(g.base_action("base_exchange") and v.exchange_open,"real HD exchange open")
    ck(v._exchange_body!=null and v._exchange_body.resource_path=="res://assets/base_restore/exchange_background_hd.png","dedicated HD background selected")
    ck(v._exchange_header_style.PLINTH.resource_path=="res://assets/collection.png","header and Collection still original")
    ck(g.base_action("base_back") and not v.exchange_open and v._exchange_body==null,"exchange HD released on return")
    g.queue_free();await process_frame
    print("P1 HD surfaces: ",checks-bad,"/",checks)
    quit(1 if bad else 0)
