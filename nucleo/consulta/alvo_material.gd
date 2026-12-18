class_name AlvoMaterial
extends RefCounted
## Que superfície de estrutura o raio do mouse acerta primeiro, para pintar material (o balde do
## Photoshop): lado de parede, piso de cômodo ou água de telhado. Só dados: a cena não entra.
##
## cortes: {id da casa: cota do mundo} como o ConstrutorMapa.cortes: andares acima do corte não aparecem
## (nem o telhado). Casa sem corte aparece inteira, com o telhado.
## Paredes curvas usam a corda (o lado certo, a posição aproximada no meio do arco).
##
## Saída: {tipo "parede"|"piso"|"telhado", construcao, andar (caminho), caminho (item que guarda o nome),
## chave, material, ponto (mundo), t, contorno (PackedVector3Array no mundo, para o destaque)} ou {}.
## Piso: "p" (ponto na planta) no lugar de caminho/chave (o cômodo pode não ter registro ainda).

const FOLGA := 0.02


static func achar(dados: Dictionary, o: Vector3, d: Vector3, cortes := {}) -> Dictionary:
	var melhor := {}
	var t_min := INF
	for c in dados.get("construcoes", []):
		var cid := String(c.get("id", ""))
		if not _caixa_cruza(c, o, d):
			continue
		var xc := Construcoes.xf3d(c)
		var inv := xc.affine_inverse()
		var corte := float(cortes.get(cid, INF)) - Construcoes.base(c)
		var r := _na_casa(c, cid, inv * o, inv.basis * d, corte, t_min)
		if not r.is_empty():
			t_min = float(r.t)
			r.ponto = xc * r.ponto
			var mundo := PackedVector3Array()
			for q in (r.contorno as PackedVector3Array):
				mundo.append(xc * q)
			r.contorno = mundo
			melhor = r
	return melhor


## Caixa da casa (x, z das pegadas, altura até 60 m acima da base): o raio passa nela?
static func _caixa_cruza(c: Dictionary, o: Vector3, d: Vector3) -> bool:
	var r := Construcoes.caixa(c, 2.0)
	var b := Construcoes.base(c)
	var caixa := AABB(Vector3(r.position.x, b - 1.0, r.position.y), Vector3(r.size.x, 61.0, r.size.y))
	return caixa.has_point(o) or caixa.intersects_ray(o, d) != null


static func _na_casa(c: Dictionary, cid: String, o: Vector3, d: Vector3, corte: float, t_min: float) -> Dictionary:
	var melhor := {}
	var topo := -INF
	for a in c.get("andares", []):
		var cota := float(a.get("cota_m", 0.0))
		topo = maxf(topo, cota)
		if cota > corte + FOLGA:
			continue
		var cam := ["construcoes", cid, "andares", String(a.get("id", ""))]
		var r := _piso(a, cam, o, d, cota, t_min)
		if not r.is_empty():
			t_min = float(r.t)
			melhor = r
		r = _paredes(a, cam, o, d, cota, t_min)
		if not r.is_empty():
			t_min = float(r.t)
			melhor = r
	if is_inf(corte) or corte >= topo + FOLGA:
		var r := _telhados(c, cid, o, d, t_min)
		if not r.is_empty():
			melhor = r
	if not melhor.is_empty():
		melhor.construcao = cid
	return melhor


static func _piso(a: Dictionary, cam: Array, o: Vector3, d: Vector3, cota: float, t_min: float) -> Dictionary:
	if absf(d.y) < 1e-6:
		return {}
	var t := (cota - o.y) / d.y
	if t <= 0.0 or t >= t_min:
		return {}
	var p := Vector2(o.x + d.x * t, o.z + d.z * t)
	var q := EdicaoAndares.comodo_em(a, p)
	if q.is_empty() or bool(q.vazio):
		return {}
	var contorno := PackedVector3Array()
	for v in (q.contorno as PackedVector2Array):
		contorno.append(Vector3(v.x, cota + 0.03, v.y))
	return {"tipo": "piso", "andar": cam, "p": p, "material": String(q.piso), "t": t,
		"ponto": Vector3(p.x, cota, p.y), "contorno": contorno}


static func _paredes(a: Dictionary, cam: Array, o: Vector3, d: Vector3, cota: float, t_min: float) -> Dictionary:
	var nos := Planta.pontos(a)
	var pe := float(a.get("pe_direito_m", 3.0))
	var o2 := Vector2(o.x, o.z)
	var d2 := Vector2(d.x, d.z)
	var melhor := {}
	for trc in a.get("trechos", []):
		if not nos.has(String(trc.de)) or not nos.has(String(trc.para)):
			continue
		var A: Vector2 = nos[String(trc.de)]
		var B: Vector2 = nos[String(trc.para)]
		var compr := A.distance_to(B)
		if compr < 1e-4:
			continue
		var u := (B - A) / compr
		var n := Vector2(-u.y, u.x)  # lado A (material_a), como a MalhaEstrutura
		var den := d2.dot(n)
		if absf(den) < 1e-6:
			continue
		var t := -(o2 - A).dot(n) / den
		if t <= 0.0 or t >= t_min:
			continue
		var alt := float(trc.get("altura_m", pe))
		var y := o.y + d.y * t
		if y < cota - FOLGA or y > cota + alt + FOLGA:
			continue
		var esp := float(trc.get("espessura_m", 0.3)) * 0.5
		var s := (o2 + d2 * t - A).dot(u)
		if s < -esp or s > compr + esp:
			continue
		var lado_a := (o2 - A).dot(n) > 0.0  # o lado virado para quem olha
		var chave := "material_a" if lado_a else "material_b"
		var mat := String(trc.get("material_a", ""))
		if not lado_a:
			mat = String(trc.get("material_b", mat))
		var face := n * (esp if lado_a else -esp)
		var contorno := PackedVector3Array()
		for q in [[A, cota], [B, cota], [B, cota + alt], [A, cota + alt]]:
			var v: Vector2 = q[0] + face
			contorno.append(Vector3(v.x, float(q[1]), v.y))
		t_min = t
		melhor = {"tipo": "parede", "andar": cam, "caminho": cam + ["trechos", String(trc.id)], "chave": chave,
			"material": mat, "t": t, "ponto": o + d * t, "contorno": contorno}
	return melhor


static func _telhados(c: Dictionary, cid: String, o: Vector3, d: Vector3, t_min: float) -> Dictionary:
	var melhor := {}
	for tl in c.get("telhados", []):
		var tid := String(tl.get("id", ""))
		var alas := Telhado.alas_de(tl, 4)
		for pc in Telhado.sem_furos(Telhado.visiveis(alas), tl):
			var pl: Vector3 = pc.plano
			var den := d.y - pl.y * d.x - pl.z * d.z
			if absf(den) < 1e-6:
				continue
			var t := (pl.x + pl.y * o.x + pl.z * o.z - o.y) / den
			if t <= 0.0 or t >= t_min:
				continue
			var q := Vector2(o.x + d.x * t, o.z + d.z * t)
			if not Geometry2D.is_point_in_polygon(q, pc.poli):
				continue
			var A: Telhado.Ala = alas[int(pc.ala)]
			var contorno := PackedVector3Array()
			for v in (pc.poli as PackedVector2Array):
				contorno.append(Vector3(v.x, Telhado.altura_plano(pl, v) + 0.03, v.y))
			t_min = t
			melhor = {"tipo": "telhado", "andar": [], "telhado": tid, "ala": A.id,
				"caminho": ["construcoes", cid, "telhados", tid, "alas", A.id] if A.id != "" else ["construcoes", cid, "telhados", tid],
				"chave": "material", "material": String(pc.get("material", A.material)), "t": t, "ponto": o + d * t, "contorno": contorno}
	return melhor
