extends Control
class_name UI
var main = preload("res://scenes/main.tscn")

func _ready() -> void:
	add_to_group("ui")

func set_state_label(state : String):
	%State.text = state

func set_selected_piece_label(piece : String):
	%Selected.text = piece

func _on_reset_button_pressed() -> void:
	print("button pressed")
	get_tree().reload_current_scene()

func _on_fen_button_pressed() -> void:
	var game_node = get_tree().get_first_node_in_group("game") as Game
	var fen = $MarginContainer/VBoxContainer/FenString.text
	if fen != "" or fen != null:
		game_node.apply_fen_board(fen)
