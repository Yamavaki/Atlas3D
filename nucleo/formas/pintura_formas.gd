class_name PinturaFormas
extends RefCounted
## Pintura das formas modeladas (Etapa 8B, B6): várias texturas numa forma só, pintadas com pincel, como o
## terreno. Uma máscara 3D (voxels RGBA, um canal por camada) cobre a caixa da forma, no espaço dela: girar,
## mover e escalar a forma levam a pintura junto, e a malha assada não muda (fica fora do hash).
## Entrada: forma da receita, pinceladas. Saída: bytes da máscara, imagens para ImageTexture3D, texto da receita.
##
## pintura na receita: {origem: [x, y, z], celula: m, lado: [nx, ny, nz], dados: base64(zstd(RGBA nx*ny*nz)),
##   camadas: [{textura (base), cor: "#rrggbb", metros, giro}...] (até 4)}

const MAX_LADO := 64  ## voxels por lado
const CEL_MIN := 0.05  ## m
const MAX_CAMADAS := 4
const SOBRA := 0.1  ## m em volta da caixa (pintar a beirada)
const CAMADAS_PADRAO := [
	{"textura": "res://assets/proprios/texturas/chao_musgo", "cor": "#6f8a4a"},
	{"textura": "res://assets/proprios/texturas/chao_terra", "cor": "#7a5a3c"},
	{"textura": "", "cor": "#2b2622"},
	{"textura": "res://assets/proprios/texturas/chao_neve", "cor": "#e8eef2"},
]

static var _cache := {}  ## texto dos dados -> bytes (decodificar é caro e a montagem repete)


static func tem(f: Dictionary) -> bool:
	return typeof(f.get("pintura")) == TYPE_DICTIONARY and String(f.pintura.get("dados", "")) != ""


## Pintura vazia que cobre a caixa (espaço da forma), com as camadas padrão.
static func nova(caixa: AABB) -> Dictionary:
	var cx := caixa.grow(SOBRA)
	var maior := maxf(cx.size.x, maxf(cx.size.y, cx.size.z))
	var cel := maxf(CEL_MIN, maior / MAX_LADO)
	var n := Vector3i(clampi(ceili(cx.size.x / cel), 1, MAX_LADO), clampi(ceili(cx.size.y / cel), 1, MAX_LADO),
		clampi(ceili(cx.size.z / cel), 1, MAX_LADO))
	var p := {"origem": _arr(cx.position), "celula": snappedf(cel, 0.0001), "lado": [n.x, n.y, n.z],
		"camadas": CAMADAS_PADRAO.duplicate(true)}
	p["dados"] = codificar(vazios(p))
	return p


static func lado(p: Dictionary) -> Vector3i:
	var l: Array = p.get("lado", [1, 1, 1])
	return Vector3i(int(l[0]), int(l[1]), int(l[2]))


static func origem(p: Dictionary) -> Vector3:
	return Formas._v3(p.get("origem"), Vector3.ZERO)


static func tamanho(p: Dictionary) -> Vector3:
	return Vector3(lado(p)) * float(p.get("celula", 0.1))


static func vazios(p: Dictionary) -> PackedByteArray:
	var l := lado(p)
	var b := PackedByteArray()
	b.resize(l.x * l.y * l.z * 4)
	return b


static func codificar(b: PackedByteArray) -> String:
	return "%d:%s" % [b.size(), Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_ZSTD))]


## Bytes RGBA da máscara (x mais rápido, depois y, depois z). Dados quebrados = máscara vazia.
static func bytes(p: Dictionary) -> PackedByteArray:
	var txt := String(p.get("dados", ""))
	if _cache.has(txt):
		return _cache[txt]
	var l := lado(p)
	var n := l.x * l.y * l.z * 4
	var b := PackedByteArray()
	var partes := txt.split(":", false, 1)
	if partes.size() == 2 and int(partes[0]) == n:
		b = Marshalls.base64_to_raw(partes[1]).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if b.size() != n:
		b = vazios(p)
	if _cache.size() > 64:
		_cache.clear()
	_cache[txt] = b
	return b


## Pincelada (esfera no espaço da forma): sobe (ou desce, apagar) o canal da camada com borda macia.
## Devolve a caixa de voxels mexidos (AABB vazia = nada mudou); b muda no lugar.
static func pincel(p: Dictionary, b: PackedByteArray, centro: Vector3, raio: float, camada: int, forca: float,
		apagar := false) -> AABB:
	var l := lado(p)
	var cel := float(p.get("celula", 0.1))
	var o := origem(p)
	var q := (centro - o) / cel - Vector3(0.5, 0.5, 0.5)  # voxel (fracionário) do centro
	var rv := raio / cel
	var a := Vector3i(maxi(0, floori(q.x - rv)), maxi(0, floori(q.y - rv)), maxi(0, floori(q.z - rv)))
	var z := Vector3i(mini(l.x - 1, ceili(q.x + rv)), mini(l.y - 1, ceili(q.y + rv)), mini(l.z - 1, ceili(q.z + rv)))
	var canal := clampi(camada, 0, MAX_CAMADAS - 1)
	var mudou := AABB()
	var algum := false
	for k in range(a.z, z.z + 1):
		for j in range(a.y, z.y + 1):
			for i in range(a.x, z.x + 1):
				var d := Vector3(i, j, k).distance_to(q) / maxf(rv, 0.001)
				if d > 1.0:
					continue
				var w := forca * (1.0 - smoothstep(0.5, 1.0, d))
				var idx := ((k * l.y + j) * l.x + i) * 4 + canal
				var v := float(b[idx]) / 255.0
				v = maxf(0.0, v - w) if apagar else minf(1.0, v + w)
				var nv := roundi(v * 255.0)
				if nv == b[idx]:
					continue
				b[idx] = nv
				var cx := AABB(Vector3(i, j, k), Vector3.ONE)
				mudou = cx if not algum else mudou.merge(cx)
				algum = true
	return mudou


## Fatias (z) para ImageTexture3D: largura x, altura y.
static func imagens(p: Dictionary, b: PackedByteArray) -> Array[Image]:
	var l := lado(p)
	var fatia := l.x * l.y * 4
	var saida: Array[Image] = []
	for k in l.z:
		saida.append(Image.create_from_data(l.x, l.y, false, Image.FORMAT_RGBA8, b.slice(k * fatia, (k + 1) * fatia)))
	return saida


static func textura(p: Dictionary, b: PackedByteArray) -> ImageTexture3D:
	var l := lado(p)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGBA8, l.x, l.y, l.z, false, imagens(p, b))
	return t


## Quanto de cada camada há (0..1, média dos voxels): o painel mostra e os testes conferem.
static func uso(b: PackedByteArray) -> Array:
	var soma := [0.0, 0.0, 0.0, 0.0]
	for i in range(0, b.size(), 4):
		for c in 4:
			soma[c] += b[i + c]
	var n := maxf(1.0, b.size() / 4.0)
	return soma.map(func(s: float) -> float: return s / 255.0 / n)


static func camadas(p: Dictionary) -> Array:
	var c: Array = p.get("camadas", [])
	var saida: Array = []
	for k in MAX_CAMADAS:
		saida.append(c[k] if k < c.size() and typeof(c[k]) == TYPE_DICTIONARY else {})
	return saida


static func _arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
