extends Node
## Mede o andar do token no terreno_200 (para achar travadas): põe um token, liga a visão dele, mexe o
## mouse por cima do caminho (prévia) e manda andar 3 vezes. Imprime o pior quadro e os 10 piores, com o
## que estava acontecendo. Rodar a cena ferramentas/medir_andar.tscn (no editor ou com --path).

@export var mapa := "res://mapas/terreno_200.json"
@export var nivel := "alto"

var _tempos: Array = []  # [ms, etapa]
var _etapa := "inicio"
var _t_ant := 0


func _ready() -> void:
	DirAccess.copy_absolute(ProjectSettings.globalize_path(mapa), ProjectSettings.globalize_path("user://medir_andar.json"))
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "user://medir_andar.json"
	var cm: ConstrutorMapa = cena.get_node("Construtor")
	cm.nivel = nivel
	add_child(cena)
	for i in 5:
		await get_tree().process_frame
	ed.trocar_modo("jogar")
	var fj: FerramentaJogo = cena.get_node("Jogo")
	var t := cm.terreno()
	var id := ""
	var ini := Vector2i.ZERO
	for tentativa in [Vector2i(14, 4), Vector2i(16, -6), Vector2i(-14, 8), Vector2i(20, 20), Vector2i(-20, -20)]:
		var p := ed.grade.centro(tentativa, 1)
		id = fj.por_token(tentativa, t.altura_em(p) if t else 0.0)
		if id != "":
			ini = tentativa
			break
	print("token ", id, " em ", ini)
	ed.ver_como_token(id)
	var cam := cena.get_node("Camera") as CameraMesa
	_t_ant = Time.get_ticks_usec()
	await _esperar(60, "parado")
	for alvo in [ini + Vector2i(12, 6), ini + Vector2i(-8, 10), ini]:
		# mouse andando por cima do caminho (prévia do A*), 20 quadros
		for k in 20:
			var c := ed.grade.centro(Vector2i(roundi(lerpf(ini.x, alvo.x, k / 20.0)), roundi(lerpf(ini.y, alvo.y, k / 20.0))), 1)
			var y := t.altura_em(c) if t else 0.0
			get_viewport().warp_mouse(cam.camera.unproject_position(Vector3(c.x, y, c.y)))
			await _esperar(1, "previa")
		var p2 := ed.grade.centro(alvo, 1)
		var t0 := Time.get_ticks_usec()
		var ok := fj.andar_ate(alvo, t.altura_em(p2) if t else 0.0)
		print("andar_ate ", alvo, " ok=", ok, " ", (Time.get_ticks_usec() - t0) / 1000.0, " ms")
		await _esperar(240, "andando")
		ini = alvo
	_relatorio()
	get_tree().quit()


func _esperar(n: int, etapa: String) -> void:
	_etapa = etapa
	for i in n:
		await get_tree().process_frame
		var agora := Time.get_ticks_usec()
		_tempos.append([(agora - _t_ant) / 1000.0, etapa])
		_t_ant = agora


func _relatorio() -> void:
	var por := {}
	for x in _tempos:
		var e: String = x[1]
		if not por.has(e):
			por[e] = []
		por[e].append(float(x[0]))
	for e in por:
		var L: Array = por[e]
		L.sort()
		var soma := 0.0
		for v in L:
			soma += v
		print("%s: %d quadros, média %.1f ms, p90 %.1f, pior %.1f" % [e, L.size(), soma / L.size(), L[int(L.size() * 0.9)], L[-1]])
	var piores := _tempos.duplicate()
	piores.sort_custom(func(a, b): return a[0] > b[0])
	print("10 piores: ", piores.slice(0, 10))
