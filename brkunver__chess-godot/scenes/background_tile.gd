extends Sprite2D
class_name BackgroundTile

var dark_texture = preload("res://pieces/tile_1.png")
var is_dark = false

func set_dark_tile():
	is_dark = true
	texture = dark_texture

func set_playable_color():
	var dark_tint = Color(0.5, 0.5, 0.5)
	var darker_tint = Color(0.3,0.3,0.3)
	if is_dark:
		modulate = dark_tint
	else:
		modulate = darker_tint

func revert_playable_color():
	modulate = Color(1,1,1)
