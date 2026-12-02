extends Control

static var _went_to_settings : bool = false

func _ready() -> void:
	await get_tree().process_frame
	
	_went_to_settings = false

func _on_solo_button_pressed() -> void:
	Song.set_bus_type(Song.BusTypes.GAMEPLAY)
	get_tree().change_scene_to_packed(Global.SELECTION_SCREEN_SCENE)

func _on_online_button_pressed() -> void:
	pass # Replace with function body.


func _on_editor_button_pressed() -> void:
	Song.set_bus_type(Song.BusTypes.GAMEPLAY)
	Song.stop()
	get_tree().change_scene_to_packed(Global.EDITOR_SCREEN_SCENE)


func _on_settings_button_pressed() -> void:
	_went_to_settings = true
	get_tree().change_scene_to_packed(Global.SETTING_SCREEN_SCENE)

func was_at_settings() -> bool:
	return _went_to_settings
