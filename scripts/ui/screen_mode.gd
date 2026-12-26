class_name ScreenMode
extends Node
## 전체 화면과 창. main.gd가 하나 달아 두고, 옵션 창(_show_options)의 칸과 F11 키로 바꾼다. 고른 것은 설정 파일에 남는다.
## 내보낸 게임은 전체 화면으로, 편집기에서 돌리는 게임은 창으로 시작한다. 한 번이라도 바꾸었으면 그 뒤로는 고른 대로 켠다.

const KEY := KEY_F11
const LABEL := "전체 화면 (F11)"

var _down := false
var _box: WeakRef = null   # 지금 떠 있는 옵션 칸


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	if saved() != is_full():
		_apply(saved())


## 대화 상자가 떠 있으면 키가 그 창으로만 가므로, 어디서든 듣도록 눌린 것을 직접 본다
func _process(_dt: float) -> void:
	var now := Input.is_key_pressed(KEY)
	if now and not _down:
		set_full(not is_full())
	_down = now


static func is_full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


## 켤 때의 모습
static func saved() -> bool:
	var cf := ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	return bool(cf.get_value("screen", "full", not OS.has_feature("editor") and not OS.has_feature("web")))   # 브라우저는 누르기 전에 전체 화면을 허락하지 않는다


func set_full(on: bool) -> void:
	_apply(on)
	var cf := ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	cf.set_value("screen", "full", on)
	cf.save(Sfx.SETTINGS)
	var cb: CheckBox = _box.get_ref() if _box != null else null
	if cb != null:
		_write(cb, on)


func _apply(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


## 옵션 창에 넣을 칸
func option() -> CheckBox:
	var cb := CheckBox.new()
	_write(cb, is_full())
	cb.toggled.connect(set_full)
	_box = weakref(cb)
	return cb


static func _write(cb: CheckBox, on: bool) -> void:
	cb.set_pressed_no_signal(on)
	cb.text = LABEL + (" · 켬" if on else " · 끔")
