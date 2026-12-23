extends SceneTree
## Runs every tests/test_*.gd in its own process, side by side.


func _init() -> void:
	var running := {}
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			running[f] = OS.execute_with_pipe(OS.get_executable_path(), ["--headless", "--path",
				ProjectSettings.globalize_path("res://"), "--script", "res://tests/" + f], false)
	var failed := running.is_empty()
	for f: String in running:
		running[f]["text"] = ""
	while not running.is_empty():
		OS.delay_msec(20)
		for f: String in running.keys():
			var p: Dictionary = running[f]
			if not p.has("pid"):
				print("could not start ", f)
				failed = true
				running.erase(f)
				continue
			var alive := OS.is_process_running(p.pid)
			# Both pipes are emptied all the time, so a test that prints a lot cannot get stuck.
			for pipe: FileAccess in [p.stdio, p.stderr]:
				while true:
					var part := pipe.get_buffer(4096)
					p.text += part.get_string_from_utf8()
					if part.size() < 4096:
						break
			if alive:
				continue
			running.erase(f)
			for line: String in p.text.split("\n"):
				if line.strip_edges() != "" and not line.begins_with("Godot Engine"):
					print(line.strip_edges(false, true))
			failed = failed or OS.get_process_exit_code(p.pid) != 0 or p.text.contains("SCRIPT ERROR") or not p.text.contains(f)
	print("FAILED" if failed else "All tests passed")
	quit(1 if failed else 0)
