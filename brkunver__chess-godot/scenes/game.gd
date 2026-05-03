class_name Game extends Node2D

@onready var pixel = 64
@onready var piece_size = pixel * 0.008
@onready var piece_node: PackedScene = preload("res://scenes/piece.tscn")
@onready var bg_tile_node: PackedScene = preload("res://scenes/background_tile.tscn")

var tiles: Array[Piece]
var bg_tiles: Array[BackgroundTile]

var ready_to_move = false
var selected_piece: String
var selected_cell: int
var target_cell: int
var legal_cells: Array[int]

enum states { WhiteTurn, BlackTurn, Ended, WhiteWins, BlackWins}
var game_state = states.WhiteTurn
var ui : UI

var fen1 = "r1bqk2r/pp2bppp/2n1pn2/2pp4/3P4/2N1BN2/PPPQ1PPP/R3KB1R w KQkq - 0 8"

func _ready() -> void:
	position = Vector2(420, 160)
	var board = BoardHelper.fen_to_board(fen1)
	ui = get_tree().get_first_node_in_group("ui") as UI
	if ui != null:
		ui.set_state_label("White's turn")

	set_board(board)
	set_background()

	var pieces = get_tree().get_nodes_in_group("piece")
	for piece in pieces:
		piece.connect("piece_clicked", Callable(self, "_on_piece_clicked"))

# Piece click signal
func _on_piece_clicked(piece : Piece):
	if ready_to_move == false and piece.piece_name != "empty":
		legal_cells = Logic.get_legal_moves(piece, tiles)
		set_playable_bg_tiles(legal_cells)
		ready_to_move = true
		selected_piece = piece.piece_name
		selected_cell = piece.board_position
		ui.set_selected_piece_label(piece.piece_name)
	if ready_to_move:
		if piece.board_position in legal_cells:
			# empty current position of selected cell
			tiles[selected_cell].set_piece("empty")
			# change target position to selected cell
			tiles[piece.board_position].set_piece(selected_piece)
			ready_to_move = false
			set_playable_bg_tiles([])
		change_turn()


func set_board(board: Array):
	for piece_number in range(64):
		var row = BoardHelper.number_to_row_col(piece_number)[0]
		var col = BoardHelper.number_to_row_col(piece_number)[1]
		var sprite = piece_node.instantiate() as Piece
		sprite.scale = Vector2(piece_size, piece_size)
		sprite.board_position = piece_number
		sprite.position = Vector2(col * pixel, row * pixel)
		var piece_name = board[piece_number]
		sprite.set_piece(piece_name)
		add_child(sprite)
		tiles.append(sprite)

func set_background():
	for piece_number in range(64):
		var row = BoardHelper.number_to_row_col(piece_number)[0]
		var col = BoardHelper.number_to_row_col(piece_number)[1]
		var bg = bg_tile_node.instantiate() as BackgroundTile
		bg.scale = Vector2(piece_size, piece_size)
		bg.position = Vector2(col * pixel, row * pixel)
		if (row % 2 == 0 and col % 2 == 0) or (row % 2 != 0 and col % 2 != 0):
			bg.set_dark_tile()

		add_child(bg)
		bg_tiles.append(bg)

func set_playable_bg_tiles(list: Array[int]):
	if list.size() > 0:
		for i in list:
			bg_tiles[i].set_playable_color()
	else:
		for bg_tile in bg_tiles:
			bg_tile.revert_playable_color()

func change_turn():
	if  game_state == states.WhiteTurn:
		game_state = states.BlackTurn
		ui.set_state_label("Black's Turn")
	elif game_state == states.BlackTurn:
		game_state = states.WhiteTurn
		ui.set_state_label("White's Turn")

func apply_fen_board(fen : String):
	var fen_board = BoardHelper.fen_to_board(fen)

	if fen_board == null:
		return

	for index in range(64):
		tiles[index].set_piece(fen_board[index])
