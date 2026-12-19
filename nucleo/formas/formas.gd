class_name Formas
extends RefCounted
## Formas modeladas (Etapa 8B): peças primitivas e perfis 2D com somar, subtrair e cruzar, como no Blender.
## Só dados e contas: ler peças com padrão, transformações, hash para o cache da malha assada e caixa.
## Entrada: a forma da receita. Saída: valores prontos para quem assa (AssarFormas) e para o editor.
##
## Forma na receita ("formas"):
##   {id, nome, pos: [x, y, z], giro: [x, y, z] (graus), escala: [x, y, z], barra: "auto"|"barra"|"sobe"|"nada",
##    pecas: [peça...], pintura: {...} (B6)}
## Peça: {id, tipo, op: "somar"|"subtrair"|"cruzar", pos, giro, escala, material, oculto, + parâmetros do tipo}
##   caixa {tam: [x, y, z]} · cilindro {raio, raio_topo, altura, lados} · esfera {raio, lados, aneis}
##   cone {raio, altura, lados} · prisma {raio, altura, lados} · extrusao {perfil, profundidade}
##   torno {perfil, angulo, lados} · varredura {perfil, caminho} · grupo {pecas}
## A ordem da lista decide: cada peça age sobre o que veio antes dela (a primeira sempre soma).

const TIPOS := ["caixa", "cilindro", "esfera", "cone", "prisma", "extrusao", "torno", "varredura", "grupo"]
const OPS := ["somar", "subtrair", "cruzar"]
const MAX_PECAS := 64
const AVISO_TRIANGULOS := 20000
## Parâmetros de cada tipo (o que falta na receita vale isto). Perfil: Perfil2D (curvas).
const PADRAO := {
	"caixa": {"tam": [1.0, 1.0, 1.0]},
	"cilindro": {"raio": 0.5, "raio_topo": -1.0, "altura": 1.0, "lados": 16},
	"esfera": {"raio": 0.5, "lados": 16, "aneis": 8},
	"cone": {"raio": 0.5, "altura": 1.0, "lados": 16},
	"prisma": {"raio": 0.5, "altura": 1.0, "lados": 3},
	"extrusao": {"perfil": {"curvas": []}, "profundidade": 0.2},
	"torno": {"perfil": {"curvas": []}, "angulo": 360.0, "lados": 16},
	"varredura": {"perfil": {"curvas": []}, "caminho": {"pontos": [], "fechado": false}},
	"grupo": {"pecas": []},
}
## Campos que não mudam a malha (ficam fora do hash).
const FORA_DO_HASH := ["id", "nome", "pintura", "barra", "pos_forma"]
## Lados mínimos por qualidade (cilindro, esfera, cone, torno): o nível baixo usa menos.
const LADOS_BAIXO := 0.5


## Valor do parâmetro k da peça (o da receita ou o padrão do tipo).
static func param(p: Dictionary, k: String) -> Variant:
	if p.has(k) and p[k] != null:
		return p[k]
	return PADRAO.get(String(p.get("tipo", "caixa")), {}).get(k)


static func op(p: Dictionary) -> String:
	var o := String(p.get("op", "somar"))
	return o if o in OPS else "somar"


## Peça nova do tipo, com id. Só o tipo e o que vier em opc vão para a receita (o resto é padrão).
static func peca_nova(id: String, tipo: String, opc := {}) -> Dictionary:
	var p := {"id": id, "tipo": tipo if tipo in TIPOS else "caixa"}
	for k in opc:
		p[k] = opc[k]
	return p


## Transformação da peça dentro da forma (pos, giro em graus XYZ, escala).
static func xf_da_peca(p: Dictionary) -> Transform3D:
	return xf(_v3(p.get("pos"), Vector3.ZERO), _v3(p.get("giro"), Vector3.ZERO), _v3_ou_num(p.get("escala")))


## Transformação da forma no mundo.
static func xf_da_forma(f: Dictionary) -> Transform3D:
	return xf(_v3(f.get("pos"), Vector3.ZERO), _v3(f.get("giro"), Vector3.ZERO), _v3_ou_num(f.get("escala")))


static func xf(pos: Vector3, giro_graus: Vector3, escala: Vector3) -> Transform3D:
	var b := Basis.from_euler(giro_graus * (PI / 180.0)).scaled_local(escala)
	return Transform3D(b, pos)


## Lados de cilindro/esfera/cone/torno no nível de qualidade (baixo = metade, mínimo 6).
static func lados(p: Dictionary, k := "lados", baixo := false) -> int:
	var n := int(param(p, k))
	if baixo:
		n = maxi(6 if k == "lados" else 4, roundi(n * LADOS_BAIXO))
	return clampi(n, 3, 128)


## Peças de verdade (sem as escondidas), na ordem; grupos ficam como grupos.
static func visiveis(pecas: Array) -> Array:
	return pecas.filter(func(p): return typeof(p) == TYPE_DICTIONARY and not p.get("oculto", false))


## Total de peças (grupos contam as de dentro).
static func contar(pecas: Array) -> int:
	var n := 0
	for p in pecas:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		n += 1
		if String(p.get("tipo", "")) == "grupo":
			n += contar(p.get("pecas", []))
	return n


## Caminho de ids de uma peça dentro da forma (para Operacoes): ["formas", f, "pecas", g, "pecas", p].
static func caminho(forma_id: String, ids: Array) -> Array:
	var c: Array = ["formas", forma_id]
	for id in ids:
		c.append_array(["pecas", String(id)])
	return c


## Ids (caminho dentro da forma) da peça id, procurando em grupos; [] se não há.
static func achar(pecas: Array, id: String) -> Array:
	for p in pecas:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		if String(p.get("id", "")) == id:
			return [id]
		if String(p.get("tipo", "")) == "grupo":
			var dentro := achar(p.get("pecas", []), id)
			if not dentro.is_empty():
				return [String(p.id)] + dentro
	return []


## Hash da malha da peça (ou do grupo inteiro): muda só quando a geometria muda. baixo = nível de qualidade.
static func hash_peca(p: Dictionary, baixo := false) -> String:
	return ("%s|%s" % [_texto_estavel(_sem_extras(p)), baixo]).sha1_text().substr(0, 16)


## Hash da malha da forma (no espaço da forma: pos/giro/escala da forma não entram).
static func hash_forma(f: Dictionary, baixo := false) -> String:
	return ("%s|%s" % [_texto_estavel(_sem_extras({"pecas": f.get("pecas", [])})), baixo]).sha1_text().substr(0, 16)


## Caixa aproximada da forma no espaço dela (peças de somar; serve de lugar enquanto a malha não sai).
static func caixa(pecas: Array) -> AABB:
	var cx := AABB()
	var tem := false
	for p in visiveis(pecas):
		if op(p) != "somar":
			continue
		var c := caixa_da_peca(p)
		if c.size == Vector3.ZERO:
			continue
		cx = c if not tem else cx.merge(c)
		tem = true
	return cx


## Caixa da peça (no espaço de quem a contém).
static func caixa_da_peca(p: Dictionary) -> AABB:
	var local := _caixa_local_peca(p)
	if local.size == Vector3.ZERO:
		return local
	return xf_da_peca(p) * local


## Caixa da peça no espaço dela (sem a própria transformação).
static func _caixa_local_peca(p: Dictionary) -> AABB:
	var local := AABB()
	match String(p.get("tipo", "caixa")):
		"caixa":
			var t := _v3(param(p, "tam"), Vector3.ONE)
			local = AABB(-t * 0.5, t)
		"cilindro", "cone", "prisma":
			var r := maxf(float(param(p, "raio")), float(param(p, "raio_topo")) if p.get("tipo") == "cilindro" else 0.0)
			var h := float(param(p, "altura"))
			local = AABB(Vector3(-r, -h * 0.5, -r), Vector3(r * 2, h, r * 2))
		"esfera":
			var r := float(param(p, "raio"))
			local = AABB(-Vector3.ONE * r, Vector3.ONE * r * 2)
		"extrusao", "torno", "varredura":
			local = _caixa_perfil(p)
		"grupo":
			local = caixa(p.get("pecas", []))
	return local


static func _caixa_perfil(p: Dictionary) -> AABB:
	var r := Perfil2D.caixa(param(p, "perfil"))
	if r.size == Vector2.ZERO:
		return AABB()
	match String(p.tipo):
		"extrusao":
			var d := float(param(p, "profundidade"))
			return AABB(Vector3(r.position.x, r.position.y, -d * 0.5), Vector3(r.size.x, r.size.y, d))
		"torno":
			var raio := maxf(absf(r.position.x), absf(r.end.x))
			return AABB(Vector3(-raio, r.position.y, -raio), Vector3(raio * 2, r.size.y, raio * 2))
		_:
			var cam := Perfil2D.caixa({"curvas": [param(p, "caminho")]})
			var m := maxf(r.size.x, r.size.y)
			return AABB(Vector3(cam.position.x - m, r.position.y, cam.position.y - m),
				Vector3(cam.size.x + m * 2, r.size.y, cam.size.y + m * 2))


# ------------------------------------------------------------------ apoio
static func _sem_extras(v: Variant) -> Variant:
	if typeof(v) == TYPE_DICTIONARY:
		var d := {}
		for k in v:
			if not String(k) in FORA_DO_HASH:
				d[k] = _sem_extras(v[k])
		return d
	if typeof(v) == TYPE_ARRAY:
		return (v as Array).map(func(x): return _sem_extras(x))
	return v


## Texto com as chaves em ordem (o mesmo dado sempre dá o mesmo hash).
static func _texto_estavel(v: Variant) -> String:
	if typeof(v) == TYPE_DICTIONARY:
		var ks: Array = (v as Dictionary).keys()
		ks.sort()
		var partes: PackedStringArray = []
		for k in ks:
			partes.append("%s:%s" % [k, _texto_estavel(v[k])])
		return "{" + ",".join(partes) + "}"
	if typeof(v) == TYPE_ARRAY:
		var partes: PackedStringArray = []
		for x in v:
			partes.append(_texto_estavel(x))
		return "[" + ",".join(partes) + "]"
	if typeof(v) in [TYPE_FLOAT, TYPE_INT]:
		return str(snappedf(float(v), 0.0001))
	return str(v)


static func _v3(v: Variant, padrao: Vector3) -> Vector3:
	if typeof(v) == TYPE_ARRAY and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	if typeof(v) == TYPE_VECTOR3:
		return v
	return padrao


static func _v3_ou_num(v: Variant) -> Vector3:
	if typeof(v) in [TYPE_FLOAT, TYPE_INT]:
		return Vector3.ONE * float(v)
	return _v3(v, Vector3.ONE)
