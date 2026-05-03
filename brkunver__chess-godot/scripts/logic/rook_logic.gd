class_name RookLogic extends Node


static func get_rook_legal_moves(piece : Piece, board: Array[Piece]) -> Array[int]:
	var playable_cells : Array[int] = []

	if piece.piece_name == "white_rook":
		if piece.board_position >= 7:
			var next_up_pos = piece.board_position - 8
			while next_up_pos >= 0:
				var next_piece = board[next_up_pos]
				if next_piece.piece_color == "w":
					break
				if next_piece.piece_name == "empty":
					playable_cells.append(next_up_pos)
				if next_piece.piece_color == "b":
					playable_cells.append(next_up_pos)
					break
				next_up_pos -= 8
	# look for down cells
		if piece.board_position < 56:
			var next_down_pos = piece.board_position + 8
			while next_down_pos < 64:
				var next_piece = board[next_down_pos]
				if next_piece.piece_color == "w":
					break
				if next_piece.piece_name == "empty":
					playable_cells.append(next_down_pos)
				if next_piece.piece_color == "b":
					playable_cells.append(next_down_pos)
					break
				next_down_pos += 8
	# look for left cells
		var col = BoardHelper.number_to_row_col(piece.board_position)[1]
		var next_left_pos = piece.board_position - 1
		while col > 0:
			col = BoardHelper.number_to_row_col(next_left_pos)[1]
			var next_piece = board[next_left_pos]
			if next_piece.piece_color == "w":
				break
			if next_piece.piece_name == "empty":
				playable_cells.append(next_left_pos)
			if next_piece.piece_color == "b":
				playable_cells.append(next_left_pos)
				break
			next_left_pos -= 1
	# look for right cells
		var col_2 = BoardHelper.number_to_row_col(piece.board_position)[1]
		var next_right_pos = piece.board_position + 1
		while col_2 < 7:
			col_2 = BoardHelper.number_to_row_col(next_right_pos)[1]
			var next_piece = board[next_right_pos]
			if next_piece.piece_color == "w":
				break
			if next_piece.piece_name == "empty":
				playable_cells.append(next_right_pos)
			if next_piece.piece_color == "b":
				playable_cells.append(next_right_pos)
				break
			next_right_pos += 1

	if piece.piece_name == "black_rook":
		if piece.board_position >= 7:
			var next_up_pos = piece.board_position - 8
			while next_up_pos >= 0:
				var next_piece = board[next_up_pos]
				if next_piece.piece_color == "b":
					break
				if next_piece.piece_name == "empty":
					playable_cells.append(next_up_pos)
				if next_piece.piece_color == "w":
					playable_cells.append(next_up_pos)
					break
				next_up_pos -= 8
	# look for down cells
		if piece.board_position < 56:
			var next_down_pos = piece.board_position + 8
			while next_down_pos < 64:
				var next_piece = board[next_down_pos]
				if next_piece.piece_color == "b":
					break
				if next_piece.piece_name == "empty":
					playable_cells.append(next_down_pos)
				if next_piece.piece_color == "w":
					playable_cells.append(next_down_pos)
					break
				next_down_pos += 8
	# look for left cells
		var col = BoardHelper.number_to_row_col(piece.board_position)[1]
		var next_left_pos = piece.board_position - 1
		while col > 0:
			col = BoardHelper.number_to_row_col(next_left_pos)[1]
			var next_piece = board[next_left_pos]
			if next_piece.piece_color == "b":
				break
			if next_piece.piece_name == "empty":
				playable_cells.append(next_left_pos)
			if next_piece.piece_color == "w":
				playable_cells.append(next_left_pos)
				break
			next_left_pos -= 1
	# look for right cells
		var col_2 = BoardHelper.number_to_row_col(piece.board_position)[1]
		var next_right_pos = piece.board_position + 1
		while col_2 < 7:
			col_2 = BoardHelper.number_to_row_col(next_right_pos)[1]
			var next_piece = board[next_right_pos]
			if next_piece.piece_color == "b":
				break
			if next_piece.piece_name == "empty":
				playable_cells.append(next_right_pos)
			if next_piece.piece_color == "w":
				playable_cells.append(next_right_pos)
				break
			next_right_pos += 1

	return playable_cells
