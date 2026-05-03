extends Node
class_name KingLogic

static func get_king_legal_cells(piece : Piece, board : Array[Piece]) -> Array[int]:
	var legal_cells : Array[int] = []

	#look for left
	var current_row = BoardHelper.number_to_row_col(piece.board_position)[0]
	var current_col = BoardHelper.number_to_row_col(piece.board_position)[1]

	if current_col != 0:
		var next_left_pos = piece.board_position - 1
		var next_left_row = BoardHelper.number_to_row_col(next_left_pos)[0]
		if current_row == next_left_row:
			if (board[next_left_pos].piece_name == "empty") or (board[next_left_pos].piece_color != piece.piece_color):
				legal_cells.append(next_left_pos)

	#look for right
	if current_col != 7:
		var next_right_pos = piece.board_position + 1
		var next_right_row = BoardHelper.number_to_row_col(next_right_pos)[0]
		if current_row == next_right_row:
			if (board[next_right_pos].piece_name == "empty") or (board[next_right_pos].piece_color != piece.piece_color):
				legal_cells.append(next_right_pos)

	#look for up
	if piece.board_position > 7:
		var next_up_pos = piece.board_position - 8
		var next_up_col = BoardHelper.number_to_row_col(next_up_pos)[1]
		if current_col == next_up_col:
			if (board[next_up_pos].piece_name == "empty") or (board[next_up_pos].piece_color != piece.piece_color):
				legal_cells.append(next_up_pos)

	#look for down
	if piece.board_position < 56:
		var next_down_pos = piece.board_position + 8
		var next_down_col = BoardHelper.number_to_row_col(next_down_pos)[1]
		if current_col == next_down_col:
			if (board[next_down_pos].piece_name == "empty") or (board[next_down_pos].piece_color != piece.piece_color):
				legal_cells.append(next_down_pos)

	#look for up left
	if current_col != 0 and current_row != 0:
		var next_pos = piece.board_position - 9
		if (board[next_pos].piece_name == "empty") or (board[next_pos].piece_color != piece.piece_color):
				legal_cells.append(next_pos)

	#look for up right
	if current_col != 7 and current_row != 0:
		var next_pos = piece.board_position - 7
		if (board[next_pos].piece_name == "empty") or (board[next_pos].piece_color != piece.piece_color):
				legal_cells.append(next_pos)

	#look for down left
	if current_col != 0 and current_row != 7:
		var next_pos = piece.board_position + 7
		if (board[next_pos].piece_name == "empty") or (board[next_pos].piece_color != piece.piece_color):
				legal_cells.append(next_pos)

	#look for down right
	if current_col != 7 and current_row != 7:
		var next_pos = piece.board_position + 9
		if (board[next_pos].piece_name == "empty") or (board[next_pos].piece_color != piece.piece_color):
				legal_cells.append(next_pos)

	return legal_cells
