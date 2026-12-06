# Mines, written from games/mines/GAME.md. Grids are indexed [x][y], column first, like the recording.
extends RefCounted

const COLS := 30
const ROWS := 20
const EASY := 9
const MEDIUM := 6
const INSANE := 3
const NEVER := -1 # a flag or revealed cell nobody has touched (undefined in the original)
const UNSET := -2 # a field cell that is not generated yet

var difficulty := 0
var first_click := true
var gameover := false
var status := "Game on :)"
var total_mines := 0
var total_flags := 0
var elapsed_time := 0
var timer_ms := 0
var field: Array = []
var revealed: Array = []
var flags: Array = [] # NEVER, 0 (was flagged, then unflagged) or 1 (flagged)
var tape: Array = []
var used := 0
var overrun := false # the port asked for more tape than recorded (the runner reports it)

func _init(p_tape: Array) -> void:
	tape = p_tape
	reset_board(0)

# the next recorded random number; running out of tape sets `overrun`, which the runner reports
func rng() -> float:
	if used >= tape.size():
		overrun = true
		return 0.5 # a safe cell, so the first-click loop ends
	var v: float = tape[used]
	used += 1
	return v

func grid(fill: int) -> Array:
	var g := []
	for x in COLS:
		var col := []
		col.resize(ROWS)
		col.fill(fill)
		g.append(col)
	return g

func reset_board(p_difficulty: int) -> void:
	difficulty = p_difficulty
	first_click = true
	gameover = false
	status = "Game on :)"
	total_mines = 0
	total_flags = 0
	elapsed_time = 0
	timer_ms = 0
	field = grid(UNSET)
	revealed = grid(NEVER)
	flags = grid(NEVER)

# 600 draws, column by column; a draw below 1 / difficulty is a mine
func generate_field() -> void:
	var f := grid(0)
	for x in COLS:
		for y in ROWS:
			var v := int(floorf(rng() * difficulty - 1.0))
			if v > 0:
				v = 0
			f[x][y] = v
	var mines := 0
	for x in COLS:
		for y in ROWS:
			if f[x][y] != -1:
				continue
			mines += 1
			for dx in [0, 1, -1]:
				for dy in [0, 1, -1]:
					var nx: int = x + dx
					var ny: int = y + dy
					if nx >= 0 and nx < COLS and ny >= 0 and ny < ROWS and f[nx][ny] > -1:
						f[nx][ny] += 1
	field = f
	total_mines = mines

func is_revealed(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y >= 0 and y < ROWS and revealed[x][y] > NEVER

# the original's flag test is `flags > -1`, so a cell that was unflagged (0) still counts
func counts_as_flag(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y >= 0 and y < ROWS and flags[x][y] > NEVER

# an explicit stack instead of recursion: a long corridor of zeros would nest 600 calls deep
func reveal_cell(sx: int, sy: int) -> void:
	var todo := [Vector2i(sx, sy)]
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= COLS or p.y >= ROWS or is_revealed(p.x, p.y):
			continue
		revealed[p.x][p.y] = 1
		if field[p.x][p.y] == -1:
			gameover = true
			status = "Game over :("
			continue
		if field[p.x][p.y] == 0:
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					todo.append(Vector2i(p.x + dx, p.y + dy))

func check_win() -> void:
	var flagged := 0
	for x in COLS:
		for y in ROWS:
			if flags[x][y] == 1 and field[x][y] == -1:
				flagged += 1
	if flagged == total_mines:
		gameover = true
		status = "You won! :D"

func handle_click(button: String, x: int, y: int) -> void:
	if gameover or difficulty == 0:
		return
	if x < 0 or y < 0 or x >= COLS or y >= ROWS:
		return
	if button == "left":
		if flags[x][y] == 1:
			return
		if first_click:
			generate_field()
			while field[x][y] == -1:
				generate_field()
			first_click = false
			timer_ms = 0
		reveal_cell(x, y)
	elif button == "right":
		if is_revealed(x, y):
			var near := 0
			var to_reveal := []
			for dx in [0, 1, -1]:
				for dy in [0, 1, -1]:
					if counts_as_flag(x + dx, y + dy):
						near += 1
					else:
						to_reveal.append(Vector2i(x + dx, y + dy))
			if near == field[x][y]:
				for p in to_reveal:
					reveal_cell(p.x, p.y)
			return
		if first_click:
			return
		if flags[x][y] != 1:
			flags[x][y] = 1
			total_flags += 1
		else:
			flags[x][y] = 0
			total_flags -= 1
		check_win()

func step(dt: int, action) -> void:
	if action is Dictionary:
		match action["type"]:
			"difficulty":
				reset_board({"easy": EASY, "medium": MEDIUM, "insane": INSANE}[action["value"]])
			"reset":
				reset_board(difficulty)
			"switch":
				reset_board(0)
			"click":
				handle_click(action["button"], int(action["x"]), int(action["y"]))
	if dt > 0 and not first_click and not gameover:
		timer_ms += dt
		var ticks := timer_ms / 1000
		if ticks > 0:
			elapsed_time += ticks
			timer_ms -= ticks * 1000

func snapshot() -> Dictionary:
	var mines := []
	var rev := []
	var fl := []
	for y in ROWS:
		var m_row := ""
		var r_row := ""
		var f_row := ""
		for x in COLS:
			var mv: int = field[x][y]
			m_row += "." if mv == UNSET else ("*" if mv == -1 else str(mv))
			r_row += "1" if revealed[x][y] == 1 else "."
			var fv: int = flags[x][y]
			f_row += "F" if fv == 1 else ("u" if fv == 0 else ".")
		mines.append(m_row)
		rev.append(r_row)
		fl.append(f_row)
	return {
		"screen": "start" if difficulty == 0 else "game",
		"difficulty": difficulty,
		"firstClick": first_click,
		"gameover": gameover,
		"status": status,
		"totalMines": total_mines,
		"totalFlags": total_flags,
		"elapsedTime": elapsed_time,
		"mines": mines,
		"revealed": rev,
		"flags": fl,
	}
