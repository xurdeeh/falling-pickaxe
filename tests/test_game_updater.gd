extends SceneTree
const Updater = preload("res://scripts/game_updater.gd")

func _initialize() -> void:
    var u = Updater.new()
    root.add_child(u)
    u.set_menu_visible(false)
    assert(u.snapshot().state == "idle")
    assert(not u.request_download() and not u.request_install())
    u.set_menu_visible(true)
    assert(u.snapshot().state == "idle")
    var v = u.snapshot()
    v["state"] = "ready"
    assert(u.snapshot().state == "idle")
    u.cancel_download()
    u.dismiss()
    u.set_menu_visible(false)
    u.free()
    print("OK: non-Android updater disabled; no network and no install.")
    quit()
