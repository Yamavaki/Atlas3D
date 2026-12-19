class_name ImportarAsset
extends RefCounted
## Importa um modelo do mestre (.glb ou .gltf de qualquer pasta) para o catálogo: junta as malhas, põe a base
## no chão e o meio no centro, acerta o tamanho (cm viram m; altura pedida), conta os triângulos, gera o
## modelo baixo (LOD) se for pesado, diminui texturas grandes e grava tudo em user://assets (fora do
## repositório): modelos/<id>.res (e <id>_baixo.res) e a entrada no catalogo.json da pasta.
## A miniatura sai sozinha (Miniaturas) e a hitbox fica "auto" (Catalogo decide pelo tamanho).
##
## Entrada: o caminho do arquivo e opções {nome, categoria, altura_m, id}. Saída: {id, tris, avisos} ou {erro}.

const PASTA := "user://assets"
const LIMITE_TRIS := 3000  ## acima disto, aviso (móvel pesado)
const LIMITE_BAIXO := 800  ## o modelo baixo fica com no máximo tantos triângulos
const TEXTURA_MAX := 1024  ## px: textura maior é reduzida
const GRANDE_M := 30.0  ## modelo maior que isto veio em centímetros (vira m)


static func importar(arquivo: String, opc := {}) -> Dictionary:
	var raiz := _abrir(arquivo)
	if raiz == null:
		return {"erro": "Não abriu %s (use .glb ou .gltf)" % arquivo.get_file()}
	var avisos: Array = []
	var juntas := _juntar(raiz)
	raiz.free()
	if juntas.superficies.is_empty():
		return {"erro": "%s não tem malha" % arquivo.get_file()}
	var caixa: AABB = juntas.caixa
	var escala := 1.0
	var altura := float(opc.get("altura_m", 0.0))
	if altura > 0.0 and caixa.size.y > 0.0001:
		escala = altura / caixa.size.y
	elif maxf(caixa.size.x, maxf(caixa.size.y, caixa.size.z)) > GRANDE_M:
		escala = 0.01
		avisos.append("Modelo enorme: lido em centímetros (×0,01)")
	# base no chão, meio no centro
	var ajuste := Transform3D(Basis.from_scale(Vector3.ONE * escala), Vector3.ZERO) * \
		Transform3D(Basis.IDENTITY, -Vector3(caixa.get_center().x, caixa.position.y, caixa.get_center().z))
	var malha := ArrayMesh.new()
	var partes: Array = []
	var tris := 0
	for s in juntas.superficies:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pedaco in s.pedacos:
			st.append_from(pedaco[0], pedaco[1], ajuste * (pedaco[2] as Transform3D))
		st.index()
		if not s.tem_normal:
			st.generate_normals()
		st.set_material(_material_leve(s.material))
		st.commit(malha)
		var i := malha.get_surface_count() - 1
		var nome := String(s.material.resource_name) if s.material and String(s.material.resource_name) != "" else "Parte %d" % (i + 1)
		malha.surface_set_name(i, nome)
		partes.append(nome)
		tris += _tris(malha, i)
	var id := String(opc.get("id", "")) if String(opc.get("id", "")) != "" else _id_livre(arquivo.get_file().get_basename())
	var o := opc.duplicate()
	o.id = id
	o.nome = String(opc.get("nome", arquivo.get_file().get_basename().capitalize()))
	o.origem = arquivo.get_file()
	return gravar(malha, partes, tris, avisos, o)


## Grava uma malha pronta (base no chão, meio no centro) como asset do mestre: .res (+ _baixo se pesada) e a
## entrada no catálogo. opc: {id, nome, categoria, tags, origem}. Saída: {id, tris, avisos} ou {erro}.
static func gravar(malha: ArrayMesh, partes: Array, tris: int, avisos: Array, opc: Dictionary) -> Dictionary:
	if partes.size() > Catalogo.MAX_PARTES:
		avisos.append("%d materiais: as partes depois da %dª mudam de cor juntas" % [partes.size(), Catalogo.MAX_PARTES])
	if tris > LIMITE_TRIS:
		avisos.append("Modelo pesado (%d triângulos): de longe e no nível baixo usa o modelo baixo" % tris)
	var id := String(opc.get("id", ""))
	if id == "":
		id = _id_livre(String(opc.get("nome", "asset")))
	DirAccess.make_dir_recursive_absolute(PASTA.path_join("modelos"))
	var arq := PASTA.path_join("modelos").path_join(id)
	if ResourceSaver.save(malha, arq + ".res") != OK:
		return {"erro": "Não gravou %s.res" % arq}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(arq + "_baixo.res"))
	if tris > LIMITE_BAIXO:
		var baixo := _modelo_baixo(malha)
		if baixo != null:
			ResourceSaver.save(baixo, arq + "_baixo.res")
	var tam := malha.get_aabb().size
	_gravar_no_catalogo({"id": id, "nome": String(opc.get("nome", id.capitalize())),
		"categoria": String(opc.get("categoria", "diversos")), "arquivo": "modelos/" + id, "tris": tris,
		"tamanho": [snappedf(tam.x, 0.01), snappedf(tam.y, 0.01), snappedf(tam.z, 0.01)], "partes": partes.slice(0, Catalogo.MAX_PARTES),
		"hitbox": {"tipo": "auto"}, "tags": opc.get("tags", ["importado"]), "origem": String(opc.get("origem", ""))})
	Catalogo.recarregar()
	BibliotecaAssets.esquecer()
	return {"id": id, "tris": tris, "avisos": avisos}


## Tira o asset importado (arquivo e entrada do catálogo). Objetos que o usam ficam sem desenho.
static func apagar(id: String) -> bool:
	var cat := _ler_catalogo()
	var antes: int = cat.assets.size()
	cat.assets = cat.assets.filter(func(e): return String(e.get("id", "")) != id)
	if cat.assets.size() == antes:
		return false
	_escrever_catalogo(cat)
	for suf in [".res", "_baixo.res"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PASTA.path_join("modelos").path_join(id + suf)))
	Catalogo.recarregar()
	BibliotecaAssets.esquecer()
	return true


# ------------------------------------------------------------------ partes
static func _abrir(arquivo: String) -> Node:
	var ext := arquivo.get_extension().to_lower()
	if ext in ["glb", "gltf"] and not arquivo.begins_with("res://"):
		var doc := GLTFDocument.new()
		var estado := GLTFState.new()
		if doc.append_from_file(arquivo, estado) != OK:
			return null
		return doc.generate_scene(estado)
	if not ResourceLoader.exists(arquivo):
		return null
	var res = load(arquivo)
	if res is PackedScene:
		return (res as PackedScene).instantiate()
	if res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res
		return mi
	return null


## As malhas da cena juntadas por material: {superficies: [{material, pedacos: [[malha, sup, xf]], tem_normal}], caixa}.
static func _juntar(raiz: Node) -> Dictionary:
	var lista: Array = raiz.find_children("*", "MeshInstance3D", true, false)
	if raiz is MeshInstance3D:
		lista.insert(0, raiz)
	var por_mat := {}
	var ordem: Array = []
	var caixa := AABB()
	var primeira := true
	for mi: MeshInstance3D in lista:
		if mi.mesh == null:
			continue
		var xf := BibliotecaAssets._relativo(raiz, mi)
		if raiz is Node3D and raiz != mi:
			xf = (raiz as Node3D).transform * xf
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			var k := mat.get_instance_id() if mat else 0
			if not por_mat.has(k):
				por_mat[k] = {"material": mat, "pedacos": [], "tem_normal": true}
				ordem.append(k)
			por_mat[k].pedacos.append([mi.mesh, s, xf])
			var arr := mi.mesh.surface_get_arrays(s)
			if arr[Mesh.ARRAY_NORMAL] == null:
				por_mat[k].tem_normal = false
			for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
				var w := xf * v
				if primeira:
					caixa = AABB(w, Vector3.ZERO)
					primeira = false
				else:
					caixa = caixa.expand(w)
	return {"superficies": ordem.map(func(k): return por_mat[k]), "caixa": caixa}


## O material com a textura de cor reduzida (o resto do jeito que veio; o BibliotecaAssets converte).
static func _material_leve(m: Material) -> Material:
	if not m is BaseMaterial3D:
		return m
	var b := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
	for campo in ["albedo_texture", "normal_texture", "roughness_texture"]:
		var t: Texture2D = b.get(campo)
		if t == null:
			continue
		var img := t.get_image()
		if img == null:
			continue
		if img.is_compressed():
			img.decompress()
		if maxi(img.get_width(), img.get_height()) > TEXTURA_MAX:
			var f := float(TEXTURA_MAX) / maxi(img.get_width(), img.get_height())
			img.resize(maxi(1, roundi(img.get_width() * f)), maxi(1, roundi(img.get_height() * f)), Image.INTERPOLATE_LANCZOS)
		if not img.has_mipmaps():
			img.generate_mipmaps()
		b.set(campo, ImageTexture.create_from_image(img))
	return b


static func _tris(m: ArrayMesh, s: int) -> int:
	var arr := m.surface_get_arrays(s)
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0:
		return floori((idx as PackedInt32Array).size() / 3.0)
	return floori((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3.0)


## Malha com menos triângulos (mesmos vértices, índices simplificados), ou null se não deu.
static func _modelo_baixo(m: ArrayMesh) -> ArrayMesh:
	var im := ImporterMesh.new()
	var total := 0
	for s in m.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s), [], {}, m.surface_get_material(s), m.surface_get_name(s))
		total += _tris(m, s)
	im.generate_lods(25.0, 60.0, [])
	var baixo := ArrayMesh.new()
	var alvo := float(LIMITE_BAIXO) / maxf(1.0, float(total))
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var n_lod := im.get_surface_lod_count(s)
		var base := maxi(1, (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size())
		for l in n_lod:
			var idx := im.get_surface_lod_indices(s, l)
			arr[Mesh.ARRAY_INDEX] = idx
			if float(idx.size()) / base <= alvo:
				break
		baixo.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		baixo.surface_set_material(s, m.surface_get_material(s))
		baixo.surface_set_name(s, m.surface_get_name(s))
	return baixo


static func _id_livre(nome: String) -> String:
	var base := nome.to_lower().to_snake_case().validate_filename().replace(" ", "_").replace("-", "_")
	if base == "":
		base = "asset"
	var meus := {}
	for e in _ler_catalogo().assets:
		meus[String(e.get("id", ""))] = true
	var cat := Catalogo.padrao()
	var id := base
	var n := 2
	while cat.itens.has(id) and not meus.has(id):  # o mesmo id importado de novo troca o de antes
		id = "%s_%d" % [base, n]
		n += 1
	return id


static func _ler_catalogo() -> Dictionary:
	var arq := PASTA.path_join("catalogo.json")
	if FileAccess.file_exists(arq):
		var j = JSON.parse_string(FileAccess.get_file_as_string(arq))
		if typeof(j) == TYPE_DICTIONARY and typeof(j.get("assets")) == TYPE_ARRAY:
			return j
	return {"assets": []}


static func _escrever_catalogo(cat: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(PASTA)
	var f := FileAccess.open(PASTA.path_join("catalogo.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(cat, "\t"))
	f.close()


static func _gravar_no_catalogo(e: Dictionary) -> void:
	var cat := _ler_catalogo()
	cat.assets = cat.assets.filter(func(x): return String(x.get("id", "")) != String(e.id))
	cat.assets.append(e)
	_escrever_catalogo(cat)
