extends RefCounted
# Absolute cell journal. Untouched chunks cost zero; changed chunks use 128
# packed int32 cells. No scene nodes or per-cell Dictionary retained offscreen.
const Layout=preload("res://scripts/run_layout.gd")
var chunks:Dictionary={}
func clear()->void:chunks.clear()
func value(cell:Vector2i)->int:
    var index:int=Layout.chunk_index(cell.y)
    if not chunks.has(index):return 0
    return chunks[index][Layout.cell_slot(cell)]
func destroyed(cell:Vector2i)->bool:return value(cell) in [-1,-2]
func _set_entry(cell:Vector2i,entry:int)->void:
    var index:int=Layout.chunk_index(cell.y)
    if not chunks.has(index):
        var cells:=PackedInt32Array();cells.resize(128)
        chunks[index]=cells
    var cells:PackedInt32Array=chunks[index]
    cells[Layout.cell_slot(cell)]=entry
    chunks[index]=cells
func mark_destroyed(cell:Vector2i)->void:_set_entry(cell,-1)
func mark_warp_host(cell:Vector2i)->void:_set_entry(cell,-2)
func save_damage(cell:Vector2i,state:Dictionary)->void:
    if destroyed(cell):return
    var hp:int=int(state.hp);var budget:float=float(state.budget);var paid:int=int(state.paid)
    assert(hp>0 and hp<=20 and is_finite(budget) and budget>=2.0 and budget<=13.0 and budget*2.0==floor(budget*2.0) and paid>=0 and paid<=13000)
    # Store twice the budget (4..26) in the same eight bits. The journal
    # never persists across runs, and integer-priced cells decode exactly.
    _set_entry(cell,hp|(int(budget*2.0)<<8)|(paid<<16))
func damage(cell:Vector2i)->Dictionary:
    var entry:=value(cell)
    if entry<=0:return {}
    var half_units:=((entry>>8)&255)
    var budget:Variant=half_units>>1 if half_units%2==0 else float(half_units)*0.5
    return {"hp":entry&255,"budget":budget,"paid":(entry>>16)&65535}
