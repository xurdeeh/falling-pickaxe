extends SceneTree
# Source-only bake of the exact approved radial gold glow. Production loads
# the lossless imported PNG; no runtime generation, readback or decompression.
func _initialize()->void:bake.call_deferred()
func bake()->void:
    var gradient:=Gradient.new()
    gradient.offsets=PackedFloat32Array([0.0,0.22,0.52,1.0])
    gradient.colors=PackedColorArray([Color(1.0,.84,.42,.64),Color(1.0,.69,.27,.39),Color(1.0,.52,.11,.14),Color(1.0,.46,.08,0)])
    var glow:=GradientTexture2D.new();glow.gradient=gradient;glow.width=192;glow.height=192
    glow.fill=GradientTexture2D.FILL_RADIAL;glow.fill_from=Vector2(.5,.5);glow.fill_to=Vector2(.5,0)
    await process_frame;await process_frame
    var image:=glow.get_image()
    if not image or image.is_empty() or image.get_size()!=Vector2i(192,192):quit(1);return
    if image.save_png("res://assets/base_restore/celebration_glow.png")!=OK:quit(1);return
    print("Approved 192x192 RGBA glow saved ",FileAccess.get_sha256("res://assets/base_restore/celebration_glow.png"))
    quit()