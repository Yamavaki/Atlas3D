class_name RaioSuperficie
extends RefCounted
## O que o raio do mouse acerta primeiro nas superfícies desenhadas do mapa, pelo triângulo de verdade:
## formas modeladas, paredes/pisos/telhados (malhas dos LotesDesenho) e terreno (ou o chão y = 0).
## Serve ao pincel de pintar (formas) e aos decals. Saída: {ponto, normal, t, forma?, camada?} ({} = nada).
## camada = "construção/Andar_n" da parede acertada (o decal some com o andar cortado).


## Raio (o, d) numa MeshInstance3D: {t, ponto, normal, face} no mundo; {} se não acerta.
static func em_malha(mi: MeshInstance3D, o: Vector3, d: Vector3) -> Dictionary:
	if not is_instance_valid(mi) or not mi.mesh is ArrayMesh or not mi.is_visible_in_tree():
		return {}
	var xf := mi.global_transform
	var inv := xf.affine_inverse()
	var ol := inv * o
	var dl := (inv.basis * d).normalized()
	if mi.mesh.get_aabb().grow(0.01).intersects_ray(ol, dl) == null:
		return {}
	var m := mi.mesh as ArrayMesh
	if not m.has_meta("triangulos"):
		m.set_meta("triangulos", m.generate_triangle_mesh())
	var tm: TriangleMesh = m.get_meta("triangulos")
	var hit := tm.intersect_ray(ol, dl)
	if hit.is_empty():
		return {}
	var pw := xf * (hit.position as Vector3)
	var n := (xf.basis.inverse().transposed() * (hit.normal as Vector3)).normalized()
	if n.dot(d) > 0.0:
		n = -n  # avesso (parede vista de dentro): o decal fica do lado de quem olha
	return {"t": pw.distance_to(o), "ponto": pw, "normal": n, "face": int(hit.get("face_index", -1))}


## O primeiro acerto em formas, construções e terreno.
## t_max: só até esta distância; malhas: as dos lotes a olhar (null = todas; o pincel passa só as de perto).
static func acertar(cm: ConstrutorMapa, dados: Dictionary, o: Vector3, d: Vector3, com_construcoes := true,
		t_max := INF, malhas: Variant = null) -> Dictionary:
	var melhor := {}
	var t_min := t_max
	if cm.formas_m:
		var escondidas := Grupos.escondidas(dados)
		for f in dados.get("formas", []):
			var fid := String(f.get("id", ""))
			if escondidas.has(fid):
				continue
			var h := em_malha(cm.formas_m.no(fid), o, d)
			if not h.is_empty() and float(h.t) < t_min:
				t_min = h.t
				h["forma"] = fid
				melhor = h
	if com_construcoes and cm.lotes:
		for mi: MeshInstance3D in (cm.lotes.malhas() if malhas == null else malhas):
			var h := em_malha(mi, o, d)
			if not h.is_empty() and float(h.t) < t_min:
				t_min = h.t
				var k := _camada_da_face(mi.mesh as ArrayMesh, int(h.face))
				if k > 0:
					h["camada"] = cm.lotes.chave_de(k)
				melhor = h
	var terr := cm.terreno()
	if terr != null:
		var p: Variant = terr.raio(o, d, minf(600.0, t_max))
		if p != null and (p as Vector3).distance_to(o) < t_min - 0.005:
			var pv: Vector3 = p
			melhor = {"t": pv.distance_to(o), "ponto": pv, "normal": terr.normal_em(Vector2(pv.x, pv.z))}
			t_min = melhor.t
	elif melhor.is_empty() and d.y < -1e-4:  # o chão y = 0 só onde nada foi acertado (piso rente ao chão)
		var t := -o.y / d.y
		if t > 0.0 and t < t_max:
			melhor = {"t": t, "ponto": o + d * t, "normal": Vector3.UP}
	return melhor


## Camada (UV2.y) do triângulo face numa malha dos lotes (uma superfície, sem índice).
static func _camada_da_face(m: ArrayMesh, face: int) -> int:
	if face < 0 or m.get_surface_count() == 0:
		return 0
	if not m.has_meta("uv2"):
		var arr := m.surface_get_arrays(0)
		m.set_meta("uv2", arr[Mesh.ARRAY_TEX_UV2] if arr[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array())
	var u2: PackedVector2Array = m.get_meta("uv2")
	if face * 3 >= u2.size():
		return 0
	return roundi(u2[face * 3].y)


## As malhas dos lotes cuja caixa toca a esfera (c, r): o pincel olha só estas em cada toque.
static func malhas_perto(cm: ConstrutorMapa, c: Vector3, r: float) -> Array:
	var saida: Array = []
	if cm.lotes == null:
		return saida
	var cx := AABB(c, Vector3.ZERO).grow(r)
	for mi: MeshInstance3D in cm.lotes.malhas():
		if (mi.global_transform * mi.mesh.get_aabb()).intersects(cx):
			saida.append(mi)
	return saida
