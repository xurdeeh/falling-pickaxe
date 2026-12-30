extends RefCounted
# Test/diagnostic output only. Source ZIPs need not carry an empty directory.
static func write_json(path:String,document:Variant)->bool:
    var parent:=ProjectSettings.globalize_path(path).get_base_dir()
    var err:=DirAccess.make_dir_recursive_absolute(parent)
    if err!=OK:
        printerr("Could not create artifact directory: ",parent," (",err,")")
        return false
    var file:=FileAccess.open(path,FileAccess.WRITE)
    if file==null:
        printerr("Could not open artifact report: ",path," (",FileAccess.get_open_error(),")")
        return false
    file.store_string(JSON.stringify(document))
    file.flush()
    var ok:=file.get_error()==OK
    file.close()
    if not ok:printerr("Could not finish artifact report: ",path)
    return ok
