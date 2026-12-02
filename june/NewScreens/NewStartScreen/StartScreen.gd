extends MarginContainer

class_name StartScreen

const FLASH_ALPHA := 0.45
const ZOOM_PUNCH := 1.035
const DROP_POP_START := 0.55
const DROP_POP_OVER := 1.12
const DROP_STAGGER := 0.03
const STAR_PUNCH := 1.5
const PARTICLES_BURST := 4.0

@export_group("Drop")
## Elementos que aparecem no drop, na ordem. Precisam ter Offset Transform ligado
@export var drop_buttons: Array[Control]

const TITLE_STAR_ROTATION_SPEED: float = PI / 16
const BACKGROUND_PARALLAX := 50.0

const CHAR_TIME := 0.05         # tempo por caractere
const QUESTION_HOLD := 2.0      # pausa depois de escrever
const QUESTION_FADE := 1.0      # sumiço da frase
const MUSIC_FADE_IN := 5
const MUSIC_START_DB := -40.0
const REVEAL_DURATION := 0.4    # aparecimento de cada elemento
const PARTICLES_DELAY := 0.05   # atraso das partículas
const LOGO_DELAY := 0.1         # atraso do logo
const ARRIVE_DISTANCE := 150.0  # distância que falta para a camada no momento do drop

const SKIP_MUSIC_FADE := 0.5

static var first_ready : bool = true

var skipped := false
var reveal_started := false
var blocker: Control
var typing_tween: Tween
var fade_tween: Tween
var music_tween: Tween

var intro_armed := false

var icon_reset_tween: Tween

@onready var title_star: Sprite2D = $Logo/TitleStar
@onready var title_star_gradient: TextureRect = $Logo/TitleStar/TitleStarGradient

@onready var background_texture: TextureRect = $BackgroundTexture
@onready var particles: CPUParticles2D = $CPUParticles2D
@onready var logo: MarginContainer = $Logo
@onready var question_label: RichTextLabel = $QuestionLabel

@onready var pseudo_glow: TextureRect = $PseudoGlow


@export_group("Parallax")
@export var parallax_strength: float = 20.0
@export var smooth_speed: float = 3.0

@export_group("Entry")
## Simula um mouse muito longe. Quanto maior, de mais longe as camadas vêm
@export var entry_direction := Vector2(2000.0, 0.0)

@export_group("Layers")
@export var background_elements: Control
@export var background_material: ShaderMaterial
@export var border_elements: Control
@export var middle_elements: Control

var mouse_direction := Vector2.ZERO
var waiting_entry := false

var layers: Array[Control]
var original_positions: Array[Vector2]
var layer_multipliers := [0.35, 0.075, 0.75]

var background_original_offset: Vector2

var intro_song: SongDisplay
var intro_running := false
var song_started := false
var song_volume_db := 0.0
var intro_position := 0.0  # posição na música; negativa = ainda não começou
var intro_fade_time := 0.0

func _ready() -> void:
	layers = [ ## THEY NEED TO HAVE OFFSET_TRANSFORM ENABLED
		background_elements,
		border_elements,
		middle_elements,
	]

	for layer in layers:
		original_positions.append(layer.offset_transform_position)

	background_original_offset = background_material.get_shader_parameter("offset")

	if first_ready:
		first_ready = false
		play_intro()
	else:
		question_label.hide()


func _process(delta: float) -> void:
	title_star.rotation += TITLE_STAR_ROTATION_SPEED * delta
	title_star_gradient.offset_transform_rotation -= TITLE_STAR_ROTATION_SPEED * delta

	# Segura as camadas longe até chamar play_entry()
	if waiting_entry:
		return

	var viewport_center := get_viewport_rect().size / 2.0

	# O clamp mantém a direção entre -1 e 1 e evita o salto acidental
	mouse_direction = ((get_global_mouse_position() - global_position - viewport_center) / viewport_center) \
		.clamp(-Vector2.ONE, Vector2.ONE)

	var weight := 1.0 - exp(-smooth_speed * delta)

	# Parallax do background via shader
	var current_offset: Vector2 = background_material.get_shader_parameter("offset")

	background_material.set_shader_parameter(
		"offset",
		current_offset.lerp(_get_background_target(mouse_direction), weight)
	)

	for i in layers.size():
		layers[i].offset_transform_position = layers[i].offset_transform_position.lerp(
			_get_layer_target(i, mouse_direction),
			weight
		)


func prepare_entry() -> void:
	waiting_entry = true

	# Coloca tudo longe na hora, sem animação
	background_material.set_shader_parameter("offset", _get_background_target(entry_direction))

	for i in layers.size():
		layers[i].offset_transform_position = _get_layer_target(i, entry_direction)


func play_entry() -> void:
	waiting_entry = false


## Prepara e solta na mesma hora, para repetir o efeito quando quiser
func replay_entry() -> void:
	prepare_entry()
	play_entry()


func play_intro() -> void:
	if skipped:
		return
	
	_prepare_drop_elements()
	prepare_entry()

	blocker = Control.new()
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)

	background_texture.modulate.a = 0.0
	particles.modulate.a = 0.0
	logo.modulate.a = 0.0

	question_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	question_label.visible_ratio = 0.0
	question_label.modulate.a = 1.0
	question_label.show()

	# Espera o player escolher a música e o texto ser calculado
	await get_tree().process_frame
	Song.stop()

	var drop_time := 0.0

	if intro_song:
		drop_time = intro_song.beat_drop_time
	else:
		push_warning("A intro não recebeu a música do player.")

	# Calcula quanto tempo a abertura leva até o drop
	var typing_time := maxf(question_label.get_total_character_count() * CHAR_TIME, 0.01)
	var time_until_release := typing_time + QUESTION_HOLD + QUESTION_FADE
	var entry_lead := _get_entry_lead()
	var time_until_drop := time_until_release + entry_lead

	var start_position := drop_time - time_until_drop
	intro_position = start_position
	song_started = false

	# O fade termina até o drop
	intro_fade_time = minf(MUSIC_FADE_IN, drop_time - maxf(start_position, 0.0))

	if start_position >= 0.0:
		_start_intro_song(start_position)

	intro_armed = true

	typing_tween = create_tween()
	typing_tween.tween_property(question_label, "visible_ratio", 1.0, typing_time)

	var release_position := start_position + time_until_release

	# Espera até a hora de começar o sumiço
	await _wait_intro_position(release_position - QUESTION_FADE)
	
	if skipped:
		return

	fade_tween = create_tween()
	fade_tween.tween_property(question_label, "modulate:a", 0.0, QUESTION_FADE)

	# Quando o fade terminar, é hora de soltar a UI
	await _wait_intro_position(release_position)

	if skipped:
		return

	question_label.hide()
	play_entry()

	await _wait_intro_position(drop_time)
	
	if skipped:
		return
	
	await _reveal_elements()

	blocker.queue_free()
	intro_running = false


func _prepare_drop_elements() -> void:
	for node in drop_buttons:
		node.offset_transform_enabled = true
		node.offset_transform_scale = Vector2.ONE * DROP_POP_START
		node.modulate.a = 0.0


func _drop_impact() -> void:
	# Flash
	var flash := ColorRect.new()
	flash.color = Color(1.0, 1.0, 1.0, FLASH_ALPHA)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(flash)

	var flash_tween := create_tween()
	flash_tween.tween_property(flash, "color:a", 0.0, 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flash_tween.tween_callback(flash.queue_free)

	# Pulso na tela
	pivot_offset = size / 2.0
	var zoom := create_tween()
	zoom.tween_property(self, "scale", Vector2.ONE * ZOOM_PUNCH, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	zoom.tween_property(self, "scale", Vector2.ONE, 0.6) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	# Botões: chegam pequenos, passam do tamanho e assentam
	for i in drop_buttons.size():
		var node := drop_buttons[i]
		var delay := i * DROP_STAGGER

		var fade := create_tween()
		fade.tween_property(node, "modulate:a", 1.0, 0.1).set_delay(delay)

		var pop := create_tween()
		pop.tween_property(node, "offset_transform_scale", Vector2.ONE * DROP_POP_OVER, 0.16) \
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		pop.tween_property(node, "offset_transform_scale", Vector2.ONE, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Estrela do logo
	var star_scale := title_star.scale
	title_star.scale = star_scale * STAR_PUNCH
	var star_tween := create_tween()
	star_tween.tween_property(title_star, "scale", star_scale, 0.6) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

	# Partículas
	particles.speed_scale = PARTICLES_BURST
	var burst := create_tween()
	burst.tween_property(particles, "speed_scale", 1.0, 1.2) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _start_intro_song(from: float) -> void:
	song_started = true
	Song.play(from)

	if intro_fade_time > 0.05:
		Song.volume_db = MUSIC_START_DB
		music_tween = create_tween()
		music_tween.tween_property(Song, "volume_db", song_volume_db, intro_fade_time) \
			.set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)
	else:
		# Drop logo no começo: entra com o volume normal
		Song.volume_db = song_volume_db


func _wait_intro_position(target: float) -> void:
	while intro_position < target and not skipped:
		await get_tree().process_frame

		if skipped:
			return

		if song_started:
			intro_position = _get_song_time()
		else:
			intro_position += get_process_delta_time()

			if intro_position >= 0.0:
				_start_intro_song(0.0)

	if skipped:
		return

	# Garante que a música comece, mesmo com o alvo exatamente em 0.0
	if not song_started and intro_position >= 0.0:
		_start_intro_song(0.0)


func _type_question(available_time: float) -> void:
	question_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	question_label.visible_ratio = 0.0
	question_label.modulate.a = 1.0
	question_label.show()

	await get_tree().process_frame

	var total := question_label.get_total_character_count()
	var duration := maxf(minf(total * CHAR_TIME, available_time), 0.01)

	var typing := create_tween()
	typing.tween_property(question_label, "visible_ratio", 1.0, duration)
	await typing.finished


func _reveal_elements() -> void:
	reveal_started = true
	pseudo_glow.visible = true
	
	logo.offset_transform_enabled = true
	var logo_scale := logo.offset_transform_scale
	logo.offset_transform_scale = logo_scale * 0.85

	_drop_impact()

	var reveal := create_tween().set_parallel(true)

	reveal.tween_property(background_texture, "modulate:a", 1.0, REVEAL_DURATION)

	reveal.tween_property(particles, "modulate:a", 1.0, REVEAL_DURATION) \
		.set_delay(PARTICLES_DELAY)

	reveal.tween_property(logo, "modulate:a", 1.0, REVEAL_DURATION) \
		.set_delay(LOGO_DELAY)

	reveal.tween_property(logo, "offset_transform_scale", logo_scale, REVEAL_DURATION) \
		.set_delay(LOGO_DELAY) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)

	await reveal.finished


func _enter_tree() -> void:
	# Silencia antes de o player tocar, para não vazar um pedaço do áudio
	if first_ready:
		intro_running = true
		song_volume_db = Song.volume_db
		Song.volume_db = -80.0

func _exit_tree() -> void:
	# Se sair no meio da abertura, devolve o volume
	if intro_running:
		Song.volume_db = song_volume_db

func set_intro_song(data: SongDisplay) -> void:
	intro_song = data


func _get_song_time() -> float:
	return Song.get_playback_position() \
		+ AudioServer.get_time_since_last_mix() \
		- AudioServer.get_output_latency()


func _get_entry_lead() -> float:
	# Quanto tempo antes do drop o parallax precisa ser solto
	var farthest := maxf(absf(entry_direction.x), absf(entry_direction.y))
	var distance: float = farthest * parallax_strength * layer_multipliers.max()

	return log(maxf(distance / ARRIVE_DISTANCE, 1.0)) / smooth_speed


func _get_background_target(direction: Vector2) -> Vector2:
	return background_original_offset - direction * BACKGROUND_PARALLAX


func _get_layer_target(index: int, direction: Vector2) -> Vector2:
	# Mantém a regra do seu código: o background_elements usa o sinal invertido
	var mult := -1.0 if layers[index] == background_elements else 1.0
	var target_offset: Vector2 = direction * parallax_strength * layer_multipliers[index]

	return original_positions[index] - target_offset * mult


func _input(event: InputEvent) -> void:
	if not intro_armed or skipped or reveal_started:
		return

	var pressed = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)

	if pressed:
		get_viewport().set_input_as_handled()
		_skip_intro()

func _skip_intro() -> void:
	skipped = true
	intro_armed = false

	for t: Tween in [typing_tween, fade_tween, music_tween]:
		if t and t.is_valid():
			t.kill()

	question_label.hide()

	var drop_time := intro_song.beat_drop_time if intro_song else 0.0

	# Começa a música um pouco antes do drop, para ele cair quando a UI chegar
	var from := maxf(drop_time - _get_entry_lead(), 0.0)
	song_started = true
	Song.play(from)
	Song.volume_db = MUSIC_START_DB

	music_tween = create_tween()
	music_tween.tween_property(Song, "volume_db", song_volume_db, SKIP_MUSIC_FADE)

	play_entry()

	await get_tree().create_timer(maxf(drop_time - from, 0.0)).timeout
	await _reveal_elements()

	blocker.queue_free()
	intro_running = false
