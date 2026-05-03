class_name PawnLogic extends Node

static func get_pawn_legal_moves(piece : Piece, board: Array[Piece]) -> Array[int]:
	var playable_cells : Array[int] = []

	if piece.piece_name == "white_pawn" and piece.board_position > 7:
		if piece.first_move:
			playable_cells.append(piece.board_position - 8)
			playable_cells.append(piece.board_position - 16)
		else:
			# Look for up
			var next_piece = board[piece.board_position - 8]
			if next_piece.piece_color != "b":
				playable_cells.append(piece.board_position - 8)

			# Eat Logic
			if board[piece.board_position + 1].piece_color == "b":
				if board[piece.board_position - 7].piece_name == "empty":
					playable_cells.append(piece.board_position - 7)
			if board[piece.board_position - 1].piece_color == "b":
				if board[piece.board_position - 9].piece_name == "empty":
					playable_cells.append(piece.board_position - 9)

	elif piece.piece_name == "black_pawn" and piece.board_position < 56:
		if piece.first_move:
			playable_cells.append(piece.board_position + 8)
			playable_cells.append(piece.board_position + 16)
		else:
			var next_piece = board[piece.board_position + 8]
			if next_piece.piece_color != "w":
				playable_cells.append(piece.board_position + 8)

			# Eat Logic
			if board[piece.board_position + 1].piece_color == "w":
				if board[piece.board_position + 9].piece_name == "empty":
					playable_cells.append(piece.board_position + 9)
			if board[piece.board_position - 1].piece_color == "w":
				if board[piece.board_position + 7].piece_name == "empty":
					playable_cells.append(piece.board_position + 7)

	return playable_cells
