extends MarginContainer

@onready var next_button: MarginContainer = $PanelContainer/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer/NextButton

const HOVER_SCALE := Vector2(1.12, 1.12)
const NORMAL_SCALE := Vector2.ONE
const PRESS_SCALE := Vector2(0.90, 0.90)

const HOVER_DURATION := 0.18
const PRESS_DURATION := 0.08

var button_tween: Tween

func animate_button(target_scale: Vector2, duration: float, elastic := true) -> void:
	if button_tween and button_tween.is_running():
		button_tween.kill()

	button_tween = create_tween()

	if elastic:
		button_tween.set_trans(Tween.TRANS_BACK)
	else:
		button_tween.set_trans(Tween.TRANS_QUAD)

	button_tween.set_ease(Tween.EASE_OUT)

	button_tween.tween_property(
		next_button,
		"offset_transform_scale",
		target_scale,
		duration
	)

func _on_next_button_mouse_entered() -> void:
	animate_button(HOVER_SCALE, HOVER_DURATION)

func _on_next_button_mouse_exited() -> void:
	animate_button(NORMAL_SCALE, HOVER_DURATION)

func _on_next_button_button_down() -> void:
	animate_button(PRESS_SCALE, PRESS_DURATION, false)

func _on_next_button_button_up() -> void:
	if next_button.get_global_rect().has_point(get_global_mouse_position()):
		animate_button(HOVER_SCALE, HOVER_DURATION)
	else:
		animate_button(NORMAL_SCALE, HOVER_DURATION)
