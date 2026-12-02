extends MarginContainer

@onready var change_screens: Control = $"../../ChangeScreens"

@onready var next_button: MarginContainer = $PanelContainer/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer/NextButton

@onready var cover: TextureRect = $Icon/MarginContainer/HBoxContainer/SongContainer/PanelContainer/Cover
@onready var song_name_label: RichTextLabel = $PanelContainer/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer/VBoxContainer/SongName/RichTextLabel
@onready var artist_name_label: RichTextLabel = $PanelContainer/MarginContainer/VBoxContainer/MarginContainer/HBoxContainer/VBoxContainer/Artist/RichTextLabel

const HOVER_SCALE := Vector2(1.12, 1.12)
const NORMAL_SCALE := Vector2.ONE
const PRESS_SCALE := Vector2(0.90, 0.90)

const HOVER_DURATION := 0.18
const PRESS_DURATION := 0.08

# Animação de troca de música
const OUT_DURATION := 0.14
const IN_DURATION := 0.35
const TEXT_DELAY := 0.06
const SLIDE_DISTANCE := 30.0
const COVER_SMALL_SCALE := Vector2(0.7, 0.7)
const COVER_DEFAULT_SCALE := Vector2(1.31, 1.31)

var button_tween: Tween
var song_tween: Tween
static var current_song: SongDisplay
var songs: MenuSongs = load("uid://cm6si4ds82wfk")
var current_index := 0

@onready var start_screen: StartScreen = $"../.."

func _ready() -> void:
	Song.set_bus_type(Song.BusTypes.MENU)
	Song.finished.connect(_song_finished)

	for node: Control in [cover, song_name_label, artist_name_label]:
		node.offset_transform_enabled = true

	if songs == null or songs.songs_displays.is_empty():
		push_warning("A lista de músicas do menu está vazia.")
		return

	if change_screens.was_at_settings():
		if current_song:
			animate_song_change(current_song, false)
		return

	songs.songs_displays.shuffle()

	var available_songs := songs.songs_displays.filter(
		func(song: SongDisplay) -> bool:
			return song.has_drop
	)

	play_song(songs.songs_displays.find(available_songs.pick_random()), true)


func play_song(index: int, first := false) -> void:
	if songs == null or songs.songs_displays.is_empty():
		return

	current_index = wrapi(index, 0, songs.songs_displays.size())
	current_song = songs.songs_displays[current_index]
	
	start_screen.set_intro_song(current_song)

	if not current_song or not current_song.song_stream:
		push_warning("Música sem dados ou sem áudio no índice %d." % current_index)
		return

	# O áudio troca na hora, para o clique responder rápido
	Song.stream = current_song.song_stream
	Song.play()

	animate_song_change(current_song, first)


func next_song() -> void:
	play_song(current_index + 1)


func animate_song_change(data: SongDisplay, first: bool) -> void:
	# Se clicar várias vezes, cancela a animação anterior
	if song_tween and song_tween.is_valid():
		song_tween.kill()

	song_tween = create_tween().set_parallel(true)

	if first:
		# Na primeira música, só faz a entrada
		cover.modulate.a = 0.0
		song_name_label.modulate.a = 0.0
		artist_name_label.modulate.a = 0.0
	else:
		# Saída
		song_tween.tween_property(cover, "offset_transform_scale", COVER_SMALL_SCALE, OUT_DURATION) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		song_tween.tween_property(cover, "modulate:a", 0.0, OUT_DURATION)

		for label: Control in [song_name_label, artist_name_label]:
			song_tween.tween_property(label, "offset_transform_position", Vector2(-SLIDE_DISTANCE, 0.0), OUT_DURATION) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			song_tween.tween_property(label, "modulate:a", 0.0, OUT_DURATION)

		song_tween.chain()

	# Troca o conteúdo enquanto está invisível
	song_tween.tween_callback(_apply_song_visuals.bind(data))

	# Entrada da capa
	song_tween.chain().tween_property(cover, "offset_transform_scale", COVER_DEFAULT_SCALE, IN_DURATION) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	song_tween.tween_property(cover, "modulate:a", 1.0, IN_DURATION * 0.5)

	# Entrada dos textos
	var labels: Array[Control] = [song_name_label, artist_name_label]

	for i in labels.size():
		var delay := TEXT_DELAY * (i + 1)
		song_tween.tween_property(labels[i], "offset_transform_position", Vector2.ZERO, IN_DURATION) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
		song_tween.tween_property(labels[i], "modulate:a", 1.0, IN_DURATION * 0.6) \
			.set_delay(delay)


func _apply_song_visuals(data: SongDisplay) -> void:
	cover.texture = data.image_texture
	song_name_label.text = data.song_name
	artist_name_label.text = data.artist_name

	# Prepara a posição inicial da entrada
	cover.offset_transform_scale = COVER_SMALL_SCALE
	song_name_label.offset_transform_position = Vector2(SLIDE_DISTANCE, 0.0)
	artist_name_label.offset_transform_position = Vector2(SLIDE_DISTANCE, 0.0)


func animate_button(target_scale: Vector2, duration: float, elastic := true) -> void:
	if button_tween and button_tween.is_running():
		button_tween.kill()

	button_tween = create_tween()
	button_tween.set_trans(Tween.TRANS_BACK if elastic else Tween.TRANS_QUAD)
	button_tween.set_ease(Tween.EASE_OUT)
	button_tween.tween_property(next_button, "offset_transform_scale", target_scale, duration)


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


func _on_next_button_pressed() -> void:
	next_song()


func _song_finished() -> void:
	next_song()
