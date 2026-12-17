extends Node
class_name GarboChessEngine

signal ply_finished(best_move_uci: String, score: int, ply: int, pv_message: String)
signal move_found(best_move_uci: String, score: int, ply: int)

const COLOR_BLACK: int = 0x10
const COLOR_WHITE: int = 0x08

const PIECE_EMPTY: int = 0x00
const PIECE_PAWN: int = 0x01
const PIECE_KNIGHT: int = 0x02
const PIECE_BISHOP: int = 0x03
const PIECE_ROOK: int = 0x04
const PIECE_QUEEN: int = 0x05
const PIECE_KING: int = 0x06

const MOVEFLAG_EPC: int = (0x2 << 16)
const MOVEFLAG_CASTLE_KING: int = (0x4 << 16)
const MOVEFLAG_CASTLE_QUEEN: int = (0x8 << 16)
const MOVEFLAG_PROMOTION: int = (0x10 << 16)
const MOVEFLAG_PROMOTE_KNIGHT: int = (0x20 << 16)
const MOVEFLAG_PROMOTE_QUEEN: int = (0x40 << 16)
const MOVEFLAG_PROMOTE_BISHOP: int = (0x80 << 16)

const HASHFLAG_ALPHA: int = 1
const HASHFLAG_BETA: int = 2
const HASHFLAG_EXACT: int = 3

const MIN_EVAL: int = -2000000
const MAX_EVAL: int = 2000000
const MIN_MATE_BUFFER: int = MIN_EVAL + 2000
const MAX_MATE_BUFFER: int = MAX_EVAL - 2000

const HASH_SIZE: int = (1 << 22)
const HASH_MASK: int = HASH_SIZE - 1

const BISHOP_DELTAS: PackedInt32Array = [-15, -17, 15, 17]
const KNIGHT_DELTAS: PackedInt32Array = [31, 33, 14, -14, -31, -33, 18, -18]
const ROOK_DELTAS: PackedInt32Array = [-1, 1, -16, 16]
const QUEEN_DELTAS: PackedInt32Array = [-1, 1, -15, 15, -17, 17, -16, 16]

const SEE_VALUES: PackedInt32Array = [0, 1, 3, 3, 5, 9, 900, 0, 0, 1, 3, 3, 5, 9, 900, 0]
const MATERIAL_TABLE: PackedInt32Array = [0, 800, 3350, 3450, 5000, 9750, 600000]
const PIECE_CHAR_LIST: PackedStringArray = [" ", "p", "n", "b", "r", "q", "k", " "]

const CASTLE_RIGHTS_MASK: PackedInt32Array = [
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 7,15,15,15, 3,15,15,11, 0, 0, 0, 0,
	0, 0, 0, 0,15,15,15,15,15,15,15,15, 0, 0, 0, 0,
	0, 0, 0, 0,15,15,15,15,15,15,15,15, 0, 0, 0, 0,
	0, 0, 0, 0,15,15,15,15,15,15,15,15, 0, 0, 0, 0,
	0, 0, 0, 0,15,15,15,15,15,15,15,15, 0, 0, 0, 0,
	0, 0, 0, 0,15,15,15,15,15,15,15,15, 0, 0, 0, 0,
	0, 0, 0, 0,15,15,15,15,15,15,15,15, 0, 0, 0, 0,
	0, 0, 0, 0,13,15,15,15,12,15,15,14, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
]

const PAWN_ADJ: PackedInt32Array = [
	0, 0, 0, 0, 0, 0, 0, 0,
	-25, 105, 135, 270, 270, 135, 105, -25,
	-80, 0, 30, 176, 176, 30, 0, -80,
	-85, -5, 25, 175, 175, 25, -5, -85,
	-90, -10, 20, 125, 125, 20, -10, -90,
	-95, -15, 15, 75, 75, 15, -15, -95,
	-100, -20, 10, 70, 70, 10, -20, -100,
	0, 0, 0, 0, 0, 0, 0, 0
]

const KNIGHT_ADJ: PackedInt32Array = [
	-200, -100, -50, -50, -50, -50, -100, -200,
	-100, 0, 0, 0, 0, 0, 0, -100,
	-50, 0, 60, 60, 60, 60, 0, -50,
	-50, 0, 30, 60, 60, 30, 0, -50,
	-50, 0, 30, 60, 60, 30, 0, -50,
	-50, 0, 30, 30, 30, 30, 0, -50,
	-100, 0, 0, 0, 0, 0, 0, -100,
	-200, -50, -25, -25, -25, -25, -50, -200
]

const BISHOP_ADJ: PackedInt32Array = [
	-50,-50,-25,-10,-10,-25,-50,-50,
	-50,-25,-10,  0,  0,-10,-25,-50,
	-25,-10,  0, 25, 25,  0,-10,-25,
	-10,  0, 25, 40, 40, 25,  0,-10,
	-10,  0, 25, 40, 40, 25,  0,-10,
	-25,-10,  0, 25, 25,  0,-10,-25,
	-50,-25,-10,  0,  0,-10,-25,-50,
	-50,-50,-25,-10,-10,-25,-50,-50
]

const ROOK_ADJ: PackedInt32Array = [
	-60, -30, -10, 20, 20, -10, -30, -60,
	40,  70,  90,120,120,  90,  70,  40,
	-60, -30, -10, 20, 20, -10, -30, -60,
	-60, -30, -10, 20, 20, -10, -30, -60,
	-60, -30, -10, 20, 20, -10, -30, -60,
	-60, -30, -10, 20, 20, -10, -30, -60,
	-60, -30, -10, 20, 20, -10, -30, -60,
	-60, -30, -10, 20, 20, -10, -30, -60
]

const KING_ADJ: PackedInt32Array = [
	50, 150, -25, -125, -125, -25, 150, 50,
	50, 150, -25, -125, -125, -25, 150, 50,
	50, 150, -25, -125, -125, -25, 150, 50,
	50, 150, -25, -125, -125, -25, 150, 50,
	50, 150, -25, -125, -125, -25, 150, 50,
	50, 150, -25, -125, -125, -25, 150, 50,
	50, 150, -25, -125, -125, -25, 150, 50,
	150, 250, 75, -25, -25, 75, 250, 150
]

const EMPTY_ADJ: PackedInt32Array = [
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0
]

var g_timeout: float = 5.0
var g_maxfinCnt: int = 1000000
var g_startTime: int = 0
var g_finCnt: int = 0
var g_foundmove: int = 0

var g_vectorDelta: PackedInt32Array = PackedInt32Array()
var g_vectdelta: PackedInt32Array = PackedInt32Array()

var g_board: PackedInt32Array = PackedInt32Array()
var g_toMove: int = 0
var g_castleRights: int = 0
var g_enPassentSquare: int = 0
var g_baseEval: int = 0
var g_hashKeyLow: int = 0
var g_hashKeyHigh: int = 0
var g_inCheck: bool = false

var g_moveCount: int = 0
var g_moveUndoStack: Array[UndoHist] = []
var g_move50: int = 0
var g_repMoveStack: PackedInt32Array = PackedInt32Array()

var g_hashLock: PackedInt32Array = PackedInt32Array()
var g_hashValue: PackedInt32Array = PackedInt32Array()
var g_hashFlags: PackedByteArray = PackedByteArray()
var g_hashDepth: PackedInt32Array = PackedInt32Array()
var g_hashMove: PackedInt32Array = PackedInt32Array()

var g_killers0: PackedInt32Array = PackedInt32Array()
var g_killers1: PackedInt32Array = PackedInt32Array()
var historyTable: PackedInt32Array = PackedInt32Array()

var g_zobristLow: PackedInt32Array = PackedInt32Array()
var g_zobristHigh: PackedInt32Array = PackedInt32Array()
var g_zobristBlackLow: int = 0
var g_zobristBlackHigh: int = 0

var g_mobUnit: PackedInt32Array = PackedInt32Array()

var g_nodeCount: int = 0
var g_qNodeCount: int = 0
var g_searchValid: bool = true

var pieceSquareAdj: PackedInt32Array = PackedInt32Array()
var flipTable: PackedInt32Array = PackedInt32Array()
var g_pieceIndex: PackedInt32Array = PackedInt32Array()
var g_pieceList: PackedInt32Array = PackedInt32Array()
var g_pieceCount: PackedInt32Array = PackedInt32Array()

var g_mpPool: Array[MovePckr] = []
var g_seeThemAttacks: PackedInt32Array = PackedInt32Array()
var g_seeUsAttacks: PackedInt32Array = PackedInt32Array()

var _search_thread: Thread = null
var _is_searching: bool = false
var _auto_apply_ai_move: bool = true
var _last_search_score: int = 0
var _last_search_ply: int = 0

var _is_autogame_running: bool = false


class MovePckr:
	var hashMove: int = 0
	var depth: int = 0
	var killer1: int = 0
	var killer2: int = 0
	var moves: Array[int] = []
	var losingCaptures: Array[int] = []
	var mCount: int = 0
	var atMove: int = -1
	var mScores: Array[int] = []
	var stage: int = 0

	func reset(phashMove: int, pdepth: int, pkiller1: int, pkiller2: int) -> void:
		hashMove = phashMove
		depth = pdepth
		killer1 = pkiller1
		killer2 = pkiller2
		moves.clear()
		losingCaptures.clear()
		mScores.clear()
		mCount = 0
		atMove = -1
		stage = 0


class UndoHist:
	var move: int = 0
	var ep: int = 0
	var castleRights: int = 0
	var inCheck: bool = false
	var baseEval: int = 0
	var hashKeyLow: int = 0
	var hashKeyHigh: int = 0
	var move50: int = 0
	var captured: int = 0


class Zobrist:
	const N: int = 624
	const M: int = 397
	const MAG01: PackedInt32Array = [0x0, 0x9908b0df]
	var mt: PackedInt32Array = PackedInt32Array()
	var mti: int = N + 1

	func _init() -> void:
		mt.resize(N)
		mt.fill(0)


func _ready() -> void:
	g_vectorDelta.resize(512)
	g_vectorDelta.fill(0)
	g_vectdelta.resize(256)
	g_vectdelta.fill(0)
	g_board.resize(256)
	g_board.fill(0x80)
	g_repMoveStack.resize(1024)
	g_repMoveStack.fill(0)

	g_moveUndoStack.resize(1024)
	for i in range(1024):
		g_moveUndoStack[i] = UndoHist.new()

	g_hashLock.resize(HASH_SIZE)
	g_hashLock.fill(0)
	g_hashValue.resize(HASH_SIZE)
	g_hashValue.fill(0)
	g_hashFlags.resize(HASH_SIZE)
	g_hashFlags.fill(0)
	g_hashDepth.resize(HASH_SIZE)
	g_hashDepth.fill(-1)
	g_hashMove.resize(HASH_SIZE)
	g_hashMove.fill(0)

	g_killers0.resize(128)
	g_killers0.fill(0)
	g_killers1.resize(128)
	g_killers1.fill(0)

	historyTable.resize(32 * 256)
	historyTable.fill(0)

	g_zobristLow.resize(256 * 16)
	g_zobristLow.fill(0)
	g_zobristHigh.resize(256 * 16)
	g_zobristHigh.fill(0)

	g_mobUnit.resize(512)
	g_mobUnit.fill(0)

	pieceSquareAdj.resize(8 * 256)
	pieceSquareAdj.fill(0)
	flipTable.resize(256)
	flipTable.fill(0)
	g_pieceIndex.resize(256)
	g_pieceIndex.fill(0)
	g_pieceList.resize(2 * 8 * 16)
	g_pieceList.fill(0)
	g_pieceCount.resize(2 * 8)
	g_pieceCount.fill(0)

	g_mpPool.resize(128)
	for i in range(128):
		g_mpPool[i] = MovePckr.new()

	g_seeThemAttacks.resize(16)
	g_seeUsAttacks.resize(16)

	InitializeEval()
	ResetGame()
	InitializeFromFen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")


func _exit_tree() -> void:
	stop_autogame()  # stop_search()


# ==============================================================================
# ПУБЛИЧНОЕ API ДЛЯ ИНТЕГРАЦИИ С ИГРОЙ И ИНТЕРФЕЙСОМ
# ==============================================================================

func start_search(max_ply: int = 5, timeout_sec: float = 5.0, auto_apply: bool = true) -> bool:
	if _is_searching:
		return false

	if _search_thread != null and _search_thread.is_started():
		_search_thread.wait_to_finish()

	g_timeout = timeout_sec
	_auto_apply_ai_move = auto_apply
	_is_searching = true
	_search_thread = Thread.new()
	var err: Error = _search_thread.start(Callable(self, "_thread_search_worker").bind(max_ply))
	if err != OK:
		_is_searching = false
		return false
	return true


func stop_search() -> void:
	g_searchValid = false
	if _search_thread != null and _search_thread.is_started():
		_search_thread.wait_to_finish()
	_is_searching = false


func is_searching() -> bool:
	return _is_searching


func is_move_legal(uci_move: String) -> bool:
	if _is_searching:
		return false
	return _find_move_from_uci(uci_move) != 0


func make_move_uci(uci_move: String) -> bool:
	if _is_searching:
		return false
	var move: int = _find_move_from_uci(uci_move)
	if move == 0:
		return false
	return MakeMove(move)


func get_legal_moves_from(square_str: String) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	if _is_searching or square_str.length() < 2:
		return result

	var target_sq: int = deFormatSquare(square_str)
	var valid_moves: Array[int] = GenerateValidMoves()
	for mv in valid_moves:
		if (mv & 0xFF) == target_sq:
			result.append(FormatMove(mv))
	return result


func is_insufficient_material() -> bool:
	# Если на доске есть хотя бы одна пешка, ладья или ферзь — материала достаточно
	if (
		g_pieceCount[PIECE_PAWN] > 0 or g_pieceCount[PIECE_PAWN | COLOR_WHITE] > 0 or
		g_pieceCount[PIECE_ROOK] > 0 or g_pieceCount[PIECE_ROOK | COLOR_WHITE] > 0 or
		g_pieceCount[PIECE_QUEEN] > 0 or g_pieceCount[PIECE_QUEEN | COLOR_WHITE] > 0
	):
		return false

	var white_knights: int = g_pieceCount[PIECE_KNIGHT | COLOR_WHITE]
	var black_knights: int = g_pieceCount[PIECE_KNIGHT]
	var white_bishops: int = g_pieceCount[PIECE_BISHOP | COLOR_WHITE]
	var black_bishops: int = g_pieceCount[PIECE_BISHOP]

	var total_minors: int = white_knights + black_knights + white_bishops + black_bishops

	# 1. Король против короля (0 легких фигур)
	# 2. Король и одна легкая фигура (слон или конь) против одинокого короля (1 легкая фигура)
	if total_minors <= 1:
		return true

	# 3. Король и слон против короля и слона, если оба слона однопольные
	if total_minors == 2 and white_bishops == 1 and black_bishops == 1:
		var white_bishop_sq: int = g_pieceList[(PIECE_BISHOP | COLOR_WHITE) << 4]
		var black_bishop_sq: int = g_pieceList[PIECE_BISHOP << 4]
		var white_sq_color: int = ((white_bishop_sq >> 4) + (white_bishop_sq & 0xF)) & 1
		var black_sq_color: int = ((black_bishop_sq >> 4) + (black_bishop_sq & 0xF)) & 1
		if white_sq_color == black_sq_color:
			return true

	return false


func get_game_state() -> Dictionary:
	var valid_moves: Array[int] = GenerateValidMoves() if not _is_searching else ([] as Array[int])
	var is_over: bool = (not _is_searching) and valid_moves.is_empty()
	var outcome: String = "ongoing"
	if is_over:
		if g_inCheck:
			outcome = "checkmate_black_wins" if g_toMove == COLOR_WHITE else "checkmate_white_wins"
		else:
			outcome = "stalemate"
	elif g_move50 >= 100:
		is_over = true
		outcome = "draw_50_moves"
	elif not _is_searching and is_insufficient_material():
		is_over = true
		outcome = "draw_insufficient_material"

	return {
		"fen": GetFen(),
		"turn": "w" if g_toMove == COLOR_WHITE else "b",
		"in_check": g_inCheck,
		"is_game_over": is_over,
		"result": outcome
	}


## ОТКАТЫ
## Защита от гонки потоков: Если ИИ сейчас думает (_is_searching == true), оба метода вернут пустой результат и не повредят доску. Сначала вызовите stop_search(), если нужно отменить ход во время раздумий компьютера.
## Полное восстановление состояния: UnmakeMove автоматически возвращает на место сбитые фигуры, права на рокировку, клетку взятия на проходе, счетчик 50 ходов и Zobrist-хеш позиции.

## Откатывает один последний полуход (например, только ответ ИИ или только ход игрока).
## Возвращает UCI-строку отмененного хода (например, "e7e5") или пустую строку, если откатывать нечего.
func undo_last_move() -> String:
	if _is_searching or g_moveCount <= 0:
		return ""
	var last_move: int = g_moveUndoStack[g_moveCount - 1].move
	var uci: String = FormatMove(last_move)
	UnmakeMove(last_move)
	return uci


## Откатывает полный ход (два полухода: последний ответ ИИ и предыдущий ход игрока).
## Удобно для кнопки «Отменить ход» в игре против компьютера. Возвращает true, если откат выполнен.
func undo_full_turn() -> bool:
	if _is_searching or g_moveCount < 2:
		return false
	UnmakeMove(g_moveUndoStack[g_moveCount - 1].move)
	UnmakeMove(g_moveUndoStack[g_moveCount - 1].move)
	return true


## Возвращает массив словарей со всеми фигурами на доске для синхронизации 2D/3D-сцены.
## Формат элемента:
## {
##   "square": "e2",      # Клетка в шахматной нотации
##   "file": 4,           # Вертикаль 0..7 (0 = a, 7 = h)
##   "rank": 1,           # Горизонталь 0..7 (0 = 1-я линия белых, 7 = 8-я линия черных)
##   "color": "w",        # "w" (белые) или "b" (черные)
##   "type": "p",         # "p", "n", "b", "r", "q", "k"
##   "code": "P"          # FEN-символ ("P", "N" для белых; "p", "n" для черных)
## }
func get_board_pieces() -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for row in range(8):
		var rank: int = 7 - row
		var row_offset: int = (row + 2) << 4
		for col in range(8):
			var sq: int = row_offset + col + 4
			var raw: int = g_board[sq]
			if raw == PIECE_EMPTY:
				continue

			var is_white: bool = (raw & COLOR_WHITE) != 0
			var p_type: String = PIECE_CHAR_LIST[raw & 0x7]
			pieces.append({
				"square": FormatSquare(sq),
				"file": col,
				"rank": rank,
				"color": "w" if is_white else "b",
				"type": p_type,
				"code": p_type.to_upper() if is_white else p_type
			})
	return pieces


func _find_move_from_uci(uci_move: String) -> int:
	var clean: String = uci_move.strip_edges().to_lower()
	if clean.length() < 4:
		return 0
	var moves: Array[int] = GenerateValidMoves()
	for mv in moves:
		if FormatMove(mv) == clean:
			return mv
	return 0


func _thread_search_worker(max_ply: int) -> void:
	Search(max_ply)
	call_deferred("_on_thread_search_completed")


func _on_thread_search_completed() -> void:
	if _search_thread != null and _search_thread.is_started():
		_search_thread.wait_to_finish()
	_is_searching = false

	var best_mv: int = g_foundmove
	var uci: String = FormatMove(best_mv) if best_mv != 0 else ""
	if best_mv != 0 and _auto_apply_ai_move:
		MakeMove(best_mv)

	move_found.emit(uci, _last_search_score, _last_search_ply)


## Запускает режим автоигры (движок играет сам с собой).
## max_ply — глубина поиска, timeout_sec — время на ход, move_delay — пауза между ходами (в сек.) для анимации/интерфейса.
func start_autogame(max_ply: int = 4, timeout_sec: float = 2.0, move_delay: float = 0.2) -> void:
	if _is_autogame_running or _is_searching:
		return

	_is_autogame_running = true

	while _is_autogame_running:
		# 1. Проверяем, не закончилась ли партия (мат, пат, 50 ходов)
		var state: Dictionary = get_game_state()
		if state["is_game_over"]:
			print("Автоигра завершена. Результат: ", state["result"])
			break

		# 2. Запускаем поиск с auto_apply = true (ход применится сам по завершении)
		if not start_search(max_ply, timeout_sec, true):
			break

		# 3. Асинхронно ждем завершения поиска в потоке
		var result: Array = await move_found
		var best_move_uci: String = result[0]
		var score: int = result[1]
		var ply: int = result[2]

		if not _is_autogame_running or best_move_uci.is_empty():
			break

		print("Ход: %s | Оценка: %d | Глубина: %d" % [best_move_uci, score, ply])

		# 4. Небольшая пауза, чтобы интерфейс успел отрисовать доску и не было мгновенного спама
		if move_delay > 0.0 and is_inside_tree():
			await get_tree().create_timer(move_delay).timeout

	_is_autogame_running = false


## Останавливает автоигру и прерывает текущий расчет хода.
func stop_autogame() -> void:
	_is_autogame_running = false
	stop_search()


# ==============================================================================
# ВНУТРЕННЯЯ ЛОГИКА ДВИЖКА
# ==============================================================================

func FormatSquare(square: int) -> String:
	return char(ord("a") + (square & 0xF) - 4) + str((9 - (square >> 4)) + 1)


func deFormatSquare(at: String) -> int:
	var h: int = ord(at[0]) - ord("a") + 4
	var v: int = 9 - (ord(at[1]) - ord("0") - 1)
	return h | (v << 4)


func GetFen() -> String:
	var result: String = ""
	for row in range(8):
		if row != 0:
			result += "/"
		var empty: int = 0
		for col in range(8):
			var piece: int = g_board[((row + 2) << 4) + col + 4]
			if piece == 0:
				empty += 1
			else:
				if empty != 0:
					result += str(empty)
					empty = 0
				var pieceChar: String = PIECE_CHAR_LIST[piece & 0x7]
				if (piece & COLOR_WHITE) != 0:
					result += pieceChar.to_upper()
				else:
					result += pieceChar
		if empty != 0:
			result += str(empty)

	result += " w" if g_toMove > 0 else " b"
	result += " "
	if g_castleRights == 0:
		result += "-"
	else:
		if (g_castleRights & 1) != 0: result += "K"
		if (g_castleRights & 2) != 0: result += "Q"
		if (g_castleRights & 4) != 0: result += "k"
		if (g_castleRights & 8) != 0: result += "q"

	result += " "
	result += "-" if g_enPassentSquare < 1 else FormatSquare(g_enPassentSquare)
	return result


func InitializeEval() -> void:
	for i in range(2):
		var enemy: int = 0x10 if i == 0 else 8
		var friend: int = 8 if i == 0 else 0x10
		var offset: int = i << 8
		g_mobUnit[offset + 0] = 1
		g_mobUnit[offset + 0x80] = 0
		g_mobUnit[offset + (enemy | PIECE_PAWN)] = 1
		g_mobUnit[offset + (enemy | PIECE_BISHOP)] = 1
		g_mobUnit[offset + (enemy | PIECE_KNIGHT)] = 1
		g_mobUnit[offset + (enemy | PIECE_ROOK)] = 1
		g_mobUnit[offset + (enemy | PIECE_QUEEN)] = 1
		g_mobUnit[offset + (enemy | PIECE_KING)] = 1
		g_mobUnit[offset + (friend | PIECE_PAWN)] = 0
		g_mobUnit[offset + (friend | PIECE_BISHOP)] = 0
		g_mobUnit[offset + (friend | PIECE_KNIGHT)] = 0
		g_mobUnit[offset + (friend | PIECE_ROOK)] = 0
		g_mobUnit[offset + (friend | PIECE_QUEEN)] = 0
		g_mobUnit[offset + (friend | PIECE_KING)] = 0


func StoreHash(value: int, flags: int, ply: int, move: int, depth: int) -> void:
	if value >= MAX_MATE_BUFFER:
		value += depth
	elif value <= MIN_MATE_BUFFER:
		value -= depth

	var idx: int = g_hashKeyLow & HASH_MASK
	g_hashLock[idx] = g_hashKeyHigh
	g_hashValue[idx] = value
	g_hashFlags[idx] = flags
	g_hashDepth[idx] = ply
	g_hashMove[idx] = move


func SetHash() -> void:
	g_hashKeyLow = 0
	g_hashKeyHigh = 0
	for i in range(256):
		var piece: int = g_board[i]
		if (piece & 0x18) > 0:
			var zIdx: int = (i << 4) | (piece & 0xF)
			g_hashKeyLow ^= g_zobristLow[zIdx]
			g_hashKeyHigh ^= g_zobristHigh[zIdx]

	if g_toMove == 0:
		g_hashKeyLow ^= g_zobristBlackLow
		g_hashKeyHigh ^= g_zobristBlackHigh


func MakeTable(kI: int, table: PackedInt32Array) -> void:
	var base: int = kI << 8
	for row in range(8):
		for col in range(8):
			pieceSquareAdj[base + (((row + 2) << 4) | (col + 4))] = table[(row * 8) + col]


func InitializeFromFen(fen: String) -> void:
	if _is_searching:
		stop_search()

	var chunks: PackedStringArray = fen.split(" ", false)
	g_board.fill(0x80)
	g_moveCount = 0

	var row: int = 0
	var col: int = 0
	var pieces: String = chunks[0]

	for i in range(pieces.length()):
		var c: String = pieces[i]
		if c == "/":
			row += 1
			col = 0
		elif c >= "0" and c <= "9":
			var count: int = int(c)
			for j in range(count):
				g_board[((row + 2) << 4) + (col + 4)] = 0
				col += 1
		else:
			var isBlack: bool = (c >= "a" and c <= "z")
			var piece: int = COLOR_BLACK if isBlack else COLOR_WHITE
			if not isBlack:
				c = c.to_lower()
			match c:
				"p": piece |= PIECE_PAWN
				"b": piece |= PIECE_BISHOP
				"n": piece |= PIECE_KNIGHT
				"r": piece |= PIECE_ROOK
				"q": piece |= PIECE_QUEEN
				"k": piece |= PIECE_KING
			g_board[((row + 2) << 4) + (col + 4)] = piece
			col += 1

	InitializePieceList()

	g_toMove = COLOR_WHITE if chunks[1] == "w" else 0
	g_castleRights = 0
	if chunks[2].contains("K"): g_castleRights |= 1
	if chunks[2].contains("Q"): g_castleRights |= 2
	if chunks[2].contains("k"): g_castleRights |= 4
	if chunks[2].contains("q"): g_castleRights |= 8

	g_enPassentSquare = -1 if chunks[3].contains("-") else deFormatSquare(chunks[3])

	SetHash()

	g_baseEval = 0
	for i in range(256):
		var p: int = g_board[i]
		if (p & COLOR_WHITE) > 0:
			var pt: int = p & 0x7
			g_baseEval += pieceSquareAdj[(pt << 8) + i] + MATERIAL_TABLE[pt]
		elif (p & COLOR_BLACK) > 0:
			var pt: int = p & 0x7
			g_baseEval -= pieceSquareAdj[(pt << 8) + flipTable[i]] + MATERIAL_TABLE[pt]

	if g_toMove == 0:
		g_baseEval = -g_baseEval

	g_move50 = 0
	g_inCheck = IsSquareAttackable(g_pieceList[(g_toMove | PIECE_KING) << 4], 8 - g_toMove)


func IsSquareAttackableFrom(target: int, sfrom: int) -> bool:
	var index: int = sfrom - target + 128
	var piece: int = g_board[sfrom]

	if (g_vectorDelta[(index << 1) | ((piece >> 3) & 1)] & (1 << (piece & 0x7))) > 0:
		var inc: int = g_vectdelta[index]
		while true:
			sfrom += inc
			if sfrom == target:
				return true
			if g_board[sfrom] != 0:
				break
	return false


func IsSquareAttackable(target: int, color: int) -> bool:
	var inc: int = -16 if color > 0 else 16
	var pawn: int = (COLOR_WHITE if color > 0 else COLOR_BLACK) | 1

	if g_board[target - (inc - 1)] == pawn:
		return true
	if g_board[target - (inc + 1)] == pawn:
		return true

	for i in range(2, 7):
		var index: int = (color | i) << 4
		var square: int = g_pieceList[index]
		while square != 0:
			if IsSquareAttackableFrom(target, square):
				return true
			index += 1
			square = g_pieceList[index]

	return false


func IsHashMoveValid(hashMove: int) -> bool:
	var sfrom: int = hashMove & 0xFF
	var sto: int = (hashMove >> 8) & 0xFF
	var dir: int = sto - sfrom
	var ourPiece: int = g_board[sfrom]
	var pieceType: int = ourPiece & 0x7

	if pieceType < PIECE_PAWN or pieceType > PIECE_KING:
		return false
	if g_toMove != (ourPiece & 0x8):
		return false
	if g_board[sto] != 0 and (g_toMove == (g_board[sto] & 0x8)):
		return false

	if pieceType == PIECE_PAWN:
		if (hashMove & MOVEFLAG_EPC) > 0:
			return false
		if (g_toMove == COLOR_WHITE) != (dir < 0):
			return false

		var row: int = sto & 0xF0
		if (((row == 0x90 and (g_toMove == 0)) or (row == 0x20 and g_toMove > 0)) != ((hashMove & MOVEFLAG_PROMOTION) > 0)):
			return false

		if dir == -16 or dir == 16:
			return g_board[sto] == 0
		elif dir == -15 or dir == -17 or dir == 15 or dir == 17:
			return g_board[sto] != 0
		elif dir == -32:
			return row == 0x60 and g_board[sto] == 0 and g_board[sfrom - 16] == 0
		elif dir == 32:
			return row == 0x50 and g_board[sto] == 0 and g_board[sfrom + 16] == 0
		else:
			return false
	else:
		if (hashMove >> 16) > 0:
			return false
		return IsSquareAttackableFrom(sto, sfrom)


func IsRepDraw() -> bool:
	var i: int = g_moveCount - 5
	var stop: int = max(0, g_moveCount - 1 - g_move50)
	while i >= stop:
		if g_repMoveStack[i] == g_hashKeyLow:
			return true
		i -= 2
	return false


func MPnextMove(mp: MovePckr) -> int:
	mp.atMove += 1

	if mp.atMove == mp.mCount:
		mp.stage += 1
		if mp.stage == 1:
			if mp.hashMove != 0 and IsHashMoveValid(mp.hashMove):
				mp.moves.append(mp.hashMove)
				mp.mCount = 1
			if mp.mCount != 1:
				mp.hashMove = 0
				mp.stage += 1

		if mp.stage == 2:
			GenerateCaptureMoves(mp.moves)
			mp.mCount = mp.moves.size()
			mp.mScores.resize(mp.mCount)

			for i in range(mp.atMove, mp.mCount):
				var mv: int = mp.moves[i]
				var captured: int = g_board[(mv >> 8) & 0xFF] & 0x7
				var pieceType: int = g_board[mv & 0xFF] & 0x7
				mp.mScores[i] = (captured << 5) - pieceType

			if mp.atMove == mp.mCount:
				mp.stage += 1

		if mp.stage == 3:
			if mp.killer1 != 0 and IsHashMoveValid(mp.killer1) and mp.killer1 != mp.hashMove:
				mp.moves.append(mp.killer1)
				mp.mCount = mp.moves.size()
			else:
				mp.killer1 = 0
				mp.stage += 1

		if mp.stage == 4:
			if mp.killer2 != 0 and IsHashMoveValid(mp.killer2) and mp.killer2 != mp.hashMove:
				mp.moves.append(mp.killer2)
				mp.mCount = mp.moves.size()
			else:
				mp.killer2 = 0
				mp.stage += 1

		if mp.stage == 5:
			GenerateAllMoves(mp.moves)
			mp.mCount = mp.moves.size()
			mp.mScores.resize(mp.mCount)

			for i in range(mp.atMove, mp.mCount):
				mp.mScores[i] = ScoreMove(mp.moves[i])

			if mp.atMove == mp.mCount:
				mp.stage += 1

		if mp.stage == 6:
			if not mp.losingCaptures.is_empty():
				for lc in mp.losingCaptures:
					mp.moves.append(lc)
				var newCount: int = mp.moves.size()
				mp.mScores.resize(newCount)
				for i in range(mp.atMove, newCount):
					mp.mScores[i] = ScoreMove(mp.moves[i])
				mp.mCount = newCount

			if mp.atMove == mp.mCount:
				mp.stage += 1

		if mp.stage == 7:
			return 0

	var bestMove: int = mp.atMove
	var scoresSize: int = mp.mScores.size()
	for j in range(mp.atMove + 1, mp.mCount):
		if j >= scoresSize:
			break
		if mp.mScores[j] > mp.mScores[bestMove]:
			bestMove = j

	if bestMove != mp.atMove:
		var tmpMove: int = mp.moves[mp.atMove]
		mp.moves[mp.atMove] = mp.moves[bestMove]
		mp.moves[bestMove] = tmpMove

		var tmpScore: int = mp.mScores[mp.atMove]
		mp.mScores[mp.atMove] = mp.mScores[bestMove]
		mp.mScores[bestMove] = tmpScore

	var candidateMove: int = mp.moves[mp.atMove]
	if (mp.stage > 1 and candidateMove == mp.hashMove) or (mp.stage > 3 and candidateMove == mp.killer1) or (mp.stage > 4 and candidateMove == mp.killer2):
		return MPnextMove(mp)

	if mp.stage == 2 and (not See(candidateMove)):
		mp.losingCaptures.append(candidateMove)
		return MPnextMove(mp)

	return candidateMove


func AllCutNode(ply: int, depth: int, beta: int, allowNull: bool) -> int:
	if ply <= 0:
		return QSearch(beta - 1, beta, 0)

	if (g_nodeCount & 4095) == 0:
		if not g_searchValid or (Time.get_ticks_msec() - g_startTime) / 1000.0 > g_timeout:
			g_searchValid = false
			return beta - 1

	if g_finCnt > g_maxfinCnt:
		g_searchValid = false
		return beta - 1

	g_nodeCount += 1

	if IsRepDraw():
		return 0

	if MIN_EVAL + depth >= beta:
		return beta
	if (MAX_EVAL - (depth + 1)) < beta:
		return beta - 1

	var hashMove: int = 0
	var hashIdx: int = g_hashKeyLow & HASH_MASK
	if g_hashLock[hashIdx] == g_hashKeyHigh and g_hashFlags[hashIdx] != 0:
		hashMove = g_hashMove[hashIdx]
		if g_hashDepth[hashIdx] >= ply:
			var hashValue: int = g_hashValue[hashIdx]
			if hashValue >= MAX_MATE_BUFFER:
				hashValue -= depth
			elif hashValue <= MIN_MATE_BUFFER:
				hashValue += depth

			var hFlag: int = g_hashFlags[hashIdx]
			if hFlag == HASHFLAG_EXACT:
				return hashValue
			if hFlag == HASHFLAG_ALPHA and hashValue < beta:
				return hashValue
			if hFlag == HASHFLAG_BETA and hashValue >= beta:
				return hashValue

	if (not g_inCheck) and allowNull and beta > MIN_MATE_BUFFER and beta < MAX_MATE_BUFFER:
		var razorMargin: int = 2500 + 200 * ply
		if hashMove == 0 and ply < 4:
			if g_baseEval < beta - razorMargin:
				var razorBeta: int = beta - razorMargin
				var v: int = QSearch(razorBeta - 1, razorBeta, 0)
				if v < razorBeta:
					return v

		if ply > 1 and g_baseEval >= beta - (2500 if ply >= 4 else 0) and (
			g_pieceCount[PIECE_BISHOP | g_toMove] != 0 or
			g_pieceCount[PIECE_KNIGHT | g_toMove] != 0 or
			g_pieceCount[PIECE_ROOK | g_toMove] != 0 or
			g_pieceCount[PIECE_QUEEN | g_toMove] != 0
		):
			var r: int = 3 + (1 if ply >= 5 else (ply >> 2))
			if g_baseEval - beta > 1500:
				r += 1

			g_toMove = 8 - g_toMove
			g_baseEval = -g_baseEval
			g_hashKeyLow ^= g_zobristBlackLow
			g_hashKeyHigh ^= g_zobristBlackHigh

			var value: int = -AllCutNode(ply - r, depth + 1, -(beta - 1), false)

			g_hashKeyLow ^= g_zobristBlackLow
			g_hashKeyHigh ^= g_zobristBlackHigh
			g_toMove = 8 - g_toMove
			g_baseEval = -g_baseEval

			if value >= beta:
				return beta

	var moveMade: bool = false
	var realEval: int = MIN_EVAL
	var mp: MovePckr = g_mpPool[depth]
	mp.reset(hashMove, depth, g_killers0[depth], g_killers1[depth])

	while true:
		var currentMove: int = MPnextMove(mp)
		if currentMove == 0:
			break

		var plyToSearch: int = ply - 1
		if MakeMove(currentMove):
			var doFullSearch: bool = true
			var value: int = 0

			if g_inCheck:
				plyToSearch += 1
			elif mp.stage == 5 and mp.atMove > 5 and ply >= 3:
				var reduced: int = plyToSearch - (2 if mp.atMove > 14 else 1)
				value = -AllCutNode(reduced, depth + 1, -(beta - 1), true)
				doFullSearch = (value >= beta)

			if doFullSearch:
				value = -AllCutNode(plyToSearch, depth + 1, -(beta - 1), true)

			moveMade = true
			UnmakeMove(currentMove)

			if not g_searchValid:
				return beta - 1

			if value > realEval:
				if value >= beta:
					var histTo: int = (currentMove >> 8) & 0xFF
					if g_board[histTo] == 0:
						var histPiece: int = g_board[currentMove & 0xFF] & 0xF
						var hIdx: int = (histPiece << 8) | histTo
						var h: int = historyTable[hIdx] + (ply * ply)
						if h > 32767:
							h >>= 1
						historyTable[hIdx] = h

						if g_killers0[depth] != currentMove:
							g_killers1[depth] = g_killers0[depth]
							g_killers0[depth] = currentMove

					StoreHash(value, HASHFLAG_BETA, ply, currentMove, depth)
					return value

				realEval = value
				hashMove = currentMove

	if not moveMade:
		return (MIN_EVAL + depth) if g_inCheck else 0

	StoreHash(realEval, HASHFLAG_ALPHA, ply, hashMove, depth)
	return realEval


func AlphaBeta(ply: int, depth: int, alpha: int, beta: int) -> int:
	if ply <= 0:
		return QSearch(alpha, beta, 0)

	g_nodeCount += 1

	if depth > 0 and IsRepDraw():
		return 0

	var oldAlpha: int = alpha
	alpha = max(alpha, MIN_EVAL + depth)
	beta = min(beta, MAX_EVAL - (depth + 1))
	if alpha >= beta:
		return alpha

	var hashMove: int = 0
	var hashIdx: int = g_hashKeyLow & HASH_MASK
	if g_hashLock[hashIdx] == g_hashKeyHigh and g_hashFlags[hashIdx] != 0:
		hashMove = g_hashMove[hashIdx]

	var inCheck: bool = g_inCheck
	var moveMade: bool = false
	var realEval: int = MIN_EVAL
	var hashFlag: int = HASHFLAG_ALPHA

	var mp: MovePckr = g_mpPool[depth]
	mp.reset(hashMove, depth, g_killers0[depth], g_killers1[depth])

	while true:
		var currentMove: int = MPnextMove(mp)
		if currentMove == 0:
			break

		var plyToSearch: int = ply - 1
		if MakeMove(currentMove):
			if g_inCheck:
				plyToSearch += 1

			var value: int = 0
			if moveMade:
				value = -AllCutNode(plyToSearch, depth + 1, -alpha, true)
				if value > alpha:
					value = -AlphaBeta(plyToSearch, depth + 1, -beta, -alpha)
			else:
				value = -AlphaBeta(plyToSearch, depth + 1, -beta, -alpha)

			moveMade = true
			UnmakeMove(currentMove)

			if not g_searchValid:
				return alpha

			if value > realEval:
				if value >= beta:
					var histTo: int = (currentMove >> 8) & 0xFF
					if g_board[histTo] == 0:
						var histPiece: int = g_board[currentMove & 0xFF] & 0xF
						var hIdx: int = (histPiece << 8) | histTo
						var h: int = historyTable[hIdx] + (ply * ply)
						if h > 32767:
							h >>= 1
						historyTable[hIdx] = h

						if g_killers0[depth] != currentMove:
							g_killers1[depth] = g_killers0[depth]
							g_killers0[depth] = currentMove

					StoreHash(value, HASHFLAG_BETA, ply, currentMove, depth)
					return value

				if value > oldAlpha:
					hashFlag = HASHFLAG_EXACT
					alpha = value

				realEval = value
				hashMove = currentMove

	if not moveMade:
		return (MIN_EVAL + depth) if inCheck else 0

	StoreHash(realEval, hashFlag, ply, hashMove, depth)
	return realEval


func InitializePieceList() -> void:
	g_pieceCount.fill(0)
	g_pieceList.fill(0)
	g_pieceIndex.fill(0)

	for i in range(256):
		var p: int = g_board[i]
		if (p & (COLOR_WHITE | COLOR_BLACK)) > 0:
			var piece: int = p & 0xF
			var count: int = g_pieceCount[piece]
			g_pieceList[(piece << 4) | count] = i
			g_pieceIndex[i] = count
			g_pieceCount[piece] = count + 1


func ZbsetSeed(zb: Zobrist, n0: int) -> void:
	zb.mt[0] = n0 & 0xFFFFFFFF
	for i in range(1, Zobrist.N):
		var prev: int = zb.mt[i - 1]
		var s: int = (prev ^ (prev >> 26)) & 0xFFFFFFFF
		var hi: int = (1812433253 * ((s & 0xffff0000) >> 16)) & 0xFFFF
		zb.mt[i] = (((hi << 16) + 1812433253 * (s & 0x0000ffff) + i)) & 0xFFFFFFFF
	zb.mti = Zobrist.N


func Zbnext(zb: Zobrist, bits: int) -> int:
	if zb.mti >= Zobrist.N:
		for k in range(Zobrist.N - Zobrist.M):
			var x: int = (zb.mt[k] & 0x80000000) | (zb.mt[k + 1] & 0x7fffffff)
			zb.mt[k] = ((zb.mt[k + Zobrist.M] ^ (x >> 1)) ^ Zobrist.MAG01[x & 0x1]) & 0xFFFFFFFF

		for k in range(Zobrist.N - Zobrist.M, Zobrist.N - 1):
			var x: int = (zb.mt[k] & 0x80000000) | (zb.mt[k + 1] & 0x7fffffff)
			zb.mt[k] = ((zb.mt[k + (Zobrist.M - Zobrist.N)] ^ (x >> 1)) ^ Zobrist.MAG01[x & 0x1]) & 0xFFFFFFFF

		var xLast: int = (zb.mt[Zobrist.N - 1] & 0x80000000) | (zb.mt[0] & 0x7fffffff)
		zb.mt[Zobrist.N - 1] = ((zb.mt[Zobrist.M - 1] ^ (xLast >> 1)) ^ Zobrist.MAG01[xLast & 0x1]) & 0xFFFFFFFF
		zb.mti = 0

	var y: int = zb.mt[zb.mti]
	zb.mti += 1
	y ^= (y >> 11)
	y ^= ((y << 7) & 0x9d2c5680)
	y ^= ((y << 15) & 0xefc60000)
	y ^= (y >> 18)
	return (y >> (32 - bits)) & 0xFFFFFFFF


func ResetGame() -> void:
	var pieceDeltas: Array = [[], [], KNIGHT_DELTAS, BISHOP_DELTAS, ROOK_DELTAS, QUEEN_DELTAS, QUEEN_DELTAS]
	var mt := Zobrist.new()
	ZbsetSeed(mt, 0x1badf00d)

	for i in range(256):
		var base: int = i << 4
		for j in range(16):
			g_zobristLow[base + j] = Zbnext(mt, 32)
			g_zobristHigh[base + j] = Zbnext(mt, 32)

	g_zobristBlackLow = Zbnext(mt, 32)
	g_zobristBlackHigh = Zbnext(mt, 32)

	for row in range(8):
		for col in range(8):
			var sq: int = ((row + 2) << 4) | (col + 4)
			flipTable[sq] = (((7 - row) + 2) << 4) | (col + 4)

	MakeTable(PIECE_PAWN, PAWN_ADJ)
	MakeTable(PIECE_KNIGHT, KNIGHT_ADJ)
	MakeTable(PIECE_BISHOP, BISHOP_ADJ)
	MakeTable(PIECE_ROOK, ROOK_ADJ)
	MakeTable(PIECE_QUEEN, EMPTY_ADJ)
	MakeTable(PIECE_KING, KING_ADJ)

	var row: int = 0
	while row < 0x80:
		for col in range(8):
			var square: int = row | col
			var wIdx: int = COLOR_WHITE >> 3

			var idx1: int = square - (square - 17) + 128
			g_vectorDelta[(idx1 << 1) | wIdx] |= (1 << PIECE_PAWN)
			var idx2: int = square - (square - 15) + 128
			g_vectorDelta[(idx2 << 1) | wIdx] |= (1 << PIECE_PAWN)

			var idx3: int = square - (square + 17) + 128
			g_vectorDelta[idx3 << 1] |= (1 << PIECE_PAWN)
			var idx4: int = square - (square + 15) + 128
			g_vectorDelta[idx4 << 1] |= (1 << PIECE_PAWN)

			for i in range(PIECE_KNIGHT, PIECE_KING + 1):
				var deltas: PackedInt32Array = pieceDeltas[i]
				for dir in range(deltas.size()):
					var target: int = square + deltas[dir]
					while (target & 0x88) == 0:
						var index: int = square - target + 128
						g_vectorDelta[(index << 1) | wIdx] |= (1 << i)
						g_vectorDelta[index << 1] |= (1 << i)

						var flip: int = 1 if square < target else -1
						if (square & 0xF0) == (target & 0xF0):
							g_vectdelta[index] = flip * 1
						elif (square & 0x0F) == (target & 0x0F):
							g_vectdelta[index] = flip * 16
						elif (square % 15) == (target % 15):
							g_vectdelta[index] = flip * 15
						elif (square % 17) == (target % 17):
							g_vectdelta[index] = flip * 17

						if i == PIECE_KNIGHT:
							g_vectdelta[index] = deltas[dir]
							break
						if i == PIECE_KING:
							break
						target += deltas[dir]
		row += 0x10


func Search(maxPly: int) -> void:
	var alpha: int = MIN_EVAL
	var beta: int = MAX_EVAL
	var bestMove: int = 0
	var value: int = 0
	var i: int = 1

	g_nodeCount = 0
	g_qNodeCount = 0
	g_searchValid = true
	g_foundmove = 0
	g_finCnt = 0
	g_startTime = Time.get_ticks_msec()

	while i <= maxPly and g_searchValid:
		var tmp: int = AlphaBeta(i, 0, alpha, beta)
		if not g_searchValid:
			break

		value = tmp
		if value > alpha and value < beta:
			alpha = max(MIN_EVAL, value - 500)
			beta = min(MAX_EVAL, value + 500)
		elif alpha != MIN_EVAL:
			alpha = MIN_EVAL
			beta = MAX_EVAL
			i -= 1

		var hashIdx: int = g_hashKeyLow & HASH_MASK
		if g_hashFlags[hashIdx] != 0:
			bestMove = g_hashMove[hashIdx]

		finishPlyCallback(bestMove, value, i)
		i += 1

	g_foundmove = bestMove
	_last_search_score = value
	_last_search_ply = i - 1


func Mobility(color: int) -> int:
	var result: int = 0
	var enemy: int = 0x10 if color == 8 else 0x8
	var mobOffset: int = 0 if color == 8 else 256

	var mob: int = -3
	var pieceIdx: int = (color | 2) << 4
	var sfrom: int = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		mob += g_mobUnit[mobOffset + g_board[sfrom + 31]]
		mob += g_mobUnit[mobOffset + g_board[sfrom + 33]]
		mob += g_mobUnit[mobOffset + g_board[sfrom + 14]]
		mob += g_mobUnit[mobOffset + g_board[sfrom - 14]]
		mob += g_mobUnit[mobOffset + g_board[sfrom - 31]]
		mob += g_mobUnit[mobOffset + g_board[sfrom - 33]]
		mob += g_mobUnit[mobOffset + g_board[sfrom + 18]]
		mob += g_mobUnit[mobOffset + g_board[sfrom - 18]]
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1
	result += 65 * mob

	mob = -4
	pieceIdx = (color | 3) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		mob = AdjMob(sfrom, -15, mob, enemy)
		mob = AdjMob(sfrom, -17, mob, enemy)
		mob = AdjMob(sfrom, 15, mob, enemy)
		mob = AdjMob(sfrom, 17, mob, enemy)
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1
	result += 50 * mob

	mob = -4
	pieceIdx = (color | 4) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		mob = AdjMob(sfrom, -1, mob, enemy)
		mob = AdjMob(sfrom, 1, mob, enemy)
		mob = AdjMob(sfrom, -16, mob, enemy)
		mob = AdjMob(sfrom, 16, mob, enemy)
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1
	result += 25 * mob

	mob = -2
	pieceIdx = (color | 5) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		mob = AdjMob(sfrom, -15, mob, enemy)
		mob = AdjMob(sfrom, -17, mob, enemy)
		mob = AdjMob(sfrom, 15, mob, enemy)
		mob = AdjMob(sfrom, 17, mob, enemy)
		mob = AdjMob(sfrom, -1, mob, enemy)
		mob = AdjMob(sfrom, 1, mob, enemy)
		mob = AdjMob(sfrom, -16, mob, enemy)
		mob = AdjMob(sfrom, 16, mob, enemy)
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1
	result += 22 * mob

	return result


func AdjMob(sfrom: int, dto: int, mob: int, enemy: int) -> int:
	var sto: int = sfrom + dto
	while g_board[sto] == 0:
		sto += dto
		mob += 1
	if (g_board[sto] & enemy) > 0:
		mob += 1
	return mob


func Evaluate() -> int:
	var curEval: int = g_baseEval
	var mobility: int = Mobility(8) - Mobility(0)
	var evalAdjust: int = 0
	var kingBase: int = PIECE_KING << 8

	if g_pieceList[PIECE_QUEEN << 4] == 0:
		evalAdjust -= pieceSquareAdj[kingBase + g_pieceList[(COLOR_WHITE | PIECE_KING) << 4]]
	if g_pieceList[(COLOR_WHITE | PIECE_QUEEN) << 4] == 0:
		evalAdjust += pieceSquareAdj[kingBase + flipTable[g_pieceList[PIECE_KING << 4]]]

	if g_pieceCount[PIECE_BISHOP] >= 2:
		evalAdjust -= 500
	if g_pieceCount[PIECE_BISHOP | COLOR_WHITE] >= 2:
		evalAdjust += 500

	if g_toMove == 0:
		curEval -= mobility + evalAdjust
	else:
		curEval += mobility + evalAdjust

	return curEval


func ScoreMove(move: int) -> int:
	var moveTo: int = (move >> 8) & 0xFF
	var captured: int = g_board[moveTo] & 0x7
	var piece: int = g_board[move & 0xFF]
	if captured != 0:
		return (captured << 5) - (piece & 0x7)
	return historyTable[((piece & 0xF) << 8) | moveTo]


func QSearch(alpha: int, beta: int, ply: int) -> int:
	g_qNodeCount += 1

	var realEval: int = (MIN_EVAL + 1) if g_inCheck else Evaluate()
	if realEval >= beta:
		return realEval
	if realEval > alpha:
		alpha = realEval

	var moves: Array[int] = []
	var moveScores: Array[int] = []
	var wasInCheck: bool = g_inCheck

	if wasInCheck:
		GenerateCaptureMoves(moves)
		GenerateAllMoves(moves)
		moveScores.resize(moves.size())
		for i in range(moves.size()):
			moveScores[i] = ScoreMove(moves[i])
	else:
		GenerateCaptureMoves(moves)
		moveScores.resize(moves.size())
		for i in range(moves.size()):
			var mv: int = moves[i]
			var captured: int = g_board[(mv >> 8) & 0xFF] & 0x7
			var pieceType: int = g_board[mv & 0xFF] & 0x7
			moveScores[i] = (captured << 5) - pieceType

	var count: int = moves.size()
	for i in range(count):
		var bestMove: int = i
		for j in range(i + 1, count):
			if moveScores[j] > moveScores[bestMove]:
				bestMove = j

		if bestMove != i:
			var tmpMove: int = moves[i]
			moves[i] = moves[bestMove]
			moves[bestMove] = tmpMove

			var tmpScore: int = moveScores[i]
			moveScores[i] = moveScores[bestMove]
			moveScores[bestMove] = tmpScore

		var curMove: int = moves[i]
		if (wasInCheck or See(curMove)) and MakeMove(curMove):
			var value: int = -QSearch(-beta, -alpha, ply - 1)
			UnmakeMove(curMove)

			if value > realEval:
				if value >= beta:
					return value
				if value > alpha:
					alpha = value
				realEval = value

	if ply == 0 and (not wasInCheck):
		moves.clear()
		GenerateAllMoves(moves)
		count = moves.size()
		moveScores.resize(count)
		for i in range(count):
			moveScores[i] = ScoreMove(moves[i])

		for i in range(count):
			var bestMove: int = i
			for j in range(i + 1, count):
				if moveScores[j] > moveScores[bestMove]:
					bestMove = j

			if bestMove != i:
				var tmpMove: int = moves[i]
				moves[i] = moves[bestMove]
				moves[bestMove] = tmpMove

				var tmpScore: int = moveScores[i]
				moveScores[i] = moveScores[bestMove]
				moveScores[bestMove] = tmpScore

			var curMove: int = moves[i]
			if not MakeMove(curMove):
				continue

			var checking: bool = g_inCheck
			UnmakeMove(curMove)

			if (not checking) or (not See(curMove)):
				continue

			MakeMove(curMove)
			var value: int = -QSearch(-beta, -alpha, ply - 1)
			UnmakeMove(curMove)

			if value > realEval:
				if value >= beta:
					return value
				if value > alpha:
					alpha = value
				realEval = value

	return realEval


func MakeMove(move: int) -> bool:
	var sme: int = g_toMove >> 3
	var otherColor: int = 8 - g_toMove

	var flags: int = move & 0xFF0000
	var sto: int = (move >> 8) & 0xFF
	var sfrom: int = move & 0xFF
	var diff: int = sto - sfrom
	var captured: int = g_board[sto]
	var piece: int = g_board[sfrom]
	var epcEnd: int = sto

	g_finCnt += 1

	if (flags & MOVEFLAG_EPC) > 0:
		epcEnd = (sto + 0x10) if sme > 0 else (sto - 0x10)
		captured = g_board[epcEnd]
		g_board[epcEnd] = PIECE_EMPTY


	if g_moveCount >= g_moveUndoStack.size():
		g_moveUndoStack.append(UndoHist.new())

	var suh: UndoHist = g_moveUndoStack[g_moveCount]
	suh.move = move
	suh.ep = g_enPassentSquare
	suh.castleRights = g_castleRights
	suh.inCheck = g_inCheck
	suh.baseEval = g_baseEval
	suh.hashKeyLow = g_hashKeyLow
	suh.hashKeyHigh = g_hashKeyHigh
	suh.move50 = g_move50
	suh.captured = captured
	g_moveCount += 1

	g_enPassentSquare = -1

	if flags > 0:
		if (flags & MOVEFLAG_CASTLE_KING) > 0:
			if IsSquareAttackable(sfrom + 1, otherColor) or IsSquareAttackable(sfrom + 2, otherColor):
				g_moveCount -= 1
				return false

			var rook: int = g_board[sto + 1]
			var rookFull: int = rook & 0xF
			var zFrom: int = ((sto + 1) << 4) | rookFull
			var zTo: int = ((sto - 1) << 4) | rookFull
			g_hashKeyLow ^= g_zobristLow[zFrom] ^ g_zobristLow[zTo]
			g_hashKeyHigh ^= g_zobristHigh[zFrom] ^ g_zobristHigh[zTo]

			g_board[sto - 1] = rook
			g_board[sto + 1] = PIECE_EMPTY

			var rookBase: int = (rook & 0x7) << 8
			g_baseEval -= pieceSquareAdj[rookBase + (flipTable[sto + 1] if sme == 0 else (sto + 1))]
			g_baseEval += pieceSquareAdj[rookBase + (flipTable[sto - 1] if sme == 0 else (sto - 1))]

			var rookIndex: int = g_pieceIndex[sto + 1]
			g_pieceIndex[sto - 1] = rookIndex
			g_pieceList[(rookFull << 4) | rookIndex] = sto - 1

		elif (flags & MOVEFLAG_CASTLE_QUEEN) > 0:
			if IsSquareAttackable(sfrom - 1, otherColor) or IsSquareAttackable(sfrom - 2, otherColor):
				g_moveCount -= 1
				return false

			var rook: int = g_board[sto - 2]
			var rookFull: int = rook & 0xF
			var zFrom: int = ((sto - 2) << 4) | rookFull
			var zTo: int = ((sto + 1) << 4) | rookFull
			g_hashKeyLow ^= g_zobristLow[zFrom] ^ g_zobristLow[zTo]
			g_hashKeyHigh ^= g_zobristHigh[zFrom] ^ g_zobristHigh[zTo]

			g_board[sto + 1] = rook
			g_board[sto - 2] = PIECE_EMPTY

			var rookBase: int = (rook & 0x7) << 8
			g_baseEval -= pieceSquareAdj[rookBase + (flipTable[sto - 2] if sme == 0 else (sto - 2))]
			g_baseEval += pieceSquareAdj[rookBase + (flipTable[sto + 1] if sme == 0 else (sto + 1))]

			var rookIndex: int = g_pieceIndex[sto - 2]
			g_pieceIndex[sto + 1] = rookIndex
			g_pieceList[(rookFull << 4) | rookIndex] = sto + 1

	if captured > 0:
		var capturedType: int = captured & 0xF
		var capCount: int = g_pieceCount[capturedType] - 1
		g_pieceCount[capturedType] = capCount
		var lastPieceSquare: int = g_pieceList[(capturedType << 4) | capCount]

		g_pieceIndex[lastPieceSquare] = g_pieceIndex[epcEnd]
		g_pieceList[(capturedType << 4) | g_pieceIndex[lastPieceSquare]] = lastPieceSquare
		g_pieceList[(capturedType << 4) | capCount] = 0

		var capPt: int = captured & 0x7
		g_baseEval += MATERIAL_TABLE[capPt]
		g_baseEval += pieceSquareAdj[(capPt << 8) + (flipTable[epcEnd] if sme > 0 else epcEnd)]

		var zCap: int = (epcEnd << 4) | capturedType
		g_hashKeyLow ^= g_zobristLow[zCap]
		g_hashKeyHigh ^= g_zobristHigh[zCap]
		g_move50 = 0
	elif (piece & 0x7) == PIECE_PAWN:
		if diff < 0:
			diff = -diff
		if diff > 16:
			g_enPassentSquare = (sto + 0x10) if sme > 0 else (sto - 0x10)
		g_move50 = 0

	var pieceFull: int = piece & 0xF
	var zSfrom: int = (sfrom << 4) | pieceFull
	var zSto: int = (sto << 4) | pieceFull
	g_hashKeyLow ^= g_zobristLow[zSfrom] ^ g_zobristLow[zSto] ^ g_zobristBlackLow
	g_hashKeyHigh ^= g_zobristHigh[zSfrom] ^ g_zobristHigh[zSto] ^ g_zobristBlackHigh

	g_castleRights &= (CASTLE_RIGHTS_MASK[sfrom] & CASTLE_RIGHTS_MASK[sto])
	g_baseEval -= pieceSquareAdj[((piece & 0x7) << 8) + (flipTable[sfrom] if sme == 0 else sfrom)]

	g_pieceIndex[sto] = g_pieceIndex[sfrom]
	g_pieceList[(pieceFull << 4) | g_pieceIndex[sto]] = sto

	if (flags & MOVEFLAG_PROMOTION) > 0:
		var newPiece: int = piece & (~0x7)
		if (flags & MOVEFLAG_PROMOTE_KNIGHT) > 0:
			newPiece |= PIECE_KNIGHT
		elif (flags & MOVEFLAG_PROMOTE_QUEEN) > 0:
			newPiece |= PIECE_QUEEN
		elif (flags & MOVEFLAG_PROMOTE_BISHOP) > 0:
			newPiece |= PIECE_BISHOP
		else:
			newPiece |= PIECE_ROOK

		var promoteType: int = newPiece & 0xF
		var zNew: int = (sto << 4) | promoteType
		g_hashKeyLow ^= g_zobristLow[zSto] ^ g_zobristLow[zNew]
		g_hashKeyHigh ^= g_zobristHigh[zSto] ^ g_zobristHigh[zNew]
		g_board[sto] = newPiece

		var newPt: int = newPiece & 0x7
		g_baseEval += pieceSquareAdj[(newPt << 8) + (flipTable[sto] if sme == 0 else sto)]
		g_baseEval -= MATERIAL_TABLE[PIECE_PAWN]
		g_baseEval += MATERIAL_TABLE[newPt]

		var pawnCount: int = g_pieceCount[pieceFull] - 1
		g_pieceCount[pieceFull] = pawnCount
		var lastPawnSquare: int = g_pieceList[(pieceFull << 4) | pawnCount]
		g_pieceIndex[lastPawnSquare] = g_pieceIndex[sto]
		g_pieceList[(pieceFull << 4) | g_pieceIndex[lastPawnSquare]] = lastPawnSquare
		g_pieceList[(pieceFull << 4) | pawnCount] = 0

		var promCount: int = g_pieceCount[promoteType]
		g_pieceIndex[sto] = promCount
		g_pieceList[(promoteType << 4) | promCount] = sto
		g_pieceCount[promoteType] = promCount + 1
	else:
		g_board[sto] = g_board[sfrom]
		g_baseEval += pieceSquareAdj[((piece & 0x7) << 8) + (flipTable[sto] if sme == 0 else sto)]

	g_board[sfrom] = PIECE_EMPTY
	g_toMove = otherColor
	g_baseEval = -g_baseEval

	var myKingPos: int = g_pieceList[(PIECE_KING | (8 - g_toMove)) << 4]
	if ((piece & 0x7) == PIECE_KING) or g_inCheck:
		if IsSquareAttackable(myKingPos, otherColor):
			UnmakeMove(move)
			return false
	else:
		if ExposesCheck(sfrom, myKingPos):
			UnmakeMove(move)
			return false
		if epcEnd != sto and ExposesCheck(epcEnd, myKingPos):
			UnmakeMove(move)
			return false

	g_inCheck = false
	var theirKingPos: int = g_pieceList[(PIECE_KING | g_toMove) << 4]

	if flags <= MOVEFLAG_EPC:
		g_inCheck = IsSquareAttackableFrom(theirKingPos, sto)
		if not g_inCheck:
			g_inCheck = ExposesCheck(sfrom, theirKingPos)
			if (not g_inCheck) and epcEnd != sto:
				g_inCheck = ExposesCheck(epcEnd, theirKingPos)
	else:
		g_inCheck = IsSquareAttackable(theirKingPos, 8 - g_toMove)

	if g_moveCount > g_repMoveStack.size():
		g_repMoveStack.resize(g_moveCount + 256)

	g_repMoveStack[g_moveCount - 1] = g_hashKeyLow
	g_move50 += 1

	return true


func UnmakeMove(move: int) -> void:
	g_toMove = 8 - g_toMove
	g_baseEval = -g_baseEval
	g_moveCount -= 1

	var suh: UndoHist = g_moveUndoStack[g_moveCount]
	var flags: int = move & 0xFF0000
	var captured: int = suh.captured
	var sto: int = (move >> 8) & 0xFF
	var sfrom: int = move & 0xFF
	var piece: int = g_board[sto]

	g_enPassentSquare = suh.ep
	g_castleRights = suh.castleRights
	g_inCheck = suh.inCheck
	g_baseEval = suh.baseEval
	g_hashKeyLow = suh.hashKeyLow
	g_hashKeyHigh = suh.hashKeyHigh
	g_move50 = suh.move50

	if flags > 0:
		if (flags & MOVEFLAG_CASTLE_KING) > 0:
			var rook: int = g_board[sto - 1]
			g_board[sto + 1] = rook
			g_board[sto - 1] = PIECE_EMPTY
			var rookIndex: int = g_pieceIndex[sto - 1]
			g_pieceIndex[sto + 1] = rookIndex
			g_pieceList[((rook & 0xF) << 4) | rookIndex] = sto + 1
		elif (flags & MOVEFLAG_CASTLE_QUEEN) > 0:
			var rook: int = g_board[sto + 1]
			g_board[sto - 2] = rook
			g_board[sto + 1] = PIECE_EMPTY
			var rookIndex: int = g_pieceIndex[sto + 1]
			g_pieceIndex[sto - 2] = rookIndex
			g_pieceList[((rook & 0xF) << 4) | rookIndex] = sto - 2

	if (flags & MOVEFLAG_PROMOTION) > 0:
		piece = (g_board[sto] & (~0x7)) | PIECE_PAWN
		g_board[sfrom] = piece

		var pawnType: int = piece & 0xF
		var promoteType: int = g_board[sto] & 0xF

		var promCount: int = g_pieceCount[promoteType] - 1
		g_pieceCount[promoteType] = promCount
		var lastPromoteSquare: int = g_pieceList[(promoteType << 4) | promCount]
		g_pieceIndex[lastPromoteSquare] = g_pieceIndex[sto]
		g_pieceList[(promoteType << 4) | g_pieceIndex[lastPromoteSquare]] = lastPromoteSquare
		g_pieceList[(promoteType << 4) | promCount] = 0

		var pawnCount: int = g_pieceCount[pawnType]
		g_pieceIndex[sto] = pawnCount
		g_pieceList[(pawnType << 4) | pawnCount] = sto
		g_pieceCount[pawnType] = pawnCount + 1
	else:
		g_board[sfrom] = g_board[sto]

	var epcEnd: int = sto
	if (flags & MOVEFLAG_EPC) > 0:
		epcEnd = (sto + 0x10) if g_toMove == COLOR_WHITE else (sto - 0x10)
		g_board[sto] = PIECE_EMPTY

	g_board[epcEnd] = captured

	g_pieceIndex[sfrom] = g_pieceIndex[sto]
	g_pieceList[((piece & 0xF) << 4) | g_pieceIndex[sfrom]] = sfrom

	if captured > 0:
		var captureType: int = captured & 0xF
		var capCount: int = g_pieceCount[captureType]
		g_pieceIndex[epcEnd] = capCount
		g_pieceList[(captureType << 4) | capCount] = epcEnd
		g_pieceCount[captureType] = capCount + 1


func ExposesCheck(sfrom: int, kingPos: int) -> bool:
	var index: int = kingPos - sfrom + 128
	if (g_vectorDelta[index << 1] & (1 << PIECE_QUEEN)) != 0:
		var delta: int = g_vectdelta[index]
		var pos: int = kingPos + delta
		while g_board[pos] == 0:
			pos += delta

		var piece: int = g_board[pos]
		if ((piece & (g_board[kingPos] ^ 0x18)) & 0x18) == 0:
			return false

		var backwardIndex: int = pos - kingPos + 128
		return (g_vectorDelta[(backwardIndex << 1) | ((piece >> 3) & 1)] & (1 << (piece & 0x7))) != 0

	return false


func IsSquareOnPieceLine(target: int, sfrom: int) -> bool:
	var index: int = sfrom - target + 128
	var piece: int = g_board[sfrom]
	return (g_vectorDelta[(index << 1) | ((piece >> 3) & 1)] & (1 << (piece & 0x7))) > 0


func GetMoveSAN(move: int, validMoves: Array[int]) -> String:
	var sfrom: int = move & 0xFF
	var sto: int = (move >> 8) & 0xFF

	if (move & MOVEFLAG_CASTLE_KING) > 0:
		return "O-O"
	if (move & MOVEFLAG_CASTLE_QUEEN) > 0:
		return "O-O-O"

	var pieceType: int = g_board[sfrom] & 0x7
	var result: String = PIECE_CHAR_LIST[pieceType].to_upper()
	if pieceType == PIECE_PAWN:
		result = ""

	var dupe: bool = false
	var rowDiff: bool = true
	var colDiff: bool = true

	if validMoves.is_empty():
		validMoves = GenerateValidMoves()

	for vm in validMoves:
		var moveFrom: int = vm & 0xFF
		var moveTo: int = (vm >> 8) & 0xFF
		if moveFrom != sfrom and moveTo == sto and ((g_board[moveFrom] & 0x7) == pieceType):
			dupe = true
			if (moveFrom & 0xF0) == (sfrom & 0xF0):
				rowDiff = false
			if (moveFrom & 0x0F) == (sfrom & 0x0F):
				colDiff = false

	var fmove: String = FormatSquare(sfrom)
	if dupe:
		if colDiff:
			result += fmove[0]
		elif rowDiff:
			result += fmove[1]
		else:
			result += fmove
	elif pieceType == PIECE_PAWN and g_board[sto] != 0:
		result += fmove[0]

	if g_board[sto] != 0 or ((move & MOVEFLAG_EPC) > 0):
		result += "x"

	result += FormatSquare(sto)

	if (move & MOVEFLAG_PROMOTION) > 0:
		if (move & MOVEFLAG_PROMOTE_BISHOP) > 0: result += "=B"
		elif (move & MOVEFLAG_PROMOTE_KNIGHT) > 0: result += "=N"
		elif (move & MOVEFLAG_PROMOTE_QUEEN) > 0: result += "=Q"
		else: result += "=R"

	MakeMove(move)
	if g_inCheck:
		var posmoves: Array[int] = GenerateValidMoves()
		result += "#" if posmoves.is_empty() else "+"
	UnmakeMove(move)

	return result


func GenerateValidMoves() -> Array[int]:
	var moveList: Array[int] = []
	var allMoves: Array[int] = []
	GenerateCaptureMoves(allMoves)
	GenerateAllMoves(allMoves)

	for i in range(allMoves.size() - 1, -1, -1):
		var mv: int = allMoves[i]
		if MakeMove(mv):
			moveList.append(mv)
			UnmakeMove(mv)
	return moveList


func GenerateAllMoves(moveStack: Array[int]) -> void:
	var pieceIdx: int = (g_toMove | 1) << 4
	var sfrom: int = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		GeneratePawnMoves(moveStack, sfrom)
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 2) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in KNIGHT_DELTAS:
			if g_board[sfrom + dt] == 0:
				moveStack.append(sfrom | ((sfrom + dt) << 8))
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 3) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in BISHOP_DELTAS:
			var sto: int = sfrom + dt
			while g_board[sto] == 0:
				moveStack.append(sfrom | (sto << 8))
				sto += dt
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 4) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in ROOK_DELTAS:
			var sto: int = sfrom + dt
			while g_board[sto] == 0:
				moveStack.append(sfrom | (sto << 8))
				sto += dt
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 5) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in QUEEN_DELTAS:
			var sto: int = sfrom + dt
			while g_board[sto] == 0:
				moveStack.append(sfrom | (sto << 8))
				sto += dt
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 6) << 4
	sfrom = g_pieceList[pieceIdx]
	for dt in QUEEN_DELTAS:
		if g_board[sfrom + dt] == 0:
			moveStack.append(sfrom | ((sfrom + dt) << 8))

	if not g_inCheck:
		var castleRights: int = g_castleRights if g_toMove != 0 else (g_castleRights >> 2)
		if (castleRights & 1) > 0:
			if g_board[sfrom + 1] == PIECE_EMPTY and g_board[sfrom + 2] == PIECE_EMPTY:
				moveStack.append(sfrom | ((sfrom + 2) << 8) | MOVEFLAG_CASTLE_KING)
		if (castleRights & 2) > 0:
			if g_board[sfrom - 1] == PIECE_EMPTY and g_board[sfrom - 2] == PIECE_EMPTY and g_board[sfrom - 3] == PIECE_EMPTY:
				moveStack.append(sfrom | ((sfrom - 2) << 8) | MOVEFLAG_CASTLE_QUEEN)


func GenerateCaptureMoves(moveStack: Array[int]) -> void:
	var inc: int = -16 if g_toMove == 8 else 16
	var enemy: int = 0x10 if g_toMove == 8 else 0x8

	var pieceIdx: int = (g_toMove | 1) << 4
	var sfrom: int = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		var sto1: int = sfrom + inc - 1
		if (g_board[sto1] & enemy) > 0:
			MovePawnTo(moveStack, sfrom, sto1)
		var sto2: int = sfrom + inc + 1
		if (g_board[sto2] & enemy) > 0:
			MovePawnTo(moveStack, sfrom, sto2)
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	if g_enPassentSquare != -1:
		var epInc: int = -16 if g_toMove == COLOR_WHITE else 16
		var pawn: int = g_toMove | PIECE_PAWN
		var epFrom1: int = g_enPassentSquare - (epInc + 1)
		if (g_board[epFrom1] & 0xF) == pawn:
			moveStack.append(epFrom1 | (g_enPassentSquare << 8) | MOVEFLAG_EPC)
		var epFrom2: int = g_enPassentSquare - (epInc - 1)
		if (g_board[epFrom2] & 0xF) == pawn:
			moveStack.append(epFrom2 | (g_enPassentSquare << 8) | MOVEFLAG_EPC)

	pieceIdx = (g_toMove | 2) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in KNIGHT_DELTAS:
			if (g_board[sfrom + dt] & enemy) > 0:
				moveStack.append(sfrom | ((sfrom + dt) << 8))
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 3) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in BISHOP_DELTAS:
			var sto: int = sfrom + dt
			while g_board[sto] == 0:
				sto += dt
			if (g_board[sto] & enemy) > 0:
				moveStack.append(sfrom | (sto << 8))
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 4) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in ROOK_DELTAS:
			var sto: int = sfrom + dt
			while g_board[sto] == 0:
				sto += dt
			if (g_board[sto] & enemy) > 0:
				moveStack.append(sfrom | (sto << 8))
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 5) << 4
	sfrom = g_pieceList[pieceIdx]
	pieceIdx += 1
	while sfrom != 0:
		for dt in QUEEN_DELTAS:
			var sto: int = sfrom + dt
			while g_board[sto] == 0:
				sto += dt
			if (g_board[sto] & enemy) > 0:
				moveStack.append(sfrom | (sto << 8))
		sfrom = g_pieceList[pieceIdx]
		pieceIdx += 1

	pieceIdx = (g_toMove | 6) << 4
	sfrom = g_pieceList[pieceIdx]
	for dt in QUEEN_DELTAS:
		if (g_board[sfrom + dt] & enemy) > 0:
			moveStack.append(sfrom | ((sfrom + dt) << 8))


func MovePawnTo(moveStack: Array[int], start: int, square: int) -> void:
	var row: int = square & 0xF0
	if row == 0x90 or row == 0x20:
		var base: int = start | (square << 8) | MOVEFLAG_PROMOTION
		moveStack.append(base | MOVEFLAG_PROMOTE_QUEEN)
		moveStack.append(base | MOVEFLAG_PROMOTE_KNIGHT)
		moveStack.append(base | MOVEFLAG_PROMOTE_BISHOP)
		moveStack.append(base)
	else:
		moveStack.append(start | (square << 8))


func GeneratePawnMoves(moveStack: Array[int], sfrom: int) -> void:
	var color: int = g_board[sfrom] & COLOR_WHITE
	var inc: int = -16 if color == COLOR_WHITE else 16
	var sto: int = sfrom + inc
	if g_board[sto] == 0:
		MovePawnTo(moveStack, sfrom, sto)
		if (((sfrom & 0xF0) == 0x30 and color != COLOR_WHITE) or ((sfrom & 0xF0) == 0x80 and color == COLOR_WHITE)):
			sto += inc
			if g_board[sto] == 0:
				moveStack.append(sfrom | (sto << 8))


func See(move: int) -> bool:
	var sfrom: int = move & 0xFF
	var sto: int = (move >> 8) & 0xFF
	var fromPiece: int = g_board[sfrom]
	var sus: int = COLOR_WHITE if (fromPiece & COLOR_WHITE) > 0 else 0
	var sthem: int = 8 - sus

	var fromValue: int = SEE_VALUES[fromPiece & 0xF]
	var toValue: int = SEE_VALUES[g_board[sto] & 0xF]
	var seeValue: int = toValue - fromValue

	if fromValue <= toValue or (move >> 16) > 0:
		return true

	var inc: int = -16 if (fromPiece & COLOR_WHITE) > 0 else 16
	var captureDeficit: int = fromValue - toValue

	if ((g_board[sto + inc + 1] & 0xF) == (PIECE_PAWN | sthem)) or ((g_board[sto + inc - 1] & 0xF) == (PIECE_PAWN | sthem)):
		return false

	var themCount: int = SeeAddKnightAttacks(sto, sthem, g_seeThemAttacks, 0)
	if themCount != 0 and captureDeficit > SEE_VALUES[PIECE_KNIGHT]:
		return false

	g_board[sfrom] = 0
	for pieceType in range(PIECE_BISHOP, PIECE_QUEEN + 1):
		var prevCount: int = themCount
		themCount = SeeAddSliderAttacks(sto, sthem, g_seeThemAttacks, themCount, pieceType)
		if themCount > prevCount and captureDeficit > SEE_VALUES[pieceType]:
			g_board[sfrom] = fromPiece
			return false

	if ((g_board[sto - inc + 1] & 0xF) == (PIECE_PAWN | sus)) or ((g_board[sto - inc - 1] & 0xF) == (PIECE_PAWN | sus)):
		g_board[sfrom] = fromPiece
		return true

	themCount = SeeAddSliderAttacks(sto, sthem, g_seeThemAttacks, themCount, PIECE_KING)

	var usCount: int = SeeAddKnightAttacks(sto, sus, g_seeUsAttacks, 0)
	for pieceType in range(PIECE_BISHOP, PIECE_KING + 1):
		usCount = SeeAddSliderAttacks(sto, sus, g_seeUsAttacks, usCount, pieceType)

	g_board[sfrom] = fromPiece

	while true:
		var capturingPieceValue: int = 1000
		var capturingPieceIndex: int = -1

		for i in range(themCount):
			var sq: int = g_seeThemAttacks[i]
			if sq != 0:
				var pv: int = SEE_VALUES[g_board[sq] & 0x7]
				if pv < capturingPieceValue:
					capturingPieceValue = pv
					capturingPieceIndex = i

		if capturingPieceIndex == -1:
			return true

		seeValue += capturingPieceValue
		if seeValue < 0:
			return false

		var capturingPieceSquare: int = g_seeThemAttacks[capturingPieceIndex]
		g_seeThemAttacks[capturingPieceIndex] = 0

		var xrayResult: int = SeeAddXrayAttack(sto, capturingPieceSquare, sus, usCount, themCount)
		usCount = xrayResult & 0xFF
		themCount = xrayResult >> 8

		capturingPieceValue = 1000
		capturingPieceIndex = -1

		for i in range(usCount):
			var sq: int = g_seeUsAttacks[i]
			if sq != 0:
				var pv: int = SEE_VALUES[g_board[sq] & 0x7]
				if pv < capturingPieceValue:
					capturingPieceValue = pv
					capturingPieceIndex = i

		if capturingPieceIndex == -1:
			return false

		seeValue -= capturingPieceValue
		if seeValue >= 0:
			return true

		capturingPieceSquare = g_seeUsAttacks[capturingPieceIndex]
		g_seeUsAttacks[capturingPieceIndex] = 0

		xrayResult = SeeAddXrayAttack(sto, capturingPieceSquare, sus, usCount, themCount)
		usCount = xrayResult & 0xFF
		themCount = xrayResult >> 8

	return true


func SeeAddXrayAttack(target: int, square: int, sus: int, usCount: int, themCount: int) -> int:
	var index: int = square - target + 128
	var delta: int = -g_vectdelta[index]
	if delta == 0:
		return usCount | (themCount << 8)

	square += delta
	while g_board[square] == 0:
		square += delta

	if ((g_board[square] & 0x18) > 0) and IsSquareOnPieceLine(target, square):
		if (g_board[square] & 8) == sus:
			g_seeUsAttacks[usCount] = square
			usCount += 1
		else:
			g_seeThemAttacks[themCount] = square
			themCount += 1

	return usCount | (themCount << 8)


func SeeAddKnightAttacks(target: int, sus: int, attacks: PackedInt32Array, count: int) -> int:
	var pieceIdx: int = (sus | PIECE_KNIGHT) << 4
	var attackerSq: int = g_pieceList[pieceIdx]
	pieceIdx += 1
	while attackerSq != 0:
		if IsSquareOnPieceLine(target, attackerSq):
			attacks[count] = attackerSq
			count += 1
		attackerSq = g_pieceList[pieceIdx]
		pieceIdx += 1
	return count


func SeeAddSliderAttacks(target: int, sus: int, attacks: PackedInt32Array, count: int, pieceType: int) -> int:
	var pieceIdx: int = (sus | pieceType) << 4
	var attackerSq: int = g_pieceList[pieceIdx]
	pieceIdx += 1
	while attackerSq != 0:
		if IsSquareAttackableFrom(target, attackerSq):
			attacks[count] = attackerSq
			count += 1
		attackerSq = g_pieceList[pieceIdx]
		pieceIdx += 1
	return count


func FormatMove(move: int) -> String:
	var result: String = FormatSquare(move & 0xFF) + FormatSquare((move >> 8) & 0xFF)
	if (move & MOVEFLAG_PROMOTION) > 0:
		if (move & MOVEFLAG_PROMOTE_BISHOP) > 0: result += "b"
		elif (move & MOVEFLAG_PROMOTE_KNIGHT) > 0: result += "n"
		elif (move & MOVEFLAG_PROMOTE_QUEEN) > 0: result += "q"
		else: result += "r"
	return result


func PVFromHash(move: int, ply: int) -> String:
	if ply == 0 or move == 0:
		return ""
	var pvString: String = " " + GetMoveSAN(move, [])
	if MakeMove(move):
		var hashIdx: int = g_hashKeyLow & HASH_MASK
		if g_hashLock[hashIdx] == g_hashKeyHigh and g_hashMove[hashIdx] != 0:
			pvString += PVFromHash(g_hashMove[hashIdx], ply - 1)
		UnmakeMove(move)
	return pvString


func BuildPVMessage(bestMove: int, value: int, ply: int) -> String:
	var totalNodes: int = g_nodeCount + g_qNodeCount
	return "Ply:%d Score:%d Nodes:%d%s" % [ply, value, totalNodes, PVFromHash(bestMove, 15)]


func finishPlyCallback(bestMove: int, value: int, ply: int) -> void:
	if bestMove != 0:
		var uci: String = FormatMove(bestMove)
		var msg: String = BuildPVMessage(bestMove, value, ply)
		call_deferred("emit_signal", "ply_finished", uci, value, ply, msg)
