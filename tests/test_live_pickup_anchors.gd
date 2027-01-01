extends "res://tests/test_tool_ability_game.gd"
# Real native rigidbody, camera and rendered CanvasLayer. Only the contact cell
# is selected deterministically; collection, timers and movement are production.
func _run()->void:
    var frame_size:=OS.get_environment("PICKUP_ANCHOR_SIZE")
    if not frame_size.is_empty():
        var dims:=frame_size.split("x")
        root.borderless=true;root.max_size=Vector2i(8192,8192)
        root.size=Vector2i(int(dims[0]),int(dims[1]))
        await process_frame;await process_frame
        check(root.size==Vector2i(int(dims[0]),int(dims[1])),"exact device viewport")
    root.content_scale_size=Vector2i(480,1040)
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
    var snap_prefix:=OS.get_environment("PICKUP_ANCHOR_CAPTURE")
    for kind in [53,54,55,56,43,44]:
        var g=init_game()
        g.progression._state.seed_salt="energy-0537-B".sha256_text().substr(0,32);g.reset_run()
        g.feedback.set_preferences(false,false);g.sfx.set_enabled(false)
        g.mobile.focus_lost=false;g.mobile.app_paused=false;g.mobile.resume_required=false
        g.drop();g.set_physics_process(true)
        var cell:=C
        if kind==55:
            # v3 accepts only a generated portal with its certified solid landing
            # and actual entry pose. Never forge a portal in an ordinary tile.
            cell=Vector2i(-1,-1)
            for pair in range(12):
                for candidate:Vector2i in g.layout.energy_overlay(pair):
                    if g.layout.energy_overlay(pair)[candidate]!=55:continue
                    g._load_chunk(g.RunLayout.chunk_index(candidate.y))
                    g._commit_energy_pose(g.cell_to_local(candidate)+Vector2.ONE*30.0,Vector2(0,120))
                    if g._prepare_energy_warp(candidate)==Vector2.INF:continue
                    cell=candidate
                    break
                if cell.x>=0:break
            check(cell.x>=0,"certified generated v3 portal")
            if cell.x<0:
                dispose(g);await process_frame;continue
            g.camera_y=maxf(0.,g.absolute_pick_y()-568.)-g.row_offset*g.CELL
            g.render_camera_abs=g.absolute_camera_y()
            g.camera.position.y=g.visual_camera_y();g.camera.force_update_scroll()
        else:put(g,C,kind)
        check(hit(g,cell),"real strike / kind "+str(kind))
        if kind==55:
            check(g.warp_vfx.active() and g.warp_vfx.has_pending_notice() and g.bonus_toast.snapshot().remaining==0.,
                "warp toast waits for actual arrival")
            for frame in 100:
                if g.bonus_toast.snapshot().remaining>0.:break
                await process_frame
            check(not g.warp_vfx.active() and g.bonus_toast.snapshot().remaining>0. and g.bonus_toast.snapshot().title=="Разлом",
                "actual portal receipt produces the arrival toast")
        var title:String=g.bonus_toast.snapshot().title
        var low:=INF;var high:=-INF;var count:=0
        var cam_low:=INF;var cam_high:=-INF;var pick_low:=INF;var pick_high:=-INF
        var snap_first:=false;var snap_second:=false
        for frame in 110:
            await process_frame
            var data:Dictionary=g.bonus_toast.snapshot()
            if data.title!=title:break
            if not data.visible or data.opacity<.85:continue
            var screen:Transform2D=root.get_final_transform()*g.bonus_toast.get_global_transform_with_canvas()
            var center:Vector2=screen*data.rect.get_center()
            low=minf(low,center.y);high=maxf(high,center.y);count+=1
            var py:float=g.front.presented_pick_screen_position().y
            pick_low=minf(pick_low,py);pick_high=maxf(pick_high,py)
            cam_low=minf(cam_low,g.visual_camera_y());cam_high=maxf(cam_high,g.visual_camera_y())
            if kind==53 and not snap_prefix.is_empty() and (not snap_first or (frame>=58 and not snap_second)):
                if DisplayServer.get_name()!="headless":
                    var image:=root.get_texture().get_image()
                    if image!=null and not image.is_empty():
                        image.save_png(snap_prefix+("_b.png" if snap_first else "_a.png"))
                        if snap_first:snap_second=true
                        snap_first=true
        print("ANCHOR kind=",kind," window=",root.size," samples=",count," screen_y=",low,"..",high," pick_motion=",pick_high-pick_low," camera_motion=",cam_high-cam_low)
        check(count>=12 and pick_high-pick_low>10 and cam_high-cam_low>1,"sample meaningful physics/camera motion / "+str(kind))
        check(high-low<.01,"pixel-stable toast throughout read time / "+str(kind))
        var safe:Rect2=g.front._safe()
        g.energy.collect(54);g.energy.collect(56)
        var nominal:Rect2=g.front.active_bonus_badges_snapshot(safe).rect
        check(nominal.has_area() and safe.encloses(nominal) and not nominal.intersects(g.front.ability_rect(safe)),"bottom badges fit and clear the ability touch area")
        var original_camera:float=g.visual_camera_y()
        var cross:Vector2=nominal.get_center()+Vector2(0,original_camera)
        g._commit_energy_pose(cross,Vector2.ZERO)
        var contested:Rect2=g.front.active_bonus_badges_snapshot(safe).rect
        check(contested==nominal,"bottom badges steady when tool and HP cross")
        dispose(g)
        for i in 4:await process_frame
    print("LIVE PICKUP ANCHORS ",n-bad,"/",n)
    quit(1 if bad else 0)
