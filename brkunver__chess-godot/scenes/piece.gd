extends Sprite2D
class_name Piece

signal piece_clicked(self_node)

var black_king = preload("res://pieces/black-king.png")
var black_bishop = preload("res://pieces/black-bishop.png")
var black_knight = preload("res://pieces/black-knight.png")
var black_pawn = preload("res://pieces/black-pawn.png")
var black_queen = preload("res://pieces/black-queen.png")
var black_rook = preload("res://pieces/black-rook.png")
var white_bishop = preload("res://pieces/white-bishop.png")
var white_king = preload("res://pieces/white-king.png")
var white_knight = preload("res://pieces/white-knight.png")
var white_pawn = preload("res://pieces/white-pawn.png")
var white_queen = preload("res://pieces/white-queen.png")
var white_rook = preload("res://pieces/white-rook.png")
var empty_cell = preload("res://pieces/empty.png")

var board_position = -1
var piece_name: String
var piece_color = "w"
var clicked = false
var first_move = true

func _ready() -> void:
	set_process_input(true)
	add_to_group("piece")

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed():
		var mouse_position = get_local_mouse_position()
		if get_rect().has_point(mouse_position):
			clicked = !clicked
			emit_signal("piece_clicked", self)
			first_move = false

func set_piece(p_name: String):
	piece_name = p_name
	match piece_name:
		"black_king":
			texture = black_king
			piece_color = "b"
		"black_bishop":
			texture = black_bishop
			piece_color = "b"
		"black_knight":
			texture = black_knight
			piece_color = "b"
		"black_pawn":
			texture = black_pawn
			piece_color = "b"
		"black_queen":
			texture = black_queen
			piece_color = "b"
		"black_rook":
			texture = black_rook
			piece_color = "b"
		"white_bishop":
			texture = white_bishop
			piece_color = "w"
		"white_king":
			texture = white_king
			piece_color = "w"
		"white_knight":
			texture = white_knight
			piece_color = "w"
		"white_pawn":
			texture = white_pawn
			piece_color = "w"
		"white_queen":
			texture = white_queen
			piece_color = "w"
		"white_rook":
			texture = white_rook
			piece_color = "w"
		"empty":
			piece_color = "e"
			texture = empty_cell
		_:
			print("Error => ", piece_name)
