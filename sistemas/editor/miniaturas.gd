class_name Miniaturas
extends Node
## Miniaturas dos assets para o navegador: desenha cada modelo numa SubViewport própria (um por quadro, o
## quadro não engasga) e guarda em user://miniaturas (a próxima vez só lê o arquivo).
## Entrada: pedir(id). Saída: sinal pronta(id, textura). Sem tela (testes), não desenha nada.

signal pronta(id: String, textura: Texture2D)

const TAMANHO := 96
const PASTA := "user://miniaturas"
const VERSAO := 1  ## mudar quando o jeito de desenhar mudar (refaz todas)

var _cache := {}  ## id -> Texture2D
var _fila: Array[String] = []
var _vp: SubViewport
var _raiz: Node3D
var _cam: Camera3D
var _ocupada := false


## A miniatura já pronta (ou null; nesse caso pede e avisa por "pronta" quando estiver).
func pedir(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var arq := _arquivo(id)
	if FileAccess.file_exists(arq):
		var img := Image.load_from_file(arq)
		if img:
			_cache[id] = ImageTexture.create_from_image(img)
			return _cache[id]
	if DisplayServer.get_name() != "headless" and not id in _fila:
		_fila.append(id)
	return null


## Esquece a miniatura guardada na memória (modelo importado de novo: o arquivo novo tem outra data).
func esquecer(id: String) -> void:
	_cache.erase(id)


func _arquivo(id: String) -> String:
	var e := Catalogo.padrao().de(id)
	var arq := BibliotecaAssets.arquivo_de(String(e.arquivo))
	var marca := FileAccess.get_modified_time(arq) if arq != "" else 0
	return PASTA.path_join("%s_%d_%d.png" % [id.validate_filename(), marca, VERSAO])


func _process(_d: float) -> void:
	if _ocupada or _fila.is_empty():
		return
	_desenhar(_fila.pop_front())


func _montar_palco() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(TAMANHO, TAMANHO) * 2
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var amb := WorldEnvironment.new()
	amb.environment = Environment.new()
	amb.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	amb.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	amb.environment.ambient_light_energy = 0.6
	_vp.add_child(amb)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-50, -35, 0)
	sol.light_energy = 1.4
	_vp.add_child(sol)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)
	_raiz = Node3D.new()
	_vp.add_child(_raiz)


func _desenhar(id: String) -> void:
	_ocupada = true
	if _vp == null:
		_montar_palco()
	for f in _raiz.get_children():
		f.free()
	var mod := BibliotecaAssets.modelo(id, false)
	if mod.is_empty():
		_ocupada = false
		return
	for p in mod.pecas:
		var mi := MeshInstance3D.new()
		mi.mesh = p.malha
		mi.transform = p.xf
		_raiz.add_child(mi)
	var c: AABB = mod.caixa
	var raio := maxf(c.size.length() * 0.5, 0.05)
	var dist := raio / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
	var dir := Vector3(0.62, 0.55, 0.9).normalized()
	_cam.position = c.get_center() + dir * dist
	_cam.look_at(c.get_center(), Vector3.UP)
	_cam.near = maxf(dist - raio * 2.0, 0.01)
	_cam.far = dist + raio * 2.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	if img:
		img.resize(TAMANHO, TAMANHO, Image.INTERPOLATE_LANCZOS)
		DirAccess.make_dir_recursive_absolute(PASTA)
		img.save_png(_arquivo(id))
		var tex := ImageTexture.create_from_image(img)
		_cache[id] = tex
		pronta.emit(id, tex)
	_ocupada = false
