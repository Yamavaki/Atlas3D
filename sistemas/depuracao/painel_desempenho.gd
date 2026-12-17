extends CanvasLayer
## Painel de teste: mostra FPS, chamadas de desenho, triângulos e memória de vídeo,
## e troca o nível de qualidade (teclas 1, 2, 3). Só chama o construtor; não tem regra.

@export var construtor: ConstrutorMapa
@export var camera: CameraMesa

var _rotulo: Label


func _ready() -> void:
	_rotulo = Label.new()
	_rotulo.position = Vector2(12, 10)
	_rotulo.add_theme_color_override("font_color", Color(1, 1, 1))
	_rotulo.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_rotulo.add_theme_constant_override("outline_size", 6)
	add_child(_rotulo)
	if construtor:
		construtor.mapa_construido.connect(_ao_construir)


func _ao_construir(info: Dictionary) -> void:
	if camera and info.has("centro") and info.get("primeira", true):
		camera.centralizar(info["centro"])


func _process(_d: float) -> void:
	var fps := Engine.get_frames_per_second()
	var desenhos := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var nivel := construtor.nivel if construtor else "?"
	_rotulo.text = "FPS %d   desenhos %d   triângulos %d   VRAM %.0f MB\nNível: %s   (1 baixo, 2 médio, 3 alto)\nBotão direito: girar   meio ou WASD: mover   roda: zoom   Q/E: girar" % [fps, desenhos, tris, vram, nivel]


func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo or construtor == null:
		return
	match e.physical_keycode:
		KEY_1: construtor.trocar_nivel("baixo")
		KEY_2: construtor.trocar_nivel("medio")
		KEY_3: construtor.trocar_nivel("alto")
