class_name Gizmo3D
extends Node3D
## Gizmo de mover, girar e escalar por eixo (como no Blender e no Godot): setas, anéis e quadradinhos,
## sempre do mesmo tamanho na tela. Só desenha e faz as contas do arrasto; quem usa decide o que mudar.
## Entrada: transformação do alvo, câmera e mouse. Saída: {delta: Vector3} (mover, no mundo),
## {eixo: Vector3, angulo: graus} (girar, eixo do mundo) ou {fator: Vector3} (escalar, eixos do alvo).

const CORES := {"x": Color(0.95, 0.3, 0.3), "y": Color(0.4, 0.9, 0.35), "z": Color(0.35, 0.55, 1.0)}
const COR_ATIVO := Color(1.0, 0.9, 0.3)
const TAMANHO_TELA := 0.13  ## tamanho do gizmo: fração da altura da tela
const PEGA_PX := 12.0  ## distância (px) para pegar um eixo
const PASSO_MOVER := 0.1  ## m (Shift: livre)
const PASSO_GIRO := 15.0  ## graus (Shift: 1°)
const PASSO_ESCALA := 0.05

var modo := "mover"  ## "mover" | "girar" | "escalar"
var alvo := Transform3D.IDENTITY  ## onde o gizmo fica (a base dá os eixos de escalar)
var eixo_mouse := ""  ## eixo debaixo do mouse (destaque)
var eixo_ativo := ""  ## eixo sendo arrastado

var _malha: ImmediateMesh
var _comeco_t := 0.0
var _comeco_v := Vector3.ZERO
var _cam: Camera3D
var _ref := Transform3D.IDENTITY  ## o alvo quando o arrasto começou (as contas usam ele, não o que se mexe)


func _ready() -> void:
	_malha = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _malha
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	m.render_priority = 12
	mi.material_override = m
	add_child(mi)
	visible = false


## Mostra o gizmo no alvo (ou esconde com mostrar = false) e redesenha.
func mostrar(xf: Transform3D, cam: Camera3D, sim := true) -> void:
	alvo = xf
	_cam = cam
	visible = sim and cam != null
	_desenhar()


## Tamanho do gizmo no mundo (constante na tela).
func escala_mundo(cam: Camera3D) -> float:
	if cam == null:
		return 1.0
	var d := maxf(0.5, cam.global_position.distance_to(alvo.origin))
	if cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		return cam.size * TAMANHO_TELA
	return d * tan(deg_to_rad(cam.fov) * 0.5) * 2.0 * TAMANHO_TELA


## Direção do eixo (mover e girar: do mundo; escalar: do alvo).
func direcao(eixo: String) -> Vector3:
	var i := "xyz".find(eixo)
	if i < 0:
		return Vector3.ZERO
	if modo == "escalar":
		var b := _ref.basis if eixo_ativo != "" else alvo.basis
		return ([b.x, b.y, b.z][i] as Vector3).normalized()
	return [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]


## Eixo debaixo do ponto da tela ("" se nenhum).
func eixo_em(tela: Vector2, cam: Camera3D) -> String:
	if cam == null:
		return ""
	var s := escala_mundo(cam)
	var c := alvo.origin
	var melhor := ""
	var d_min := PEGA_PX
	for e in ["x", "y", "z"]:
		var d := INF
		if modo == "girar":
			var pts := _anel(e, s)
			for i in pts.size():
				if cam.is_position_behind(pts[i]):
					continue
				var a := cam.unproject_position(pts[i])
				var b := cam.unproject_position(pts[(i + 1) % pts.size()])
				d = minf(d, Geometry2D.get_closest_point_to_segment(tela, a, b).distance_to(tela))
		else:
			var a := cam.unproject_position(c)
			var b := cam.unproject_position(c + direcao(e) * s)
			d = Geometry2D.get_closest_point_to_segment(tela, a, b).distance_to(tela)
		if d < d_min:
			d_min = d
			melhor = e
	return melhor


## Começa a arrastar o eixo a partir do ponto da tela.
func comecar(eixo: String, tela: Vector2, cam: Camera3D) -> void:
	eixo_ativo = eixo
	_cam = cam
	_ref = alvo
	if modo == "girar":
		_comeco_v = _no_plano(tela, cam)
	else:
		_comeco_t = _no_eixo(tela, cam)
	_desenhar()


## Quanto o arrasto mudou até agora. livre = sem passo (Shift).
func arrasto(tela: Vector2, cam: Camera3D, livre := false) -> Dictionary:
	if eixo_ativo == "":
		return {}
	var d := direcao(eixo_ativo)
	match modo:
		"girar":
			var v := _no_plano(tela, cam)
			if v == Vector3.ZERO or _comeco_v == Vector3.ZERO:
				return {"eixo": d, "angulo": 0.0}
			var ang := rad_to_deg(_comeco_v.signed_angle_to(v, d))
			return {"eixo": d, "angulo": snappedf(ang, 1.0 if livre else PASSO_GIRO)}
		"escalar":
			var t := _no_eixo(tela, cam)
			var f := 1.0
			if absf(_comeco_t) > 1e-4:
				f = maxf(0.01, t / _comeco_t)
			f = snappedf(f, 0.01 if livre else PASSO_ESCALA)
			var fv := Vector3.ONE
			fv["xyz".find(eixo_ativo)] = maxf(f, 0.01)
			return {"fator": fv}
		_:
			var dt := _no_eixo(tela, cam) - _comeco_t
			return {"delta": d * snappedf(dt, 0.01 if livre else PASSO_MOVER)}


func soltar() -> void:
	eixo_ativo = ""
	_desenhar()


## Posição (ao longo do eixo, em m a partir do centro) do ponto do eixo mais perto do raio do mouse.
func _no_eixo(tela: Vector2, cam: Camera3D) -> float:
	var o := cam.project_ray_origin(tela)
	var r := cam.project_ray_normal(tela)
	var d := direcao(eixo_ativo)
	var c := _ref.origin
	var w := c - o
	var b := d.dot(r)
	var den := 1.0 - b * b
	if den < 1e-6:
		return 0.0
	return (b * w.dot(r) - w.dot(d)) / den


## Vetor do centro até onde o raio do mouse corta o plano do anel (zero se paralelo).
func _no_plano(tela: Vector2, cam: Camera3D) -> Vector3:
	var o := cam.project_ray_origin(tela)
	var r := cam.project_ray_normal(tela)
	var n := direcao(eixo_ativo)
	var den := n.dot(r)
	if absf(den) < 1e-5:
		return Vector3.ZERO
	var t := n.dot(_ref.origin - o) / den
	return (o + r * t - _ref.origin).normalized()


func _anel(eixo: String, s: float) -> PackedVector3Array:
	var n := direcao(eixo)
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var pts := PackedVector3Array()
	for i in 48:
		var a := TAU * i / 48.0
		pts.append(alvo.origin + (u * cos(a) + v * sin(a)) * s * 0.9)
	return pts


func _desenhar() -> void:
	if _malha == null:
		return
	_malha.clear_surfaces()
	if not visible or _cam == null:
		return
	var s := escala_mundo(_cam)
	var c := alvo.origin
	_malha.surface_begin(Mesh.PRIMITIVE_LINES)
	for e in ["x", "y", "z"]:
		var cor: Color = COR_ATIVO if e == eixo_ativo or (eixo_ativo == "" and e == eixo_mouse) else CORES[e]
		var d := direcao(e)
		if modo == "girar":
			var pts := _anel(e, s)
			for i in pts.size():
				_seg(pts[i], pts[(i + 1) % pts.size()], cor)
			continue
		var ponta := c + d * s
		_seg(c, ponta, cor)
		var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * s * 0.06
		var w := d.cross(u).normalized() * s * 0.06
		if modo == "escalar":
			for q in [[u + w, u - w], [u - w, -u - w], [-u - w, -u + w], [-u + w, u + w]]:
				_seg(ponta + (q[0] as Vector3), ponta + (q[1] as Vector3), cor)
		else:
			for q in [u, -u, w, -w]:
				_seg(ponta, ponta - d * s * 0.15 + (q as Vector3), cor)
	_malha.surface_end()


func _seg(a: Vector3, b: Vector3, cor: Color) -> void:
	_malha.surface_set_color(cor)
	_malha.surface_add_vertex(a)
	_malha.surface_set_color(cor)
	_malha.surface_add_vertex(b)
