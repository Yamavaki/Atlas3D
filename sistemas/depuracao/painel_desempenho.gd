class_name PainelDesempenho
extends CanvasLayer
## Painel de teste: mostra FPS, tempo do quadro, chamadas de desenho, triângulos e memória de vídeo,
## a meta do nível (Qualidade) com aviso quando passa, e troca o nível (teclas 1, 2, 3).
## Três jeitos (F12 ou o botão Desempenho da barra de cima): escondido, resumo (uma linha) e completo.
## Fica no canto de baixo do mapa, entre a barra de ferramentas e as propriedades.
## Num PC bom o FPS bate no teto da tela; o tempo do quadro em ms e os desenhos mostram a folga de verdade.
## Só mede e mostra; quem diz se passou da meta é a Qualidade.

@export var construtor: ConstrutorMapa
@export var camera: CameraMesa

const COR_OK := Color(0.55, 0.9, 0.55)
const COR_PERTO := Color(1.0, 0.85, 0.35)
const COR_PASSOU := Color(1.0, 0.45, 0.4)
const MEDIA_S := 0.5  # o tempo do quadro é a média deste intervalo (para o número não pular)

var _rotulo: Label
var _meta: Label
var _resumo: Label
var _caixa: VBoxContainer
## 0 escondido, 1 resumo, 2 completo (gravado neste computador, com a escala da interface)
var jeito := 1
var _vp: RID
var _soma := {"cpu": 0.0, "gpu": 0.0, "n": 0, "pior": 0.0, "scripts": 0.0, "desenho": 0.0, "real_pior": 0.0}
var _ultimo_us := 0
var _marca_inicio: _Marca
var _marca_fim: _Marca


## Marca a hora em que roda: um no começo de todos os _process (prioridade mais baixa) e outro no fim.
## A diferença é o tempo dos scripts neste quadro (Performance.TIME_PROCESS é o PIOR do último segundo).
class _Marca extends Node:
	var us := 0
	var inicio: _Marca  ## no do fim: o do começo (para medir o quadro)
	var dur_ms := 0.0  ## no do fim: scripts do último quadro
	func _process(_d: float) -> void:
		us = Time.get_ticks_usec()
		if inicio:
			dur_ms = (us - inicio.us) / 1000.0
var _t := 0.0
## Última medida (média): {desenhos, triangulos, vram_mb, quadro_ms, cpu_ms, gpu_ms}. Os testes leem daqui.
var medidas: Dictionary = {}


func _ready() -> void:
	_caixa = VBoxContainer.new()
	_caixa.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_caixa.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caixa.offset_left = UI.LARGURA_FERRAMENTAS + 10
	_caixa.offset_bottom = -UI.ALTURA_STATUS - 8
	_caixa.add_theme_constant_override("separation", 0)
	_caixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caixa)
	_rotulo = _novo_rotulo(_caixa, Color(1, 1, 1))
	_meta = _novo_rotulo(_caixa, COR_OK)
	_resumo = _novo_rotulo(_caixa, COR_OK)
	var cfg := ConfigFile.new()
	if cfg.load(UI.ARQUIVO_CONFIG) == OK:
		jeito = clampi(int(cfg.get_value("interface", "desempenho", 1)), 0, 2)
	_mostrar_jeito()
	_marca_inicio = _Marca.new()
	_marca_inicio.process_priority = -1000000
	_marca_fim = _Marca.new()
	_marca_fim.process_priority = 1000000
	_marca_fim.inicio = _marca_inicio
	add_child(_marca_inicio)
	add_child(_marca_fim)
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	if construtor:
		construtor.mapa_construido.connect(_ao_construir)


## Escondido -> resumo -> completo -> escondido.
func trocar_jeito() -> void:
	jeito = (jeito + 1) % 3
	var cfg := ConfigFile.new()
	cfg.load(UI.ARQUIVO_CONFIG)
	cfg.set_value("interface", "desempenho", jeito)
	cfg.save(UI.ARQUIVO_CONFIG)
	_mostrar_jeito()


func _mostrar_jeito() -> void:
	_caixa.visible = jeito > 0
	_rotulo.visible = jeito == 2
	_meta.visible = jeito == 2
	_resumo.visible = jeito == 1


func _novo_rotulo(pai: Control, cor: Color) -> Label:
	var r := Label.new()
	r.add_theme_font_size_override("font_size", UI.FONTE_PEQUENA + 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_color_override("font_color", cor)
	r.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	r.add_theme_constant_override("outline_size", 6)
	pai.add_child(r)
	return r


func _ao_construir(info: Dictionary) -> void:
	if camera and info.has("centro") and info.get("primeira", true):
		camera.centralizar(info["centro"])


func _process(d: float) -> void:
	# scripts do quadro anterior (início e fim dele já passaram): do primeiro ao último _process
	var scripts := _marca_fim.dur_ms
	var desenho := RenderingServer.get_frame_setup_time_cpu() + RenderingServer.viewport_get_measured_render_time_cpu(_vp)
	var cpu_agora := scripts + desenho
	_soma.cpu += cpu_agora
	_soma.scripts += scripts
	_soma.desenho += desenho
	# tempo de verdade entre dois quadros (o que o olho sente; com a tela travada em 60/144 Hz não desce dela)
	var agora := Time.get_ticks_usec()
	if _ultimo_us > 0:
		_soma.real_pior = maxf(_soma.real_pior, (agora - _ultimo_us) / 1000.0)
	_ultimo_us = agora
	_soma.pior = maxf(_soma.pior, cpu_agora)  # a média esconde a travadinha: o pior quadro aparece à parte
	_soma.gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	_soma.n += 1
	_t += d
	if _t < MEDIA_S and not medidas.is_empty():
		return
	var cpu: float = _soma.cpu / maxi(1, _soma.n)
	var gpu: float = _soma.gpu / maxi(1, _soma.n)
	var pior: float = _soma.pior
	var n := maxi(1, _soma.n)
	var parte_scripts: float = _soma.scripts / n
	var parte_desenho: float = _soma.desenho / n
	var real_pior: float = _soma.real_pior
	_soma = {"cpu": 0.0, "gpu": 0.0, "n": 0, "pior": 0.0, "scripts": 0.0, "desenho": 0.0, "real_pior": 0.0}
	_t = 0.0
	# a meta é do cenário (3D + sombras); a interface (painéis do construtor) é contada à parte
	var vp := get_viewport().get_viewport_rid()
	var total := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tela := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	medidas = {
		"desenhos": maxi(0, total - tela),
		"desenhos_tela": tela,
		"triangulos": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"quadro_ms": maxf(cpu, gpu),
		"cpu_ms": cpu,
		"gpu_ms": gpu,
		"pior_ms": pior,
		"scripts_ms": parte_scripts,
		"desenho_ms": parte_desenho,
		"real_pior_ms": real_pior,
		"fraca_ms": MaquinaFraca.estimar(cpu),
		"fraca_pior_ms": MaquinaFraca.estimar(pior),
	}
	var nivel := construtor.nivel if construtor else "medio"
	var gpu_txt := "GPU %s" % _ms(gpu) if gpu > 0.0 else "GPU sem medida"
	_rotulo.text = "FPS %d (pior intervalo %s ms)   quadro %s ms (CPU %s = scripts %s + desenho %s, pior %s · %s)   desenhos %d (+%d da interface)   triângulos %d   VRAM %.0f MB\nNo %s (%d núcleos/%d threads): CPU ≈ %s ms (×%s), pior ≈ %s ms, placa HD 620 ≈ %s ms (×%s) · este PC: %d threads\nNível: %s (1 baixo, 2 médio, 3 alto) · feito para %s" % [Engine.get_frames_per_second(), _ms(real_pior), _ms(medidas.quadro_ms), _ms(cpu), _ms(parte_scripts), _ms(parte_desenho), _ms(pior), gpu_txt, medidas.desenhos, medidas.desenhos_tela, medidas.triangulos, medidas.vram_mb, MaquinaFraca.NOME, MaquinaFraca.NUCLEOS, MaquinaFraca.THREADS, _ms(medidas.fraca_ms), _ms(MaquinaFraca.fator()), _ms(medidas.fraca_pior_ms), _ms(MaquinaFraca.estimar_gpu(gpu)), _ms(MaquinaFraca.fator_gpu()), OS.get_processor_count(), nivel, Qualidade.de(nivel).aparelho]
	_mostrar_meta(nivel)


func _mostrar_meta(nivel: String) -> void:
	var q := Qualidade.de(nivel)
	var meta: Dictionary = q.meta
	# baixo e médio são para máquina simples: a meta confere o quadro estimado nela, não o deste PC
	var conta := medidas.duplicate()
	if q.get("estimar_fraca", false):
		var gpu_alvo := MaquinaFraca.estimar_gpu(float(medidas.gpu_ms)) if q.get("estimar_gpu", false) else float(medidas.gpu_ms)
		# estável: vale o pior quadro (a engasgada), não a média
		conta.quadro_ms = maxf(float(medidas.fraca_pior_ms), gpu_alvo)
	var fora := Qualidade.estouros(nivel, conta)
	var uso := Qualidade.uso(nivel, conta)
	var linha := "Meta: até %d desenhos, %s triângulos, %s ms por quadro%s" % [meta.desenhos, _milhar(meta.triangulos), _ms(meta.quadro_ms), (" (no %s)" % MaquinaFraca.NOME) if q.get("estimar_fraca", false) else ""]
	if fora.is_empty():
		linha += "   ok, usando %d%% da meta" % roundi(uso * 100.0)
	else:
		var partes: Array = []
		for f: Dictionary in fora:
			partes.append("%s %s" % [Qualidade.NOMES[f.medida], _num(f.valor)])
		linha += "   PASSOU: " + ", ".join(partes)
	_meta.text = linha
	var cor := COR_PASSOU if not fora.is_empty() else (COR_PERTO if uso > 0.75 else COR_OK)
	_meta.add_theme_color_override("font_color", cor)
	# resumo: uma linha só (o que importa para jogar: o quadro no i3, a pior engasgada, os desenhos)
	_resumo.text = "FPS %d · pior %s ms · %s ≈ %s ms (pior %s) · %d desenhos · %s · %s" % [Engine.get_frames_per_second(),
		_ms(float(medidas.real_pior_ms)), MaquinaFraca.NOME.get_slice(" ", 0), _ms(float(medidas.fraca_ms)), _ms(float(medidas.fraca_pior_ms)),
		medidas.desenhos, nivel, "ok" if fora.is_empty() else "PASSOU da meta"]
	_resumo.add_theme_color_override("font_color", cor)


static func _ms(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


static func _milhar(v: float) -> String:
	if v >= 1000000.0:
		return "%s milhões" % _num(v / 1000000.0).trim_suffix(",0")
	return "%d mil" % roundi(v / 1000.0)


static func _num(v: float) -> String:
	return str(roundi(v)) if v >= 100.0 else _ms(v)


func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo or construtor == null:
		return
	match e.physical_keycode:
		KEY_F12: trocar_jeito()
		KEY_1: construtor.trocar_nivel("baixo")
		KEY_2: construtor.trocar_nivel("medio")
		KEY_3: construtor.trocar_nivel("alto")
