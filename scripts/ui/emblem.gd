class_name Emblem
extends Control
## 세력 문장. assets/art/emblems/<세력>.png가 있으면 그 그림을, 없으면 도장 모양을 그린다.

var faction = ""
var serif: Font = preload("res://assets/fonts/GowunBatang-Bold.ttf")


func _init(f: String = "", px: float = 48.0) -> void:
	faction = f
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_faction(f: String) -> void:
	faction = f
	queue_redraw()


func _draw() -> void:
	if faction == "":
		return
	var r = minf(size.x, size.y) / 2.0
	var c = size / 2.0
	var t = Art.emblem(faction)
	if t != null:
		draw_texture_rect(t, Rect2(c - Vector2(r, r), Vector2(r, r) * 2), false)
		return
	var col: Color = Game.color_of(faction) if not Game.facs.is_empty() else Color(GameData.faction_def(faction)["color"])
	draw_circle(c + Vector2(0, r * 0.06), r, Color(0, 0, 0, 0.35))
	draw_circle(c, r, Color("c9a45c"))
	draw_circle(c, r * 0.9, Color("1c140e"))
	draw_circle(c, r * 0.78, col.darkened(0.25))
	draw_arc(c, r * 0.78, 0, TAU, 48, Color("e8c77a", 0.8), maxf(1.0, r * 0.05), true)
	var name: String = Game.fname(faction) if not Game.facs.is_empty() else GameData.faction_def(faction)["name"]
	var ch = I18n.t(name).substr(0, 1)
	var fs = int(r * 0.95)
	var w = serif.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(serif, c + Vector2(-w / 2, fs * 0.36), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("f6e7c4"))
