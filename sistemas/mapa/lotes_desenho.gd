class_name LotesDesenho
extends Node3D
## Desenho juntado por região do mapa e por material: as malhas paradas de todas as construções (paredes,
## pisos, telhados) que caem na mesma região de REGIAO m e usam o mesmo material viram uma malha só, venha
## da casa que vier. Um quarteirão de dez casas fica com poucos desenhos, não dez vezes isso.
##
## Entrada: o nó que a MalhaEstrutura montou para uma construção (registrar) e o corte de cada andar
## (cortar). Saída: nós Regiao_x_z com uma MeshInstance3D por material e sombra.
## Corte sem nó por andar: cada vértice leva no UV2.y o número da "camada" (andar ou telhado de uma
## construção); a textura "camadas" diz se ela aparece (1) ou está cortada (0). O shader (material_mesa)
## descarta a camada cortada fora do passe de sombra: fica "só sombra", como antes.
## Fica de fora (continua no nó da construção): o que não usa o material da mesa (vidro), o que está
## escondido (teto) e as folhas de porta e janela (abrem).

## A textura das camadas cresceu: os materiais precisam da nova.
signal texturas_trocadas(nova: ImageTexture)

const REGIAO := 32.0  ## m (padrão; a Qualidade escolhe por nível em "regiao_lotes")

var regiao := REGIAO  ## m: lado da região (mudar só com os lotes vazios)
const LARGURA := 256  ## colunas da textura das camadas

var _camadas := {}  ## "construção/nó" -> índice (1..)
var _livres: Array[int] = []
var _proxima := 1
var _imagem: Image
var textura: ImageTexture
var _textura_suja := true
var _pecas := {}  ## construção -> [{reg, chave, mat, sombra, arrays}]
var _sujas := {}  ## Vector2i -> true
var _nos := {}  ## Vector2i -> Node3D
var ms_ultimo := 0.0  ## tempo do último refazer (medida)


func _init() -> void:
	name = "Lotes"
	_imagem = Image.create(LARGURA, 4, false, Image.FORMAT_R8)
	_imagem.fill(Color.WHITE)
	textura = ImageTexture.create_from_image(_imagem)


## Tira tudo (mapa novo).
func limpar() -> void:
	for reg in _nos:
		var no: Node = _nos[reg]
		if is_instance_valid(no):
			remove_child(no)
			no.queue_free()
	_nos.clear()
	_pecas.clear()
	_sujas.clear()
	_camadas.clear()
	_livres.clear()
	_proxima = 1
	_imagem.fill(Color.WHITE)
	_textura_suja = true


## Passa as malhas paradas da construção cid (nó raiz montado pela MalhaEstrutura, ainda fora da árvore
## ou dentro) para os lotes. As MeshInstance3D passadas saem do nó da construção.
func registrar(cid: String, raiz: Node3D) -> void:
	tirar(cid)
	var lista: Array = []
	for filho in raiz.get_children():
		var parte := filho as Node3D
		if parte == null or not (parte.name.begins_with("Andar_") or parte.name.begins_with("Telhado_")):
			continue
		var k := _camada(cid, String(parte.name))
		parte.set_meta("camada", k)
		for mi in parte.find_children("*", "MeshInstance3D", true, false):
			_tomar(mi as MeshInstance3D, raiz, k, lista)
	_pecas[cid] = lista
	for p in lista:
		_sujas[p.reg] = true


## Passa uma malha solta (fora de construção; fundação) para os lotes, com o material dela por cima, que
## pode ser outro que o da mesa (não tem corte de andar). dono: chave para tirar depois. A malha não precisa
## estar na árvore e não é mexida.
func registrar_solta(dono: String, mi: MeshInstance3D) -> void:
	tirar(dono)
	if mi.mesh == null or mi.material_override == null:
		return
	var lista: Array = []
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = mi.transform * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		if V.is_empty():
			continue
		var U2 := PackedVector2Array()
		U2.resize(V.size())
		var c := V[0]
		lista.append({
			"reg": Vector2i(floori(c.x / regiao), floori(c.z / regiao)),
			"chave": "%d|%d" % [mi.material_override.get_instance_id(), mi.cast_shadow], "mat": mi.material_override,
			"sombra": mi.cast_shadow, "v": V,
			"n": arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array(),
			"t": arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array(),
			"u": arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array(),
			"u2": U2, "i": arr[Mesh.ARRAY_INDEX],
		})
	_pecas[dono] = lista
	for p in lista:
		_sujas[p.reg] = true


## Tira a construção dos lotes (as regiões dela são refeitas no próximo refazer).
func tirar(cid: String) -> void:
	for p in _pecas.get(cid, []):
		_sujas[p.reg] = true
	_pecas.erase(cid)
	var prefixo := cid + "/"
	for chave in _camadas.keys():
		if String(chave).begins_with(prefixo):
			var k: int = _camadas[chave]
			_camadas.erase(chave)
			_livres.append(k)
			_por_pixel(k, true)


## Corta (some da tela, continua na sombra) ou mostra a camada k.
func cortar(k: int, cortado: bool) -> void:
	if k > 0:
		_por_pixel(k, not cortado)


## Índice da camada "construção/nó" (0 = não existe): os decals guardam a chave e pedem o número aqui.
func indice(chave: String) -> int:
	return int(_camadas.get(chave, 0))


## Chave "construção/nó" da camada k ("" = nenhuma).
func chave_de(k: int) -> String:
	for ch: String in _camadas:
		if int(_camadas[ch]) == k:
			return ch
	return ""


## true se a camada k está cortada (só sombra).
func cortada(k: int) -> bool:
	return k > 0 and _imagem.get_pixel(k % LARGURA, floori(k / float(LARGURA))).r < 0.5


## Refaz as regiões que mudaram. Devolve quantas superfícies (desenhos) os lotes têm no total.
func refazer() -> int:
	var t0 := Time.get_ticks_usec()
	if not _sujas.is_empty():
		var por_reg := {}
		for reg in _sujas:
			por_reg[reg] = []
		for cid in _pecas:
			for p in _pecas[cid]:
				if por_reg.has(p.reg):
					por_reg[p.reg].append(p)
		for reg in por_reg:
			_montar_regiao(reg, por_reg[reg])
		_sujas.clear()
	subir()
	ms_ultimo = (Time.get_ticks_usec() - t0) / 1000.0
	return desenhos()


## Leva à placa de vídeo os cortes mudados (barato: uma textura pequena).
func subir() -> void:
	if _textura_suja:
		textura.update(_imagem)
		_textura_suja = false


## Superfícies desenhadas pelos lotes (cada uma é um desenho na tela, mais a sombra).
func desenhos() -> int:
	var n := 0
	for reg in _nos:
		for mi in (_nos[reg] as Node).get_children():
			n += (mi as MeshInstance3D).mesh.get_surface_count()
	return n


## As malhas juntadas (mundo; uma superfície sem índice cada, com a camada no UV2.y): o raio dos decals.
func malhas() -> Array:
	var saida: Array = []
	for reg in _nos:
		var no: Node = _nos[reg]
		if is_instance_valid(no):
			saida.append_array(no.get_children())
	return saida


## Regiões com malha (para testes e medidas).
func regioes() -> Array:
	return _nos.keys()


# ------------------------------------------------------------------ por dentro
func _camada(cid: String, nome: String) -> int:
	var chave := cid + "/" + nome
	if _camadas.has(chave):
		return _camadas[chave]
	var k: int
	if not _livres.is_empty():
		k = _livres.pop_back()
	else:
		k = _proxima
		_proxima += 1
	_camadas[chave] = k
	_por_pixel(k, true)
	return k


func _por_pixel(k: int, visivel: bool) -> void:
	var y := floori(k / float(LARGURA))
	if y >= _imagem.get_height():
		var maior := Image.create(LARGURA, maxi(y + 1, _imagem.get_height() * 2), false, Image.FORMAT_R8)
		maior.fill(Color.WHITE)
		maior.blit_rect(_imagem, Rect2i(0, 0, LARGURA, _imagem.get_height()), Vector2i.ZERO)
		_imagem = maior
		textura = ImageTexture.create_from_image(_imagem)
		texturas_trocadas.emit(textura)
	var antes := _imagem.get_pixel(k % LARGURA, y).r > 0.5
	if antes != visivel:
		_imagem.set_pixel(k % LARGURA, y, Color.WHITE if visivel else Color.BLACK)
		_textura_suja = true


## Copia as superfícies de mi (no mundo, com a camada no UV2.y) para a lista e tira mi da construção.
func _tomar(mi: MeshInstance3D, raiz: Node3D, k: int, lista: Array) -> void:
	if mi.mesh == null or mi.material_override != null or not _visivel_ate(mi, raiz):
		return  # sem malha, com material por cima (vidro, porta) ou escondida (teto): fica onde está
	var xf := _ate_a_raiz(mi, raiz)
	var giro := xf.basis
	var gira := not giro.is_equal_approx(Basis.IDENTITY)
	var so_giro := Transform3D(giro, Vector3.ZERO)
	var uv2_camada := Transform2D(Vector2(1, 0), Vector2(0, 0), Vector2(0, k))
	var sombra := mi.cast_shadow
	var ficou := 0
	for s in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(s)
		if not MaterialMesa.e_da_mesa(mat):
			ficou += 1
			continue  # vidro e afins: continuam no nó da construção
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var V: PackedVector3Array = xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		if V.is_empty():
			continue
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		var N: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		if gira and not N.is_empty():
			N = so_giro * N
		var T: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		if gira and not T.is_empty():
			T = _girar_tangentes(T, giro)
		var U: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var U2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2] if arr[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
		if U2.is_empty():
			U2.resize(V.size())
		U2 = uv2_camada * U2
		var caixa := AABB(V[0], Vector3.ZERO)
		for i in range(0, V.size(), maxi(1, floori(V.size() / 16.0))):
			caixa = caixa.expand(V[i])
		var c := caixa.get_center()
		var reg := Vector2i(floori(c.x / regiao), floori(c.z / regiao))
		lista.append({
			"reg": reg, "chave": "%d|%d" % [mat.get_instance_id(), sombra], "mat": mat, "sombra": sombra,
			"v": V, "n": N, "t": T, "u": U, "u2": U2, "i": idx,
		})
	if ficou == 0:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	else:
		# sobra o vidro: a malha fica só com as superfícies que não foram para o lote
		var so := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if MaterialMesa.e_da_mesa(mat):
				continue
			so.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(s))
			so.surface_set_material(so.get_surface_count() - 1, mat)
		mi.mesh = so


static func _visivel_ate(n: Node, raiz: Node) -> bool:
	var atual := n
	while atual and atual != raiz:
		if atual is Node3D and not (atual as Node3D).visible:
			return false
		atual = atual.get_parent()
	return true


static func _ate_a_raiz(n: Node3D, raiz: Node3D) -> Transform3D:
	var xf := n.transform
	var atual := n.get_parent()
	while atual and atual != raiz:
		if atual is Node3D:
			xf = (atual as Node3D).transform * xf
		atual = atual.get_parent()
	return raiz.transform * xf


static func _girar_tangentes(T: PackedFloat32Array, b: Basis) -> PackedFloat32Array:
	var saida := T.duplicate()
	for i in range(0, T.size(), 4):
		var v := b * Vector3(T[i], T[i + 1], T[i + 2])
		saida[i] = v.x
		saida[i + 1] = v.y
		saida[i + 2] = v.z
	return saida


func _montar_regiao(reg: Vector2i, pecas: Array) -> void:
	if _nos.has(reg):
		var velho: Node = _nos[reg]
		if is_instance_valid(velho):
			remove_child(velho)
			velho.queue_free()
		_nos.erase(reg)
	if pecas.is_empty():
		return
	var por_chave := {}
	for p in pecas:
		if not por_chave.has(p.chave):
			por_chave[p.chave] = []
		por_chave[p.chave].append(p)
	var no := Node3D.new()
	no.name = "Regiao_%d_%d" % [reg.x, reg.y]
	add_child(no)
	_nos[reg] = no
	var n := 0
	for chave in por_chave:
		var lista: Array = por_chave[chave]
		var arr := _juntar(lista)
		var malha := ArrayMesh.new()
		malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		malha.surface_set_material(0, lista[0].mat)
		var mi := MeshInstance3D.new()
		mi.name = "Lote_%d" % n
		mi.mesh = malha
		mi.cast_shadow = lista[0].sombra
		no.add_child(mi)
		n += 1


## Junta as peças numa superfície só (sem índice; peça com índice é desdobrada).
static func _juntar(lista: Array) -> Array:
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var T := PackedFloat32Array()
	var U := PackedVector2Array()
	var U2 := PackedVector2Array()
	var com_n := lista.all(func(p): return p.n.size() == p.v.size())
	var com_t := lista.all(func(p): return p.t.size() == p.v.size() * 4)
	var com_u := lista.all(func(p): return p.u.size() == p.v.size())
	for p in lista:
		if p.i != null and (p.i as PackedInt32Array).size() > 0:
			var I: PackedInt32Array = p.i
			for j in I:
				V.append(p.v[j])
				if com_n:
					N.append(p.n[j])
				if com_t:
					T.append_array(PackedFloat32Array([p.t[j * 4], p.t[j * 4 + 1], p.t[j * 4 + 2], p.t[j * 4 + 3]]))
				if com_u:
					U.append(p.u[j])
				U2.append(p.u2[j])
			continue
		V.append_array(p.v)
		if com_n:
			N.append_array(p.n)
		if com_t:
			T.append_array(p.t)
		if com_u:
			U.append_array(p.u)
		U2.append_array(p.u2)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	if com_n:
		arr[Mesh.ARRAY_NORMAL] = N
	if com_t:
		arr[Mesh.ARRAY_TANGENT] = T
	if com_u:
		arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_TEX_UV2] = U2
	return arr
