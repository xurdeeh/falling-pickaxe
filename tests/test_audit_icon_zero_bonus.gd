extends SceneTree
# Audit fixes: capture the real Collection renderer's texture/geometry dispatch,
# verify all other atlas badge crops and all rank bonuses preserve the contract.
const Book=preload("res://scripts/collection.gd")
const Base=preload("res://scripts/base_view.gd")
const Defs=preload("res://scripts/base_defs.gd")
const ApprovedWorkbench="res://assets/workshop_ui_glyphs/craft.png"
const Aliases={"collector50":"collector","echo_craft":"arsenal","echo_max":"all","endless280":"deep","restoration40":"workshop"}
const Ids=[
    "start","miner","explore","surface","ten","trophy","upgrade","blast","digger","diamond",
    "prospector","master","deep","smith","boom","fifty","rare","workshop","fire","lava",
    "haul","hundred","route","expert","void","stone","float","arsenal","conquer",
    "collector","all","bedrock","palette","crystals","lights","tears","souls",
    "plant","portal","triple","fireworks","collector50","echo_craft","echo_max","endless280","restoration40"
]
const ExceptionalCrops={
    "trophy":Rect2(10,267,240,240),"prospector":Rect2(0,512,271,242),
    "master":Rect2(277,511,210,247),"smith":Rect2(756,511,228,237),
    "boom":Rect2(990,510,260,243),"fifty":Rect2(0,758,258,237),
    "workshop":Rect2(493,759,253,239),"route":Rect2(482,1006,264,243),
    "expert":Rect2(747,1005,244,241),"void":Rect2(997,1005,250,242),
    "collector":Rect2(4,330,322,275),"all":Rect2(333,315,280,300)
}
class PaintRecorder:
    extends RefCounted
    var calls:Array=[]
    func draw_texture_rect(tex:Texture2D,rect:Rect2,_tile:bool)->void:
        calls.append({"texture":tex,"rect":rect,"source":Rect2(Vector2.ZERO,tex.get_size())})
    func draw_texture_rect_region(tex:Texture2D,rect:Rect2,source:Rect2)->void:
        calls.append({"texture":tex,"rect":rect,"source":source})
var checks:=0
var bad:=0
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL "+what)
func _initialize()->void:
    run.call_deferred()
func percent(tenths:int)->String:
    return "%d,%d"%[tenths/10,tenths%10] if tenths%10 else str(tenths/10)
func run()->void:
    var book=Book.new()
    ck(book.ICON_IDS==Ids,"45 badge identities preserved")
    var c=PaintRecorder.new()
    var center:=Vector2(80,120)
    var side:=84.0
    for id:String in Ids:
        c.calls.clear()
        book._icon(c,id,center,side)
        ck(c.calls.size()==1,id+" exactly one glyph")
        if c.calls.size()!=1:continue
        var draw:Dictionary=c.calls[0]
        var tex:Texture2D=draw.texture
        var dest:Rect2=draw.rect
        var src:Rect2=draw.source
        ck(dest.get_center().is_equal_approx(center) and is_equal_approx(maxf(dest.size.x,dest.size.y),side),id+" original center and size")
        if id=="upgrade":
            ck(tex.resource_path==ApprovedWorkbench,"На пробу uses the already-approved workbench, not an anvil atlas crop")
            ck(src==Rect2(Vector2.ZERO,tex.get_size()),"upgrade draws the entire workbench glyph")
            continue
        var alias:String=Aliases.get(id,id)
        ck(book.badge_icon_id(id)==alias,id+" original alias identity")
        var index:=Ids.find(alias)
        var extra:=index>=25
        var atlas:Texture2D=Book.EXTRA_ICONS if extra else Book.ICONS
        var cols:=4 if extra else 5
        if extra:index-=25
        var cell:=atlas.get_width()/float(cols)
        var original:Rect2=ExceptionalCrops.get(alias,Rect2(Vector2(index%cols,floori(index/float(cols)))*cell,Vector2.ONE*cell))
        ck(tex==atlas and src==original,id+" original atlas/crop")
    var v=Base.new()
    for id:String in ["forge","lift","repair","storage"]:
        v.selected=id
        for rank in 11:
            var expected:=""
            match id:
                "forge":expected=("%s%s%% износа в Бездонной шахте"%["−" if rank>0 else "",percent(rank*6)])
                "lift":expected=("%s%s%% прочности в Бездонной шахте"%["+" if rank>0 else "",percent(rank*4)])
                "repair":expected=("Ремонт: %s%% в Бездонной шахте"%percent(150+rank*5))
                "storage":expected="Обмен откроется с 1 ранга" if rank==0 else "Обмен: 10 блоков за %d"%Defs.exchange_cost(rank,10)
            ck(v._bonus(rank)==expected,id+" exact current rank "+str(rank))
            var next:=rank+1
            var future:=""
            if rank<10:
                match id:
                    "forge":future="Износ −%s%%"%percent(next*6)
                    "lift":future="Прочность +%s%%"%percent(next*4)
                    "repair":future="Ремонт %s%%"%percent(150+next*5)
                    "storage":future="10 блоков за %d"%Defs.exchange_cost(next,10)
            ck(v.upgrade_bonus_text(id,rank)==future,id+" unchanged D future rank "+str(rank))
    print("Audit icon/zero-bonus contract %d/%d"%[checks-bad,checks])
    quit(1 if bad else 0)
