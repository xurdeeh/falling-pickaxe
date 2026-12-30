extends RefCounted
## Dark-material-only alternate fracture bevel; all textures are imported
## once at script load, no image access, generation or decompression in draw.
const DARK_MATERIALS:=[1,15,18,38,50] # slate, obsidian, blackstone, crying obsidian, abyss stone
const TEXTURES:=[
    preload("res://assets/cracks/dark/crack_stage_01.png"),
    preload("res://assets/cracks/dark/crack_stage_02.png"),
    preload("res://assets/cracks/dark/crack_stage_03.png"),
    preload("res://assets/cracks/dark/crack_stage_04.png"),
    preload("res://assets/cracks/dark/crack_stage_05.png"),
    preload("res://assets/cracks/dark/crack_stage_06.png"),
    preload("res://assets/cracks/dark/crack_stage_07.png"),
    preload("res://assets/cracks/dark/crack_stage_08.png"),
    preload("res://assets/cracks/dark/crack_stage_09.png"),
    preload("res://assets/cracks/dark/crack_stage_10.png")
]
static func texture_for(material:int,stage:int,original:Texture2D)->Texture2D:
    if stage>=0 and stage<TEXTURES.size() and material in DARK_MATERIALS:
        return TEXTURES[stage]
    return original