extends SceneTree
## Headless listening-preview exporter: --script res://scripts/export_qte_sounds.gd -- OUTPUT_DIR
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Supply an output directory")
		quit(1)
		return
	var directory := args[0]
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		quit(1)
		return
	var synth = load("res://scripts/audio_manager.gd").new()
	for key in synth.QTE_SFX:
		var wav: AudioStreamWAV = synth._make_blip(key)
		if wav.save_to_wav(directory.path_join(key + ".wav")) != OK:
			synth.free()
			quit(1)
			return
		print("WROTE ", directory.path_join(key + ".wav"))
	synth.free()
	quit(0)
