class_name MalhaTelhado
extends RefCounted
## Malha do telhado de uma construção: panos das alas (perfis reto, mansarda, arco, sino), oitões, saias,
## cumeeiras, janelas das águas-furtadas, chaminés e furos.
## Entrada: construção e telhado da receita, materiais, pedaço e faixas do nível. Saída: nó Telhado_<id>
## pendurado na raiz da construção e o número de superfícies.

## Um telhado (alas da receita) vira o nó "Telhado_<id>" com meta "cota" (a base mais baixa, para o
## corte): panos com UV ao longo da água (as telhas correm paralelas ao beiral), forro por baixo,
## testeira nas bordas e oitões com o material das paredes. Material do pano: "<nome>@uv".
static func montar(raiz: Node3D, c: Dictionary, t: Dictionary, mats: Dictionary, pedaco_m: float, mat_padrao: Material, faixas: int) -> int:
	var alas := Telhado.alas_de(t, faixas)
	if alas.is_empty():
		return 0
	var inteiro := Telhado.visiveis(alas)
	var vis := Telhado.sem_furos(inteiro, t)
	var no := Node3D.new()
	no.name = "Telhado_%s" % t.get("id", "?")
	no.set_meta("cota", Telhado.base_min(t))
	raiz.add_child(no)
	var pac := PacoteMalha.new(pedaco_m)
	var esp := Telhado.ESPESSURA
	for pc: Dictionary in vis:
		var poli: PackedVector2Array = pc.poli
		var tri := Geometry2D.triangulate_polygon(poli)
		if tri.is_empty():
			continue
		var cp: Vector3 = pc.plano
		var st := pac.superficie(pac.chave(Vetor2D.caixa(poli).get_center()), String(pc.material) + "@uv")
		var n := Vector3(-cp.y, 1.0, -cp.z).normalized()
		var baixo := Vector3(0, -esp, 0)
		for i in range(0, tri.size(), 3):
			var P3: Array[Vector3] = []
			var U: Array[Vector2] = []
			for k in 3:
				var p := poli[tri[i + k]]
				P3.append(Vector3(p.x, Telhado.altura_plano(cp, p), p.y))
				U.append(_uv_telhado(pc, p))
			PacoteMalha.tri(st, P3[0], P3[1], P3[2], n, U[0], U[1], U[2])
			PacoteMalha.tri(st, P3[0] + baixo, P3[1] + baixo, P3[2] + baixo, -n, U[0], U[1], U[2])
		# testeira: a borda do pano que é borda da ala (beiral e empena)
		var A: Telhado.Ala = alas[int(pc.ala)]
		var sentido := 1.0 if Vetor2D.area(poli) > 0.0 else -1.0
		for i in poli.size():
			var p := poli[i]
			var q := poli[(i + 1) % poli.size()]
			if p.distance_to(q) < 0.005 or not _na_borda(A.E, p, q):
				continue
			var d := (q - p).normalized() * sentido
			var nf := Vector3(d.y, 0, -d.x)
			var hp := Telhado.altura_plano(cp, p)
			var hq := Telhado.altura_plano(cp, q)
			var Pa := Vector3(p.x, hp, p.y)
			var Qa := Vector3(q.x, hq, q.y)
			var L := p.distance_to(q)
			PacoteMalha.tri(st, Pa, Qa, Qa + baixo, nf, Vector2(0, 0), Vector2(L, 0), Vector2(L, esp))
			PacoteMalha.tri(st, Pa, Qa + baixo, Pa + baixo, nf, Vector2(0, 0), Vector2(L, esp), Vector2(0, esp))
	# saias (lanternim, água-furtada): faixa em pé com o pé no telhado de baixo (uma face só, sem brigar).
	# Saia de vidro: mureta da parede até vidro_de, vidro em cima e montantes de madeira.
	for sa: Dictionary in Telhado.saias(t):
		var vidro := sa.has("vidro_de")
		var mat_parede := MalhaEstrutura.material_parede(c, float(sa.y1))
		var mat_s := String(sa.material) if String(sa.material) != "" else mat_parede
		var a2: Vector2 = sa.a
		var b2: Vector2 = sa.b
		var chave := pac.chave((a2 + b2) * 0.5)
		var d := (b2 - a2).normalized()
		var nf := Vector3(d.y, 0, -d.x)  # contorno anti-horário: para fora
		var y1 := float(sa.y1)
		var meio := float(sa.vidro_de) if vidro else -INF
		var pe: PackedVector2Array = sa.pe
		for k in pe.size() - 1:
			var t0 := pe[k].x
			var t1 := pe[k + 1].x
			if vidro:
				PacoteMalha.faixa(pac.superficie(chave, mat_parede), a2, b2, t0, t1, pe[k].y, pe[k + 1].y, meio, meio, nf)
				PacoteMalha.faixa(pac.superficie(chave, mat_s), a2, b2, t0, t1, maxf(pe[k].y, meio), maxf(pe[k + 1].y, meio), y1, y1, nf)
			else:
				PacoteMalha.faixa(pac.superficie(chave, mat_s), a2, b2, t0, t1, pe[k].y, pe[k + 1].y, y1, y1, nf)
		if vidro:
			# montantes: um em cada ponta e a cada ~0,9 m, e uma travessa em cima e embaixo do vidro
			var st_m := pac.superficie(chave, "madeira")
			var L := a2.distance_to(b2)
			var n_vaos := maxi(1, roundi(L / 0.9))
			var nv := Vector2(nf.x, nf.z)
			for k in n_vaos + 1:
				var q := a2.lerp(b2, float(k) / n_vaos) + nv * 0.02
				PacoteMalha.caixa_em_pe(st_m, PacoteMalha.quadrado(q, d, 0.06, 0.06), meio, y1 - 0.04)
			for yy in [meio, y1 - 0.1]:
				PacoteMalha.caixa_em_pe(st_m, PacoteMalha.retangulo(a2 + nv * 0.02, b2 + nv * 0.02, 0.06), yy, yy + 0.06)
	# furos: moldura de madeira em volta, que acompanha o telhado (amostras a cada 0,2 m: o furo pode
	# pegar duas águas ou uma água-furtada) e desce a espessura do telhado
	for F: PackedVector2Array in Telhado.furos_de(t):
		var st_f := pac.superficie(pac.chave(Vetor2D.caixa(F).get_center()), "madeira")
		for i in F.size():
			var p := F[i]
			var q := F[(i + 1) % F.size()]
			var d := (q - p).normalized()
			var nf := Vector3(-d.y, 0, d.x)  # furo anti-horário: a borda olha para dentro do furo
			var n_pass := maxi(1, ceili(p.distance_to(q) / 0.2))
			for k in n_pass:
				var t0 := float(k) / n_pass
				var t1 := float(k + 1) / n_pass
				var hp := Telhado.altura_em(inteiro, p.lerp(q, t0))
				var hq := Telhado.altura_em(inteiro, p.lerp(q, t1))
				if is_nan(hp) or is_nan(hq):
					continue
				# face de dentro (toda a espessura), face de fora (só a sobra acima das telhas) e o topo
				PacoteMalha.faixa(st_f, p, q, t0, t1, hp - esp - 0.03, hq - esp - 0.03, hp + 0.05, hq + 0.05, nf)
				var fora := Vector2(d.y, -d.x) * 0.07
				PacoteMalha.faixa(st_f, p + fora, q + fora, t0, t1, hp - 0.02, hq - 0.02, hp + 0.05, hq + 0.05, -nf)
				var pa := p.lerp(q, t0)
				var pb := p.lerp(q, t1)
				var A0 := Vector3(pa.x, hp + 0.05, pa.y)
				var B0 := Vector3(pb.x, hq + 0.05, pb.y)
				var f3 := Vector3(fora.x, 0, fora.y)
				PacoteMalha.tri(st_f, A0, B0, B0 + f3, Vector3.UP, Vector2.ZERO, Vector2(0.2, 0), Vector2(0.2, 0.07))
				PacoteMalha.tri(st_f, A0, B0 + f3, A0 + f3, Vector3.UP, Vector2.ZERO, Vector2(0.2, 0.07), Vector2(0, 0.07))
	# janelas das águas-furtadas: vidro e moldura na frente da saia
	for j: Dictionary in Telhado.janelas(t):
		no.add_child(_janela_telhado(j, mats))
	# chaminés: caixa do material das paredes de cima
	for ch: Dictionary in Telhado.chamines(t, vis):
		var P: PackedVector2Array = ch.poli
		var st_c := pac.superficie(pac.chave(Vetor2D.caixa(P).get_center()), MalhaEstrutura.material_parede(c, Telhado.base_min(t)))
		PacoteMalha.caixa_em_pe(st_c, P, float(ch.y0), float(ch.y1))
	# oitões: material das paredes do andar onde a ala apoia
	for o: Dictionary in Telhado.oitoes(alas):
		var mat := MalhaEstrutura.material_parede(c, float(o.base))
		var a: Vector2 = o.a
		var b: Vector2 = o.b
		var ni: Vector2 = o.n
		var st := pac.superficie(pac.chave((a + b) * 0.5), mat)
		_oitao(st, a, b, float(o.base), o.fora, Vector3(-ni.x, 0, -ni.y))
		var dentro := ni * float(o.espessura)
		_oitao(st, a + dentro, b + dentro, float(o.base), o.dentro, Vector3(ni.x, 0, ni.y))
	return pac.montar(no, "Malha", mats, mat_padrao)


## Janela da água-furtada: vidro um pouco para fora da saia, com moldura de madeira (4 réguas).
static func _janela_telhado(j: Dictionary, mats: Dictionary) -> Node3D:
	var no := Node3D.new()
	no.name = "JanelaTelhado"
	var n: Vector2 = j.n
	var c: Vector2 = j.centro + n * 0.03
	var larg := float(j.largura)
	var alt := float(j.y1) - float(j.y0)
	no.position = Vector3(c.x, float(j.y0), c.y)
	var d: Vector2 = (j.b - j.a).normalized()
	no.rotation.y = atan2(-d.y, d.x)
	var vidro := BoxMesh.new()
	vidro.size = Vector3(larg, alt, 0.02)
	var mv := MeshInstance3D.new()
	mv.name = "Vidro"
	mv.mesh = vidro
	mv.material_override = mats.get("vidro", PacoteMalha.material_vidro())
	mv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mv.position = Vector3(0, alt * 0.5, 0)
	no.add_child(mv)
	var m := 0.07
	for r in [[Vector3(larg + m * 2.0, m, 0.06), Vector3(0, 0, 0)], [Vector3(larg + m * 2.0, m, 0.06), Vector3(0, alt, 0)],
			[Vector3(m, alt, 0.06), Vector3(-larg * 0.5 - m * 0.5, alt * 0.5, 0)], [Vector3(m, alt, 0.06), Vector3(larg * 0.5 + m * 0.5, alt * 0.5, 0)],
			[Vector3(m * 0.6, alt, 0.05), Vector3(0, alt * 0.5, 0)]]:
		var bm := BoxMesh.new()
		bm.size = r[0]
		var mi := MeshInstance3D.new()
		mi.name = "Moldura"
		mi.mesh = bm
		mi.material_override = mats.get("porta", PacoteMalha.material_porta())
		mi.position = r[1]
		no.add_child(mi)
	return no


## UV do pano em metros: u ao longo da água, v descendo pela água (o topo da textura fica para a cumeeira).
static func _uv_telhado(pc: Dictionary, p: Vector2) -> Vector2:
	var uv: Dictionary = pc.uv
	if uv.is_empty():
		return p
	var e: Vector2 = uv.e
	var nn: Vector2 = uv.n
	var dd := p.dot(nn) - float(uv.k)
	return Vector2(p.dot(e), -(float(uv.v0) + (dd - float(uv.d0)) * float(uv.esc)))


static func _na_borda(E: PackedVector2Array, p: Vector2, q: Vector2) -> bool:
	for i in E.size():
		var a := E[i]
		var b := E[(i + 1) % E.size()]
		if Vetor2D.dist_seg(p, a, b) < 0.002 and Vetor2D.dist_seg(q, a, b) < 0.002:
			return true
	return false


static func _oitao(st: SurfaceTool, a: Vector2, b: Vector2, base: float, trechos: Array, normal: Vector3) -> void:
	var L := a.distance_to(b)
	for trecho: Dictionary in trechos:
		var p := a.lerp(b, float(trecho.t0))
		var q := a.lerp(b, float(trecho.t1))
		var h0 := maxf(float(trecho.h0), base)
		var h1 := maxf(float(trecho.h1), base)
		var u0 := float(trecho.t0) * L
		var u1 := float(trecho.t1) * L
		PacoteMalha.tri(st, Vector3(p.x, base, p.y), Vector3(q.x, base, q.y), Vector3(q.x, h1, q.y), normal, Vector2(u0, base), Vector2(u1, base), Vector2(u1, h1))
		if h0 > base + 0.001:
			PacoteMalha.tri(st, Vector3(p.x, base, p.y), Vector3(q.x, h1, q.y), Vector3(p.x, h0, p.y), normal, Vector2(u0, base), Vector2(u1, h1), Vector2(u0, h0))
