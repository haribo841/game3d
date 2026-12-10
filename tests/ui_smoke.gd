extends SceneTree
## Opens the test screen without a window and presses every button once.
##   godot --headless --path . --script res://tests/ui_smoke.gd

func _initialize() -> void:
	var scene = load("res://ui/main.tscn").instantiate()
	root.add_child(scene)
	_run(scene)


func _run(scene) -> void:
	await process_frame
	var bad := 0
	for step in ["welcome", "duel", "skirmish", "watched", "big", "tuning", "calibrate"]:
		match step:
			"duel":
				scene._on_duel()
			"skirmish":
				scene._on_skirmish()
			"watched":
				await scene._on_watched()
			"big":
				await scene._on_big()
			"tuning":
				await scene._on_tuning()
			"calibrate":
				await scene._on_calibrate()
		var text: String = scene._log.get_parsed_text()
		var broken := text.contains("[color") or text.contains("[/") or text.contains("[b]") or text.contains("[cell")
		if broken:
			bad += 1
		print("=== %s: %d characters%s" % [step, text.length(), "  BROKEN BBCODE" if broken else ""])
		print(text.substr(0, 1800))
		print("...")
		print(text.substr(maxi(0, text.length() - 900)))
	print("UI SMOKE: %s" % ("FAIL" if bad > 0 else "ok"))
	quit(1 if bad > 0 else 0)
