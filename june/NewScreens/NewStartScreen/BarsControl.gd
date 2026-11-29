extends MarginContainer

@onready var bars: HBoxContainer = $Bars
@onready var bar_nodes: Array[PanelContainer] = [
	$Bars/Bar1, $Bars/Bar2, $Bars/Bar3, $Bars/Bar4
]
@onready var progress_bar: ProgressBar = $"../ProgressBar"

const MIN_HEIGHT := 3.0
const MAX_HEIGHT := 20.0

const ATTACK_SPEED := 32.0    # maior = sobe mais rápido
const RELEASE_SPEED := 9.0   # maior = desce mais rápido

const RANGE_DB := 30.0        # menor = mais sensível às variações
const PEAK_FALL_DB := 12.0    # queda do pico de referência, em dB por segundo
const MIN_PEAK_DB := -45.0    # evita amplificar demais sons muito baixos
const CONTRAST := 1.4         # maior = mais diferença entre fraco e forte

const FREQUENCIES: Array[Vector2] = [
	Vector2(40.0, 180.0),
	Vector2(180.0, 600.0),
	Vector2(600.0, 2500.0),
	Vector2(2500.0, 12000.0)
]

var spectrum: AudioEffectSpectrumAnalyzerInstance
var bar_heights: Array[float] = [MIN_HEIGHT, MIN_HEIGHT, MIN_HEIGHT, MIN_HEIGHT]
var peaks: Array[float] = [MIN_PEAK_DB, MIN_PEAK_DB, MIN_PEAK_DB, MIN_PEAK_DB]


func _ready() -> void:
	Song.set_bus_type(Song.BusTypes.MENU)

	# Reserva a altura máxima para o layout não "pular"
	bars.custom_minimum_size.y = MAX_HEIGHT

	for bar in bar_nodes:
		# Cresce de baixo para cima. Para crescer do centro, use SIZE_SHRINK_CENTER
		bar.size_flags_vertical = Control.SIZE_SHRINK_END
		bar.custom_minimum_size.y = MIN_HEIGHT

	var bus_index := AudioServer.get_bus_index("Menu")
	spectrum = AudioServer.get_bus_effect_instance(bus_index, 0) as AudioEffectSpectrumAnalyzerInstance

	Song.stream = load("uid://bufbjsw4gi662")
	Song.play()

func _process(delta: float) -> void:
	_update_bars(delta)
	_update_progress()


func _update_bars(delta: float) -> void:
	if spectrum == null:
		return

	var active: bool = Song.playing and not Song.stream_paused

	for i in bar_nodes.size():
		var energy := 0.0

		if active:
			var stereo := spectrum.get_magnitude_for_frequency_range(
				FREQUENCIES[i].x, FREQUENCIES[i].y
			)
			var db := linear_to_db(maxf(maxf(stereo.x, stereo.y), 0.00001))

			# O pico sobe na hora e desce aos poucos
			peaks[i] = maxf(db, maxf(peaks[i] - PEAK_FALL_DB * delta, MIN_PEAK_DB))

			energy = clampf((db - (peaks[i] - RANGE_DB)) / RANGE_DB, 0.0, 1.0)
			energy = pow(energy, CONTRAST)

		var target := lerpf(MIN_HEIGHT, MAX_HEIGHT, energy)
		var speed := ATTACK_SPEED if target > bar_heights[i] else RELEASE_SPEED

		bar_heights[i] = lerpf(bar_heights[i], target, 1.0 - exp(-speed * delta))
		bar_nodes[i].custom_minimum_size.y = bar_heights[i]
		
		var visual_height := roundf(bar_heights[i])
		if bar_nodes[i].custom_minimum_size.y != visual_height:
			bar_nodes[i].custom_minimum_size.y = visual_height


func _update_progress() -> void:
	# Ao pausar, a barra de progresso fica onde está
	if Song.stream == null or not Song.playing or Song.stream_paused:
		return

	var duration: float = Song.stream.get_length()
	# Compensa o intervalo entre as atualizações do áudio
	var time: float = Song.get_playback_position() \
		+ AudioServer.get_time_since_last_mix() \
		- AudioServer.get_output_latency()

	progress_bar.max_value = duration
	progress_bar.value = clampf(time, 0.0, duration)
