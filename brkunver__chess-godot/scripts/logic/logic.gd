extends Node
class_name Logic

static func get_legal_moves(piece : Piece, board: Array[Piece]) -> Array[int]:
	var legal_cells : Array[int] = []
	match piece.piece_name:
		"white_pawn", "black_pawn":
			legal_cells = PawnLogic.get_pawn_legal_moves(piece, board)
		"white_rook", "black_rook":
			legal_cells = RookLogic.get_rook_legal_moves(piece, board)
		"white_king", "black_king":
			legal_cells = KingLogic.get_king_legal_cells(piece,board)
		_:
			pass

	return legal_cells
