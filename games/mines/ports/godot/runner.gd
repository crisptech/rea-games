# Runner protocol: a case on stdin, {trace, tapeUsed} on stdout.
# godot --headless --quiet --path ports/godot --script runner.gd < case.json
extends SceneTree

const Mines := preload("res://mines.gd")

func _init() -> void:
	# one line of JSON, as the runner protocol sends it (a pipe cannot be opened as a file here)
	var text := OS.read_string_from_stdin(1 << 25)
	var c = JSON.parse_string(text)
	if c == null:
		printerr("runner: no case on stdin")
		quit(1) # a script error would leave the engine running forever
		return
	var g = Mines.new(c["tape"])
	var trace := [g.snapshot()]
	for i in c["inputs"]:
		g.step(int(i.get("dt", 0)), i.get("action", null))
		trace.append(g.snapshot())
		if g.overrun:
			printerr("runner: the port asked for more random numbers than the original used")
			quit(1)
			return
	print(JSON.stringify({"trace": trace, "tapeUsed": g.used}))
	quit()
