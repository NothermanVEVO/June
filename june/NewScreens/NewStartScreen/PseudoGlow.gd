extends TextureRect

const MIN_ALPHA := 0.05
const MAX_ALPHA := 0.30

const SENSITIVITY_DB := 18.0  # menor = reage mais
const AVERAGE_SPEED := 4.0   # rapidez com que a média acompanha o som
const ATTACK_SPEED := 35.0   # rapidez para acender
const RELEASE_SPEED := 6.0   # rapidez para apagar

var spectrum: AudioEffectSpectrumAnalyzerInstance
var average_db := -60.0
var pulse := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = MIN_ALPHA

	var bus_index := AudioServer.get_bus_index("Menu")
	spectrum = AudioServer.get_bus_effect_instance(bus_index, 0) as AudioEffectSpectrumAnalyzerInstance


func _process(delta: float) -> void:
	if spectrum == null:
		return

	var target := 0.0

	if Song.playing and not Song.stream_paused:
		var magnitude := spectrum.get_magnitude_for_frequency_range(40.0, 150.0)
		var db := linear_to_db(maxf(maxf(magnitude.x, magnitude.y), 0.00001))

		# Acende quando o grave passa da média recente
		if db > -60.0:
			target = clampf((db - average_db) / SENSITIVITY_DB, 0.0, 1.0)

		average_db = lerpf(average_db, db, 1.0 - exp(-AVERAGE_SPEED * delta))

	var speed := ATTACK_SPEED if target > pulse else RELEASE_SPEED
	pulse = lerpf(pulse, target, 1.0 - exp(-speed * delta))

	modulate.a = lerpf(MIN_ALPHA, MAX_ALPHA, pulse)
