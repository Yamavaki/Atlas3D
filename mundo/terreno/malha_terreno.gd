class_name MalhaTerreno
extends RefCounted
## Malha do terreno, sem nó: um pedaço quadrado (PEDACO blocos de lado) vira uma ArrayMesh, e a água
## vira outra. Entrada: Terreno (núcleo) e o passo (1 = um vértice por ponto; 2 = um a cada dois, nível
## baixo). Saída: malhas prontas; quem põe na cena é o ConstrutorMapa.
## Pintura: não vai na malha (MascarasTerreno, uma textura): pintar não refaz o relevo.

const PEDACO := 4  ## blocos por lado de um pedaço (4 × 16 m = 64 m): poucos desenhos no mapa grande
const CORES := {  ## cor e segunda cor de cada material sem textura (a camada tinge por cima)
	"grama": ["#56703a", "#71824a"], "terra": ["#7a5a3b", "#5c432d"], "pedra": ["#7e7b73", "#5d5b55"],
	"areia": ["#bfae8a", "#a39477"], "calcamento": ["#8a8579", "#6d685e"], "neve": ["#e8edf0", "#c9d3da"],
	"lama": ["#4f3d2c", "#3a2d21"], "musgo": ["#4c6430", "#3b4f26"],
}


## Pedaços (Vector2i) que cobrem a área (mundo).
static func pedacos_da_area(t: Terreno, area: Rect2) -> Array:
	var tam := PEDACO * Terreno.BLOCO * t.lado
	var saida: Array = []
	for j in range(floori(area.position.y / tam), ceili(area.end.y / tam)):
		for i in range(floori(area.position.x / tam), ceili(area.end.x / tam)):
			saida.append(Vector2i(i, j))
	return saida


## Pedaço do bloco k.
static func pedaco_do_bloco(k: Vector2i) -> Vector2i:
	return Vector2i(floori(float(k.x) / PEDACO), floori(float(k.y) / PEDACO))


## Malha do pedaço kp, recortada na área (mundo). passo: 1 ou 2 pontos por vértice.
static func pedaco(t: Terreno, kp: Vector2i, area: Rect2, passo := 1) -> ArrayMesh:
	var n_lado := PEDACO * Terreno.BLOCO
	var i0 := maxi(kp.x * n_lado, floori(area.position.x / t.lado))
	var j0 := maxi(kp.y * n_lado, floori(area.position.y / t.lado))
	var i1 := mini((kp.x + 1) * n_lado, ceili(area.end.x / t.lado))
	var j1 := mini((kp.y + 1) * n_lado, ceili(area.end.y / t.lado))
	if i1 <= i0 or j1 <= j0:
		return null
	var xs: Array[int] = []
	var i := i0
	while i < i1:
		xs.append(i)
		i += passo
	xs.append(i1)
	var zs: Array[int] = []
	var j := j0
	while j < j1:
		zs.append(j)
		j += passo
	zs.append(j1)
	var V := PackedVector3Array()
	var Nn := PackedVector3Array()
	var U := PackedVector2Array()
	# alturas lidas uma vez (com uma volta de borda para as normais)
	var hs := _alturas(t, i0 - passo, j0 - passo, i1 + passo, j1 + passo)
	var lw := i1 - i0 + 1 + 2 * passo
	for z in zs:
		var lz := (z - j0 + passo) * lw
		for x in xs:
			var lx := x - i0 + passo
			var h := hs[lz + lx]
			V.append(Vector3(x * t.lado, h, z * t.lado))
			var dx := hs[lz + lx + passo] - hs[lz + lx - passo]
			var dz := hs[lz + passo * lw + lx] - hs[lz - passo * lw + lx]
			Nn.append(Vector3(-dx, 2.0 * passo * t.lado, -dz).normalized())
			U.append(Vector2(x * t.lado, z * t.lado))
	var I := PackedInt32Array()
	var w := xs.size()
	for a in zs.size() - 1:
		for b in w - 1:
			var v00 := a * w + b
			var v10 := v00 + 1
			var v01 := v00 + w
			var v11 := v01 + 1
			if not t.furos.is_empty():
				var meio := Vector2((V[v00].x + V[v11].x) * 0.5, (V[v00].z + V[v11].z) * 0.5)
				if t.no_furo(meio):
					continue
			# mesma diagonal que Terreno.altura_em: (i, j) a (i+1, j+1); frente para cima (horário visto de cima)
			I.append_array([v00, v10, v11, v00, v11, v01])
	if I.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = Nn
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_INDEX] = I
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return malha


## Alturas dos pontos de (i0, j0) a (i1, j1) inclusive, linha a linha (lê bloco a bloco, sem dicionário
## por ponto).
static func _alturas(t: Terreno, i0: int, j0: int, i1: int, j1: int) -> PackedFloat32Array:
	var B := Terreno.BLOCO
	var lw := i1 - i0 + 1
	var hs := PackedFloat32Array()
	hs.resize(lw * (j1 - j0 + 1))
	hs.fill(0.0)
	for kj in range(floori(float(j0) / B), floori(float(j1) / B) + 1):
		for ki in range(floori(float(i0) / B), floori(float(i1) / B) + 1):
			var a := t.alturas_do_bloco(Vector2i(ki, kj))
			if a.is_empty():
				continue
			for jj in range(maxi(j0, kj * B), mini(j1, kj * B + B - 1) + 1):
				var base := (jj - kj * B) * B - ki * B
				var linha := (jj - j0) * lw - i0
				for ii in range(maxi(i0, ki * B), mini(i1, ki * B + B - 1) + 1):
					hs[linha + ii] = a[base + ii]
	return hs


## Pedaços cuja malha usa algum ponto do bloco k (vértices do bloco e uma volta para as normais).
static func pedacos_do_bloco(k: Vector2i, passo := 1) -> Array:
	var n := PEDACO * Terreno.BLOCO
	var v0 := k * Terreno.BLOCO - Vector2i.ONE * passo
	var v1 := k * Terreno.BLOCO + Vector2i.ONE * (Terreno.BLOCO - 1 + passo)
	var saida: Array = []
	for j in range(ceili(float(v0.y - n) / n), floori(float(v1.y) / n) + 1):
		for i in range(ceili(float(v0.x - n) / n), floori(float(v1.x) / n) + 1):
			saida.append(Vector2i(i, j))
	return saida


## Água: um polígono por lago e uma faixa por rio, na altura do nível. null se não houver água.
static func agua(t: Terreno) -> ArrayMesh:
	var V := PackedVector3Array()
	var I := PackedInt32Array()
	for a in t.aguas:
		var y := float(a.get("nivel_m", 0.0))
		if String(a.get("tipo", "")) == "lago":
			var P := Terreno._poli(a.get("contorno", []))
			var maior := Geometry2D.offset_polygon(P, 1.0)  # a água encosta no barranco (não deixa fresta)
			if not maior.is_empty():
				P = maior[0]
			var tri := Geometry2D.triangulate_polygon(P)
			var base := V.size()
			for p in P:
				V.append(Vector3(p.x, y, p.y))
			for n in range(0, tri.size(), 3):
				I.append_array([base + tri[n], base + tri[n + 2], base + tri[n + 1]])
		elif String(a.get("tipo", "")) == "rio":
			var L := Terreno._poli(a.get("linha", []))
			var meia := float(a.get("largura_m", 4.0)) * 0.5 + 0.5  # passa um pouco da margem (some no barranco)
			var niveis: Array = a.get("niveis", [])
			var base := V.size()
			for n in L.size():
				var d := (L[mini(n + 1, L.size() - 1)] - L[maxi(n - 1, 0)]).normalized()
				var lado := Vector2(-d.y, d.x) * meia
				var yn := float(niveis[n]) if niveis.size() == L.size() else y  # rio que desce
				V.append(Vector3(L[n].x + lado.x, yn, L[n].y + lado.y))
				V.append(Vector3(L[n].x - lado.x, yn, L[n].y - lado.y))
			for n in L.size() - 1:
				var q := base + n * 2
				I.append_array([q, q + 2, q + 1, q + 1, q + 2, q + 3])
	if I.is_empty():
		return null
	# frente para cima nos dois casos (o material da água não corta o avesso)
	var Nn := PackedVector3Array()
	Nn.resize(V.size())
	Nn.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = Nn
	arr[Mesh.ARRAY_INDEX] = I
	var malha := ArrayMesh.new()
	malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return malha


## [cor, cor2] da camada: as que o mestre escolheu (campos "cor" e "cor2"), senão as do material.
## Só "cor" escolhida: a segunda acompanha (a do material com o mesmo desvio de tom e brilho).
static func cores_da_camada(cm: Dictionary) -> Array:
	var par: Array = CORES.get(String(cm.get("material", "grama")), CORES.grama)
	var b1 := Color.from_string(par[0], Color.WHITE)
	var b2 := Color.from_string(par[1], Color.WHITE)
	var c1 := b1
	var c2 := b2
	if cm.get("cor") is String and String(cm.cor) != "":
		c1 = Color.from_string(String(cm.cor), b1)
		# a segunda segue a primeira: mesma diferença que o material tem entre as duas
		c2 = Color.from_hsv(fposmod(c1.h + (b2.h - b1.h), 1.0), clampf(c1.s + (b2.s - b1.s), 0.0, 1.0), clampf(c1.v + (b2.v - b1.v), 0.0, 1.0))
	if cm.get("cor2") is String and String(cm.cor2) != "":
		c2 = Color.from_string(String(cm.cor2), b2)
	return [c1, c2]
