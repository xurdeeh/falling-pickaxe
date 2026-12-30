extends SceneTree
# Validate output utility on a fresh synthetic directory, and failure when a
# file is present where its parent directory should be. No game/user profile.
const Writer=preload("res://tests/artifact_writer.gd")
var checks:=0
var bad:=0
func ck(ok:bool,what:String)->void:
    checks+=1
    if not ok:bad+=1;printerr("FAIL: ",what)
func _initialize()->void:
    var root_:="user://artifact-writer-%d"%Time.get_ticks_usec()
    var path:=root_+"/nested/report.json"
    ck(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root_)),"fresh parent is absent")
    var expected:={"exact":[1,2],"message":"тест"}
    ck(Writer.write_json(path,expected),"mkdir+first write")
    var actual:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
    # Godot JSON decodes numbers as float; compare their exact values.
    ck(actual is Dictionary and actual.get("message","")=="тест" and actual.get("exact",[])==[1.0,2.0],"exact JSON content")
    ck(Writer.write_json(path,{"second":true}),"existing nested dir accepts next report")
    ck(JSON.parse_string(FileAccess.get_file_as_string(path))=={"second":true},"exact replacement content")
    var parent_is_file:=root_+"/not-a-directory"
    var f:=FileAccess.open(parent_is_file,FileAccess.WRITE);f.store_string("sentinel");f.close()
    ck(not Writer.write_json(parent_is_file+"/report.json",{}),"unusable parent fails without null dereference")
    ck(FileAccess.get_file_as_string(parent_is_file)=="sentinel","failed write preserves existing sentinel")
    print("Stage8 artifact writer ",checks-bad,"/",checks)
    quit(1 if bad>0 else 0)
