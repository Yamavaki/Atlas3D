class_name Decals
extends RefCounted
## Decals soltos (Etapa 8B, B7): imagens coladas em paredes, telhados, chão e formas (rachadura, musgo,
## fuligem, sangue, runas...). Só dados e contas: lugar no mundo, editar com desfazer.
## Entrada: a receita. Saída: transformações (LotesDecals desenha) e {ops, nome} para o Historico.
##
## decals na receita: [{id, imagem, pos: [x, y, z], normal: [x, y, z], giro (graus), tamanho (m),
##   cor: "#rrggbb" (tinge; sem = branco), preso_a: id da forma (pos e normal no espaço dela: segue a forma
##   e some com ela), camada: "construção/Andar_n" (some quando o andar é cortado)}]

const ATLAS := "res://assets/proprios/decals/atlas_decals.png"
const LADO_ATLAS := 8  ## quadros por lado
## [id, nome] na ordem dos quadros do atlas (ferramentas/gerar_decals.gd).
const IMAGENS := [["rachadura", "Rachadura"], ["rachadura_fina", "Rachadura fina"], ["umidade", "Umidade"],
	["musgo", "Musgo"], ["fuligem", "Fuligem"], ["folhas", "Folhas"], ["sangue", "Sangue"], ["tinta", "Tinta"],
	["runa", "Runa"], ["limo", "Limo escorrido"], ["sujeira", "Sujeira"], ["pegadas", "Pegadas"]]
const AFASTAR := 0.01  ## m da superfície (sem brigar com ela no depth)
const TAMANHO_PADRAO := 1.0


static func indice(imagem: String) -> int:
	for i in IMAGENS.size():
		if IMAGENS[i][0] == imagem:
			return i
	return 0


static func tamanho(d: Dictionary) -> float:
	var v: Variant = d.get("tamanho")
	return maxf(0.05, float(v)) if v is float or v is int else TAMANHO_PADRAO


static func cor(d: Dictionary) -> Color:
	var c := String(d.get("cor", ""))
	return Color.html(c) if c != "" and Color.html_is_valid(c) else Color.WHITE


## Transformação (mundo) do quadrado do decal: z = normal, x deitado (na parede, horizontal), giro em volta
## da normal, escala = tamanho. formas: id -> Transform3D (Decals.xfs_das_formas). null = preso a nada que exista.
static func xf(d: Dictionary, formas := {}) -> Variant:
	var pos := Formas._v3(d.get("pos"), Vector3.ZERO)
	var n := Formas._v3(d.get("normal"), Vector3.UP).normalized()
	if n == Vector3.ZERO:
		n = Vector3.UP
	var base := Transform3D.IDENTITY
	var preso := String(d.get("preso_a", ""))
	if preso != "":
		if not formas.has(preso):
			return null
		base = formas[preso]
	var x := Vector3.UP.cross(n) if absf(n.y) < 0.95 else Vector3.RIGHT
	x = x.normalized()
	var y := n.cross(x)
	var b := Basis(x, y, n).rotated(n, deg_to_rad(float(d.get("giro", 0.0)))).scaled_local(Vector3.ONE * tamanho(d))
	var local := Transform3D(b, pos + n * AFASTAR)
	return base * local


static func xfs_das_formas(dados: Dictionary) -> Dictionary:
	var saida := {}
	for f in dados.get("formas", []):
		saida[String(f.get("id", ""))] = Formas.xf_da_forma(f)
	return saida


## Decal novo. opc: imagem, pos (Vector3, mundo), normal (Vector3), giro, tamanho, cor, preso_a (o pos e a
## normal vão para o espaço da forma), camada.
static func criar(dados: Dictionary, opc: Dictionary) -> Dictionary:
	var lista := [opc]
	return criar_varios(dados, lista)


## Vários decals num passo só (o pincel de detalhes, colar várias vezes).
static func criar_varios(dados: Dictionary, lista: Array) -> Dictionary:
	var ops: Array = []
	if typeof(dados.get("decals")) != TYPE_ARRAY:
		ops.append(Operacoes.muda(dados, [], {"decals": []}))
	var novos: Array = []
	var formas := xfs_das_formas(dados)
	var usados := Receita.ids(dados)  # ids de toda a receita (únicos no mapa inteiro)
	var proximo := 1
	for opc: Dictionary in lista:
		while usados.has("dc%d" % proximo):
			proximo += 1
		var id := "dc%d" % proximo
		usados[id] = true
		var pos: Vector3 = opc.get("pos", Vector3.ZERO)
		var n: Vector3 = (opc.get("normal", Vector3.UP) as Vector3).normalized()
		var preso := String(opc.get("preso_a", ""))
		if preso != "" and formas.has(preso):
			var inv: Transform3D = (formas[preso] as Transform3D).affine_inverse()
			pos = inv * pos
			n = (inv.basis * n).normalized()
		else:
			preso = ""
		var d := {"id": id, "imagem": String(opc.get("imagem", "rachadura")), "pos": _arr(pos), "normal": _arr(n)}
		for k in ["giro", "tamanho", "cor", "camada"]:
			if opc.get(k) != null and str(opc.get(k)) != "":
				d[k] = snappedf(float(opc[k]), 0.01) if opc[k] is float else opc[k]
		if preso != "":
			d["preso_a"] = preso
		ops.append(Operacoes.cria(["decals"], d))
		novos.append(id)
	return {"ops": ops, "nome": "Pôr decal" if lista.size() == 1 else "Pôr detalhes", "novos": novos}


static func mudar(dados: Dictionary, id: String, campos: Dictionary) -> Dictionary:
	if achar(dados, id).is_empty():
		return {"ops": [], "nome": ""}
	return {"ops": [Operacoes.muda(dados, ["decals", id], campos)], "nome": "Mudar decal"}


static func apagar(dados: Dictionary, ids: Array) -> Dictionary:
	var ops: Array = []
	for id in ids:
		if not achar(dados, String(id)).is_empty():
			ops.append(Operacoes.apaga(dados, ["decals"], String(id)))
	return {"ops": ops, "nome": "Apagar decal"}


static func achar(dados: Dictionary, id: String) -> Dictionary:
	for d in dados.get("decals", []):
		if String(d.get("id", "")) == id:
			return d
	return {}


## Ids dos decals cujo centro (mundo) está a até r de p.
static func perto(dados: Dictionary, p: Vector3, r: float) -> Array:
	var formas := xfs_das_formas(dados)
	var saida: Array = []
	for d in dados.get("decals", []):
		var x: Variant = xf(d, formas)
		if x != null and (x as Transform3D).origin.distance_to(p) <= r:
			saida.append(String(d.get("id", "")))
	return saida


static func _arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
