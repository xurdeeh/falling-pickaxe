extends SceneTree

# Source-only deterministic art bake; run in a clean baseline checkout.
# Retains the exact pixel shapes, alpha, and voxel shading of approved art.
const EXPECTED:Dictionary={"assets/workshop_r202_resources/shroomlight.png":"cf590936d4fe19eac2c101660c51ccc36f2888ddaf9ce91d8d82948075543dd8","assets/workshop_r202_resources/blackstone.png":"3accd9600199613df4d9384f271377e787e083032d7e9a78b4fc541b0acb9acb","assets/shroomlight.png":"980fa983cfc62e0be81d69a7c7755c0526db3c54d900c88ac2b5b54620a0fdcd","assets/fire_ore.png":"42542e7576c03be0a5fa20d6e593204de141bf57d1da6aad0287902488942a29","assets/blackstone.png":"177d40bc7015a82b9556c3d1927a4c1535ce271c850bcab39a88c62044de69d4","assets/workshop_r202_resources/fire_ore.png":"09ca04a34b7091c59ce7a8e2c50723daf6c82c488905aa65112d3d93502193bf"}
func raw(path:String)->Image:
    var im:=Image.new()
    if im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:return null
    im.convert(Image.FORMAT_RGBA8)
    return im
func _initialize()->void:
    # Refuse repeat edits or another asset revision.
    for path:String in EXPECTED:
        if FileAccess.get_sha256("res://"+path)!=EXPECTED[path]:
            push_error("Not the approved input art: "+path);quit(1);return
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/cracks/dark"))!=OK:quit(1);return
    for k in range(1,11):
        var im:=raw("res://assets/cracks/crack_stage_%02d.png"%k)
        if im==null:quit(1);return
        for y in range(im.get_height()):
            for x in range(im.get_width()):
                var c:=im.get_pixel(x,y)
                # Preserve the exact original dark fissure and alpha. Only its
                # authored grey bevel becomes a cool warm-neutral light edge.
                if c.a>0 and c.r>.2:
                    im.set_pixel(x,y,Color8(183,176,168,roundi(c.a*255)))
        if im.save_png("res://assets/cracks/dark/crack_stage_%02d.png"%k)!=OK:quit(1);return
    for path:String in EXPECTED:
        var im:=raw("res://"+path)
        if im==null:quit(1);return
        var stem:=path.get_file().get_basename()
        for y in range(im.get_height()):
            for x in range(im.get_width()):
                var c:=im.get_pixel(x,y)
                if c.a<=0:continue
                match stem:
                    "blackstone":
                        # Slightly warmer charcoal than cool blue slate.
                        c.r=minf(1,c.r*1.04);c.g*=.865;c.b*=.80
                    "fire_ore":
                        # Brighten existing warm vein/bevel pixels, no new ore
                        # silhouette, geometry, or separately drawn marks.
                        if c.r>c.g*1.20:
                            var boost:=.078*(.30+.70*smoothstep(.15,.64,c.r))
                            c.r=minf(1,c.r+boost);c.g=minf(1,c.g+boost*.38);c.b=minf(1,c.b+boost*.14)
                    "shroomlight":
                        # Retain golden glow but distinguish coral mushroom
                        # pores from the yellower glowstone's small nuggets.
                        var weight:=.68+.32*smoothstep(.30,.87,c.r)
                        c.r=minf(1,c.r+.014*weight);c.g=maxf(0,c.g-.048*weight);c.b=minf(1,c.b+.105*weight)
                im.set_pixel(x,y,c)
        if im.save_png("res://"+path)!=OK:quit(1);return
        print("BAKE ",path," ",FileAccess.get_sha256("res://"+path))
    print("10 crack variants + 6 precise art adjustments, all source-only")
    quit()