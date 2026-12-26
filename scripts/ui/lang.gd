extends Node
## 언어 고르기(autoload Lang): 설정을 읽고 쓰고, 시작 화면과 옵션 창에 놓을 단추를 만든다. 번역은 scripts/core/i18n.gd.

signal changed


func _ready() -> void:
	I18n.game = Game
	var cf := ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	I18n.set_lang("ko" if I18n.testing() or Taster.on() else str(cf.get_value("game", "language", I18n.system_lang())))


func choose(id: String) -> void:
	if id == I18n.lang:
		return
	I18n.set_lang(id)
	var cf := ConfigFile.new()
	cf.load(Sfx.SETTINGS)
	cf.set_value("game", "language", I18n.lang)
	cf.save(Sfx.SETTINGS)
	changed.emit()


## 언어 이름 단추들. 언어 이름은 저마다의 말로 적고 번역하지 않는다.
func row(small: bool = false) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for l in I18n.LANGS:
		var b := Button.new()
		b.name = l[0]
		b.text = l[1]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = l[0] == I18n.lang
		if small:
			b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(choose.bind(l[0]))
		h.add_child(b)
	return h
