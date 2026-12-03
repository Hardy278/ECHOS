extends Node
func _ready() -> void:
	_run.call_deferred()
func _run() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i in 3: await get_tree().physics_frame
	var door := (load("res://scenes/door.tscn") as PackedScene).instantiate()
	door.id = &"test_door"
	door.channels = [&"test_a", &"test_b"]
	main.get_node("Rooms").get("current").add_child(door)
	await get_tree().process_frame
	print("door channels=", door.channels, " all=", Channels.is_all_fired(door.channels), " comp=", Channels.completes_door(&"test_a"))
	Channels.fire(&"test_a")
	await get_tree().process_frame
	print("live=", Audio._live.size(), " last=", Audio._last)
	for e in Audio._live:
		print("profile=", e.profile.resource_path)
	get_tree().quit()
