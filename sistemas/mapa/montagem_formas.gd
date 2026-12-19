class_name MontagemFormas
extends RefCounted
## Nós das formas modeladas de um mapa: uma MeshInstance3D por forma, com a malha que o AssarFormas
## devolve (já pronta no cache, ou quando sair da fila) e os materiais do mapa por superfície (o material
## de cada peça; textura pelo mundo, como as paredes). Mexer numa forma mantém a malha velha na tela
## até a nova sair. Entrada: receita, nó onde pendurar, materiais, assador. Saída: nós 3D.

var _raiz: Node3D
var _mats: Dictionary
var _assar: AssarFormas
var _baixo := false
var _no: Node3D  ## "Formas"
var _nos := {}  ## id da forma -> MeshInstance3D
var _espera := {}  ## chave da malha -> [ids das formas que esperam por ela]
## Pintura (B6) por forma pintada: {p (pintura da receita), chave, tex: ImageTexture3D, mats: {nome -> cópia pintada}}
var _pint := {}
const LADO_TEXTURA := 512


func _init(raiz: Node3D, mats: Dictionary, assar: AssarFormas, baixo: bool) -> void:
	_raiz = raiz
	_mats = mats
	_assar = assar
	_baixo = baixo
	_no = Node3D.new()
	_no.name = "Formas"
	_raiz.add_child(_no)
	if not _assar.assou.is_connected(_assou):
		_assar.assou.connect(_assou)


## Para de ouvir o assador (o mapa foi remontado; estes nós já saíram da árvore).
func soltar() -> void:
	if _assar.assou.is_connected(_assou):
		_assar.assou.disconnect(_assou)
	_espera.clear()


## Monta todas (pular = ids escondidos por grupos).
func montar(dados: Dictionary, pular := {}) -> int:
	for f in dados.get("formas", []):
		if typeof(f) == TYPE_DICTIONARY and not pular.has(String(f.get("id", ""))):
			_por(f)
	return _nos.size()


## Refaz só as formas dos ids (criadas, mudadas ou apagadas).
func atualizar(dados: Dictionary, ids: Array, pular := {}) -> void:
	var existentes := {}
	for f in dados.get("formas", []):
		var id := String(f.get("id", ""))
		if pular.has(id):
			continue
		existentes[id] = true
		if id in ids or not _nos.has(id):
			_por(f)
	for id in _nos.keys():
		if not existentes.has(id):
			tirar(id)


func tirar(id: String) -> void:
	var mi: MeshInstance3D = _nos.get(id)
	if is_instance_valid(mi):
		mi.queue_free()
	_nos.erase(id)
	_pint.erase(id)


## Textura 3D da pintura da forma (o pincel mexe nela ao vivo); null se a forma não é pintada.
func textura_pintura(id: String) -> ImageTexture3D:
	return _pint.get(id, {}).get("tex")


## Começa a pintura da forma na tela antes de ela ir para a receita (primeira pincelada).
func pintar_ao_vivo(id: String, p: Dictionary, b: PackedByteArray) -> void:
	_pint[id] = {"p": p, "chave": "", "tex": PinturaFormas.textura(p, b), "mats": {}}
	var mi: MeshInstance3D = _nos.get(id)
	if is_instance_valid(mi) and mi.mesh is ArrayMesh:
		_vestir(mi, mi.mesh)


## Os materiais do mapa mudaram: as cópias pintadas saem deles de novo.
func revestir() -> void:
	for id in _pint:
		(_pint[id] as Dictionary).mats = {}
		var mi: MeshInstance3D = _nos.get(id)
		if is_instance_valid(mi) and mi.mesh is ArrayMesh:
			_vestir(mi, mi.mesh)


## Nó da forma id (null se não há).
func no(id: String) -> MeshInstance3D:
	return _nos.get(id)


## Formas que ainda esperam a malha.
func esperando() -> int:
	var n := 0
	for ch in _espera:
		n += (_espera[ch] as Array).size()
	return n


func _por(f: Dictionary) -> void:
	var id := String(f.get("id", ""))
	var mi: MeshInstance3D = _nos.get(id)
	if not is_instance_valid(mi):
		mi = MeshInstance3D.new()
		mi.name = id
		_no.add_child(mi)
		_nos[id] = mi
	mi.transform = Formas.xf_da_forma(f)
	_guardar_pintura(id, f)
	var pecas: Array = f.get("pecas", [])
	var m := _assar.pedir(pecas, _baixo)
	var ch := AssarFormas.chave(pecas, _baixo)
	mi.set_meta("chave", ch)
	if m != null:
		_vestir(mi, m)
	else:
		if not _espera.has(ch):
			_espera[ch] = []
		if not id in _espera[ch]:
			(_espera[ch] as Array).append(id)


func _assou(ch: String, m: ArrayMesh) -> void:
	var ids: Array = _espera.get(ch, [])
	_espera.erase(ch)
	for id in ids:
		var mi: MeshInstance3D = _nos.get(id)
		if is_instance_valid(mi) and String(mi.get_meta("chave", "")) == ch:
			_vestir(mi, m)


## Põe a malha e o material do mapa em cada superfície (pelo nome do material da peça); forma pintada leva
## uma cópia do material com a máscara e as camadas (uma por material usado).
func _vestir(mi: MeshInstance3D, m: ArrayMesh) -> void:
	mi.mesh = m
	var pt: Dictionary = _pint.get(String(mi.name), {})
	for i in m.get_surface_count():
		var marca := m.surface_get_material(i)
		var nome := marca.resource_name if marca else AssarFormas.MATERIAL_PADRAO
		var mat: Material = _mats.get(nome, _mats.get(AssarFormas.MATERIAL_PADRAO))
		if not pt.is_empty() and mat is ShaderMaterial:
			if not (pt.mats as Dictionary).has(nome):
				pt.mats[nome] = _pintado(mat as ShaderMaterial, pt)
			mat = pt.mats[nome]
		mi.set_surface_override_material(i, mat)


## Guarda a pintura da forma (refaz a textura 3D só se os dados mudaram; camadas são só uniforms).
func _guardar_pintura(id: String, f: Dictionary) -> void:
	if not PinturaFormas.tem(f):
		_pint.erase(id)
		return
	var p: Dictionary = f.pintura
	var velho: Dictionary = _pint.get(id, {})
	var chave := "%s|%s|%s|%s" % [p.get("dados"), p.get("origem"), p.get("celula"), p.get("lado")]
	var tex: ImageTexture3D = velho.get("tex")
	if velho.get("chave", "") != chave or tex == null:
		tex = PinturaFormas.textura(p, PinturaFormas.bytes(p))
	_pint[id] = {"p": p, "chave": chave, "tex": tex, "mats": {}}
	var mi: MeshInstance3D = _nos.get(id)
	if is_instance_valid(mi) and mi.mesh is ArrayMesh:
		_vestir(mi, mi.mesh)


func _pintado(base: ShaderMaterial, pt: Dictionary) -> ShaderMaterial:
	var m := base.duplicate() as ShaderMaterial
	var p: Dictionary = pt.p
	m.set_shader_parameter("com_pintura", true)
	m.set_shader_parameter("pintura", pt.tex)
	m.set_shader_parameter("pint_origem", PinturaFormas.origem(p))
	m.set_shader_parameter("pint_tam", PinturaFormas.tamanho(p))
	var camadas := PinturaFormas.camadas(p)
	var cores := PackedVector3Array()
	for cm: Dictionary in camadas:
		var c := Color.html(String(cm.get("cor", "#ffffff"))) if Color.html_is_valid(String(cm.get("cor", ""))) else Color.WHITE
		c = c.srgb_to_linear()
		cores.append(Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("pint_cores", cores)
	TexturasTerreno.aplicar(m, camadas, LADO_TEXTURA, PinturaFormas.MAX_CAMADAS)
	return m
