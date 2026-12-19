class_name SalvarForma
extends RefCounted
## Guarda uma forma (primitivas assadas) como asset do mestre, para pôr no mapa como qualquer móvel.
## Usa a malha já assada (sem CSG de novo): aplica a escala da forma, põe a base no chão e o meio no centro,
## refaz as UVs em metros (projeção pela normal, como o material do mapa faz no mundo) e troca cada material
## do mapa por um StandardMaterial3D com a mesma textura e tinta (o BibliotecaAssets converte depois).
## A pintura em camadas e os decals não vão junto (ficam só na forma do mapa).
##
## Entrada: a forma (receita), a malha assada, os materiais do mapa (nome -> material) e opções
## {nome, categoria, id}. Saída: a do ImportarAsset.gravar ({id, tris, avisos} ou {erro}).

static func salvar(f: Dictionary, malha: ArrayMesh, mats: Dictionary, opc := {}) -> Dictionary:
	if malha == null or malha.get_surface_count() == 0:
		return {"erro": "A forma ainda não está pronta (assando)"}
	var r := preparar(f, malha, mats)
	var nome := String(opc.get("nome", f.get("nome", "Forma")))
	var o := {"nome": nome, "categoria": String(opc.get("categoria", "diversos")), "tags": ["forma"],
		"origem": "forma " + String(f.get("id", "")), "id": String(opc.get("id", ""))}
	return ImportarAsset.gravar(r.malha, r.partes, r.tris, [], o)


## A malha do asset (sem gravar): {malha, partes, tris}.
static func preparar(f: Dictionary, malha: ArrayMesh, mats: Dictionary) -> Dictionary:
	var escala := Basis.from_scale(Formas._v3_ou_num(f.get("escala")))
	var caixa := Transform3D(escala, Vector3.ZERO) * malha.get_aabb()
	var ajuste := Transform3D(Basis.IDENTITY, -Vector3(caixa.get_center().x, caixa.position.y, caixa.get_center().z)) * \
		Transform3D(escala, Vector3.ZERO)
	var nova := ArrayMesh.new()
	var partes: Array = []
	var tris := 0
	for s in malha.get_surface_count():
		var marca := malha.surface_get_material(s)
		var nome := String(marca.resource_name) if marca and String(marca.resource_name) != "" else AssarFormas.MATERIAL_PADRAO
		var origem: Material = mats.get(nome, mats.get(AssarFormas.MATERIAL_PADRAO))
		var std := material_de(origem)
		var arr := malha.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var por_metro := _por_metro(origem)
		var uvs := PackedVector2Array()
		uvs.resize(vs.size())
		var nb := escala.inverse().transposed()
		for i in vs.size():
			var v := ajuste * vs[i]
			vs[i] = v
			var n := (nb * ns[i]).normalized() if i < ns.size() else Vector3.UP
			if i < ns.size():
				ns[i] = n
			uvs[i] = _uv(v, n) * por_metro
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_TANGENT] = null
		arr[Mesh.ARRAY_TEX_UV2] = null
		nova.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var k := nova.get_surface_count() - 1
		nova.surface_set_material(k, std)
		nova.surface_set_name(k, nome)
		partes.append(nome)
		var idx = arr[Mesh.ARRAY_INDEX]
		tris += int((idx.size() if idx != null else vs.size()) / 3.0)
	return {"malha": nova, "partes": partes, "tris": tris}


## Material comum com a textura, a tinta e a aspereza do material do mapa (material_mesa ou Standard).
static func material_de(origem: Material) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if origem is BaseMaterial3D:
		var b := origem as BaseMaterial3D
		m.albedo_color = b.albedo_color
		m.albedo_texture = b.albedo_texture
		m.roughness = b.roughness
		m.transparency = b.transparency
	elif MaterialMesa.e_da_mesa(origem):
		var sm := origem as ShaderMaterial
		var tinta = sm.get_shader_parameter("tinta")
		if tinta is Color:
			m.albedo_color = tinta
		var tex = sm.get_shader_parameter("textura_cor")
		if tex is Texture2D:
			m.albedo_texture = tex
		var asp = sm.get_shader_parameter("aspereza")
		if asp is float:
			m.roughness = asp
	return m


## Repetições por metro do material do mapa (uniform "escala"); 0,5 = uma a cada 2 m.
static func _por_metro(origem: Material) -> float:
	if MaterialMesa.e_da_mesa(origem):
		var e = (origem as ShaderMaterial).get_shader_parameter("escala")
		if e is Vector3:
			return (e as Vector3).x
	return 0.5


## UV em metros pelo eixo que a normal mais aponta (como uma caixa projetada).
static func _uv(v: Vector3, n: Vector3) -> Vector2:
	var a := n.abs()
	if a.y >= a.x and a.y >= a.z:
		return Vector2(v.x, v.z)
	if a.x >= a.z:
		return Vector2(v.z, -v.y)
	return Vector2(v.x, -v.y)
