extends SceneTree
## Prints a freshly measured TABLE and WOUNDS for data/quick_tables.gd.
##   godot --headless --path . --script res://tests/calibrate.gd

func _init() -> void:
	var start := Time.get_ticks_msec()
	var result := Tuning.calibrate(5000)
	print(Tuning.calibration_code(result))
	print("took %d ms" % (Time.get_ticks_msec() - start))
	quit()
