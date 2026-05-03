class_name BoardHelper extends Node

static func number_to_row_col(number: int):
	var row = int(number / 8)
	var col = number % 8
	return [row, col]

static func row_col_to_number(row: int, col: int):
	return row * 8 + col

static func get_starting_board() -> Array:
	var chess_board = Array()
	for i in range(64):
		chess_board.append("empty")

	chess_board[0] = "black_rook"
	chess_board[1] = "black_knight"
	chess_board[2] = "black_bishop"
	chess_board[3] = "black_queen"
	chess_board[4] = "black_king"
	chess_board[5] = "black_bishop"
	chess_board[6] = "black_knight"
	chess_board[7] = "black_rook"

	for i in range(8):
		chess_board[i + 8] = "black_pawn"
		chess_board[i + 48] = "white_pawn"

	chess_board[56] = "white_rook"
	chess_board[57] = "white_knight"
	chess_board[58] = "white_bishop"
	chess_board[59] = "white_queen"
	chess_board[60] = "white_king"
	chess_board[61] = "white_bishop"
	chess_board[62] = "white_knight"
	chess_board[63] = "white_rook"

	return chess_board

static func fen_to_board(fen: String) -> Array[String]:
	var board : Array[String] = []
	var fen_parts = fen.split(" ")
	var board_fen = fen_parts[0]
	var rows = board_fen.split("/")

	for row in rows:
		for char in row:
			if char in "12345678":
				for i in range(int(char)):
					board.append("empty")
			else:
				var piece = ""
				if char.to_lower() == char:
					piece += "black_"
				else:
					piece += "white_"

				match char.to_lower():
					"p": piece += "pawn"
					"r": piece += "rook"
					"n": piece += "knight"
					"b": piece += "bishop"
					"q": piece += "queen"
					"k": piece += "king"

				board.append(piece)

	return board
