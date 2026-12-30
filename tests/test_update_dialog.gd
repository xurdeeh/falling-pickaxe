extends SceneTree
# Modal helper has no network, installer or profile side effects. Statuses are
# synthetic backend snapshots, while exact layout and hit tests are production.
var checks:=0
var failed:=0
var dialog
const SAFE:=Rect2(0,0,480,1040)
func check(ok:bool,msg:String)->void:
    checks+=1
    if not ok:
        failed+=1
        printerr("FAIL: ",msg)
func snap(state:String,reason:="")->Dictionary:
    return {"state":state,"version":"0.5.29","notes":"Активные способности кирок\nКоллекция из верстака и итогов\nУлучшения интерфейса","size_bytes":1000000,"received_bytes":420000,"reason":reason}
func _initialize()->void:_run.call_deferred()
func action_center(layout:Dictionary,key:String)->Vector2:
    for button in layout.get("buttons",[]):
        if button.action==key:return button.visual.get_center()
    return Vector2(-1,-1)
func check_actions(s:Dictionary,expected:Array,safe:Rect2=SAFE)->void:
    var layout:Dictionary=dialog.layout(safe,s)
    var panel:Rect2=layout.get("panel",Rect2())
    check(panel.has_area() and safe.encloses(panel),"panel fully inside safe: "+s.state+str(safe))
    var got:Array=[]
    for b in layout.get("buttons",[]):
        got.append(b.action)
        check(panel.encloses(b.visual) and panel.encloses(b.hit) and b.hit.encloses(b.visual),"visual and touch bounds valid: "+b.action)
        check(dialog.target(safe,b.visual.get_center(),s)==b.action,"exact tap dispatch: "+b.action)
        check(b.hit.size.y>=48.0 or safe.size.y<260 or safe.size.x<260,"touch target tall enough: "+b.action)
    check(got==expected,"actions for "+s.state+"/"+s.reason+": "+str(got))
    for point in [safe.position,safe.end-Vector2.ONE,panel.position+Vector2(12,12),panel.get_center()-Vector2(0,20)]:
        check(dialog.target(safe,point,s)=="update_blocked","non-action modal tap consumed for "+s.state)
func _run()->void:
    var path:="res://scripts/update_dialog.gd"
    if not ResourceLoader.exists(path):
        check(false,"approved update dialog and modal hit-test API not implemented")
        print("Update dialog: %d/%d"%[checks-failed,checks])
        quit(1)
        return
    dialog=load(path).new()
    for state in ["idle","checking","offline",""]:
        var hidden:Dictionary=snap(state)
        check(not dialog.visible(state),"silent state hidden: "+state)
        check(dialog.target(SAFE,SAFE.get_center(),hidden)=="" and dialog.back_action(hidden)=="","silent state does not consume normal menu")
    var states:=["available","downloading","verifying","ready","permission","installing","error"]
    var actions:=[["update_dismiss","update_download"],["update_cancel"],["update_cancel"],["update_dismiss","update_install"],["update_dismiss","update_permission"],[],["update_dismiss","update_download"]]
    var backs:=["update_dismiss","update_cancel","update_cancel","update_dismiss","update_dismiss","update_blocked","update_dismiss"]
    for i in states.size():
        var s:Dictionary=snap(states[i],"network" if i==6 else "")
        check(dialog.visible(s.state),"explicit state visible: "+s.state)
        check_actions(s,actions[i])
        check(dialog.back_action(s)==backs[i],"Back stays inside modal: "+s.state)
    for reason in ["integrity","storage","install"]:
        check_actions(snap("error",reason),["update_dismiss","update_download"])
    check_actions(snap("error","incompatible"),["update_dismiss"])
    check_actions(snap("error","unrecognised"),["update_dismiss"])
    for safe in [Rect2(8,28,352,730),Rect2(16,54,448,960),Rect2(0,12,620,1040),Rect2(3,10,270,500),Rect2(10,12,320,250)]:
        for i in states.size():
            check_actions(snap(states[i],"network" if i==6 else ""),actions[i],safe)
    var available:Dictionary=dialog.layout(SAFE,snap("available"))
    check(available.panel==Rect2(28,355,424,330),"approved available panel geometry")
    check(available.buttons[0].visual==Rect2(53,607,181,57) and available.buttons[1].visual==Rect2(246,607,181,57),"approved available CTA geometry")
    check(available.notes==["Активные способности кирок","Коллекция из верстака и итогов","Улучшения интерфейса"],"approved three notes exact")
    check(available.title=="Доступно обновление" and available.version=="Версия 0.5.29","approved captions")
    var downloading:Dictionary=dialog.layout(SAFE,snap("downloading"))
    check(downloading.panel==Rect2(28,402,424,236) and downloading.progress==Rect2(56,512,307,28),"approved downloading geometry")
    check(downloading.percent=="42%" and is_equal_approx(downloading.ratio,.42),"download percent based on backend bytes")
    var odd:Dictionary=snap("downloading")
    odd.received_bytes=2000000
    check(dialog.layout(SAFE,odd).percent=="100%","overreport clamped")
    odd.received_bytes=-10
    check(dialog.layout(SAFE,odd).percent=="0%","negative bytes clamped")
    odd.size_bytes=0
    check(dialog.layout(SAFE,odd).percent=="—","no fabricated percent for unknown size")
    var dirty:Dictionary=snap("available")
    dirty.version="v0.5.29"
    dirty.notes="# **Исправления**\r\n- [Новые кирки](https://example.invalid/path)\n1. \u202e**Исправлена**\tшахта\u0007\n~~Длинный~~ текст "+("очень длинный абзац ".repeat(20))+"\nСтрока, не помещающаяся"
    var bounded:Dictionary=dialog.layout(SAFE,dirty)
    check(bounded.version=="Версия 0.5.29","leading v normalized")
    check(bounded.notes.size()<=4 and bounded.notes.size()>=3,"notes bounded to four rows")
    check(bounded.notes[0]=="Исправления" and bounded.notes[1]=="Новые кирки" and bounded.notes[2]=="Исправлена шахта","markdown, links, tabs and control codes stripped")
    check(String(bounded.notes.back()).ends_with("…"),"long notes show ellipsis")
    var font:Font=load("res://assets/DejaVuSans-Bold.ttf")
    for line in bounded.notes:
        check(font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x<=352.0,"actual notes line width fits approved font")
        check(not ("**" in line or "http" in line or "\u202e" in line),"no raw inline formatting, links or Bidi control")
    var formatted:Dictionary=snap("available")
    formatted.notes="_Важное_ исправление https://example.invalid\n---\n> Новый режим"
    check(dialog.layout(SAFE,formatted).notes==["Важное исправление","Новый режим"],"strip underscored emphasis, horizontal rules, and naked URLs")
    var no_notes:=snap("available");no_notes.notes=""
    check(not dialog.layout(SAFE,no_notes).notes.is_empty(),"empty release notes truthful neutral placeholder")
    var error:Dictionary=dialog.layout(SAFE,snap("error","<img> raw diagnostic"))
    check(error.body.size()>0 and not "raw diagnostic" in " ".join(error.body),"no raw diagnostic or markup exposed")
    var verifying:Dictionary=dialog.layout(SAFE,snap("verifying"))
    check(not verifying.has("progress") and verifying.title=="Проверка обновления","integrity verification never fakes percent")
    var ready:Dictionary=dialog.layout(SAFE,snap("ready"))
    check(not ready.has("progress") and ready.title=="Обновление готово","verified file prompts Android install")
    check(dialog.layout(SAFE,snap("permission")).title=="Разрешение на установку","permission prompt not counterfeit Android dialog")
    check(dialog.layout(SAFE,snap("installing")).buttons.is_empty(),"installer state does not imply bypass")
    dialog=null
    print("Update dialog: %d/%d"%[checks-failed,checks])
    quit(1 if failed>0 else 0)
