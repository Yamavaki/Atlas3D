class_name Catalogo
extends RefCounted
## Catálogo dos assets (móveis, barris, pedras, plantas): o que existe, o tamanho, as partes que mudam de
## cor e como barram o token. Só dados: quem desenha é a BibliotecaAssets (sistemas/mapa).
##
## Cada pasta de assets pode ter um catalogo.json:
##   {"assets": [{"id": "mesa_taverna", "nome": "Mesa de taverna", "categoria": "moveis",
##     "arquivo": "modelos/mesa_taverna", "tamanho": [1.6, 0.78, 0.9], "tris": 400,
##     "partes": ["Tampo", "Pés"], "hitbox": {"tipo": "sobe"}, "tags": ["taverna"]}]}
## arquivo: sem extensão (.glb, .tscn ou .res), relativo à pasta ou res://. Os de terceiros moram na pasta
## deles (fora do git). Um objeto antigo da receita (campo "modelo") usa o caminho como id: de() acha a
## entrada pelo arquivo ou monta uma com valores padrão.

const PASTAS := ["res://assets/proprios", "res://assets/gerados", "res://assets/terceiros", "user://assets"]
const CATEGORIAS := [
	["moveis", "Móveis"], ["recipientes", "Recipientes"], ["natureza", "Natureza"],
	["luz", "Luz"], ["construcao", "Construção"], ["diversos", "Diversos"],
]
## Como o objeto age no jogo: barra (não passa), sobe (vira chão no topo), passa (tapete, planta baixa).
const HITBOX := ["auto", "barra", "sobe", "passa"]
const MAX_PARTES := 4  ## cores por objeto (INSTANCE_CUSTOM tem 4 números)
const SUBIR_MAX_M := 1.2  ## topo até aqui e pegada grande: dá para subir (mesa, caixote, balcão)
const PASSA_MAX_M := 0.15  ## mais baixo que isto: passa por cima (tapete, entulho raso)

var itens := {}  ## id -> entrada normalizada
var _por_arquivo := {}  ## arquivo -> id
var ordem: Array[String] = []

static var _padrao: Catalogo


## O catálogo do jogo (todas as PASTAS), lido uma vez.
static func padrao() -> Catalogo:
	if _padrao == null:
		_padrao = Catalogo.new()
		for p in PASTAS:
			_padrao.carregar_pasta(p)
	return _padrao


## Esquece o catálogo lido (assets importados agora).
static func recarregar() -> void:
	_padrao = null


func carregar_pasta(pasta: String) -> int:
	var arq := pasta.path_join("catalogo.json")
	if not FileAccess.file_exists(arq):
		return 0
	var j = JSON.parse_string(FileAccess.get_file_as_string(arq))
	if typeof(j) != TYPE_DICTIONARY:
		push_warning("Catálogo inválido: %s" % arq)
		return 0
	return juntar(j.get("assets", []), pasta)


## Junta entradas (de um catalogo.json) ao catálogo. Devolve quantas entraram.
func juntar(entradas: Array, pasta := "") -> int:
	var n := 0
	for e in entradas:
		if typeof(e) != TYPE_DICTIONARY or String(e.get("id", "")) == "":
			continue
		var d := normalizar(e, pasta)
		if not itens.has(d.id):
			ordem.append(d.id)
		itens[d.id] = d
		_por_arquivo[d.arquivo] = d.id
		n += 1
	return n


static func normalizar(e: Dictionary, pasta := "") -> Dictionary:
	var d: Dictionary = e.duplicate(true)
	var arq := String(d.get("arquivo", d.id))
	if pasta != "" and not arq.begins_with("res://") and not arq.begins_with("user://"):
		arq = pasta.path_join(arq)
	d["arquivo"] = arq
	d["nome"] = String(d.get("nome", String(d.id).capitalize()))
	d["categoria"] = String(d.get("categoria", "diversos"))
	var t: Array = d.get("tamanho", [1, 1, 1])
	d["tamanho"] = [float(t[0]), float(t[1]), float(t[2])] if t.size() >= 3 else [1.0, 1.0, 1.0]
	var partes: Array = d.get("partes", [])
	d["partes"] = partes.slice(0, MAX_PARTES) if not partes.is_empty() else ["Tudo"]
	d["cores"] = d.get("cores", [])
	d["tags"] = d.get("tags", [])
	d["escala"] = float(d.get("escala", 1.0))
	var h: Dictionary = d.get("hitbox", {})
	d["hitbox"] = {"tipo": String(h.get("tipo", "auto")), "tapa_visao": bool(h.get("tapa_visao", false))}
	if h.has("topo"):
		d.hitbox["topo"] = float(h.topo)
	return d


## A entrada do asset (por id, ou pelo caminho do arquivo dos objetos antigos). Nunca vazia.
func de(id: String) -> Dictionary:
	if itens.has(id):
		return itens[id]
	if _por_arquivo.has(id):
		return itens[_por_arquivo[id]]
	return normalizar({"id": id, "arquivo": id, "nome": id.get_file().capitalize()})


func tem(id: String) -> bool:
	return itens.has(id) or _por_arquivo.has(id)


## Assets da categoria ("" = todas) cujo nome, id ou etiqueta contém a busca (sem caixa nem acento).
func lista(categoria := "", busca := "") -> Array:
	var b := sem_acento(busca.strip_edges().to_lower())
	var saida: Array = []
	for id in ordem:
		var e: Dictionary = itens[id]
		if e.get("oculto", false):
			continue  # peça de um modular (o navegador mostra só a de entrada)
		if categoria != "" and e.categoria != categoria:
			continue
		if b != "":
			var texto := sem_acento(("%s %s %s" % [e.nome, e.id, " ".join(e.tags)]).to_lower())
			if not b in texto:
				continue
		saida.append(e)
	return saida


static func sem_acento(s: String) -> String:
	var de_ := "áàâãäéèêëíìîïóòôõöúùûüç"
	var para := "aaaaaeeeeiiiiooooouuuuc"
	var r := s
	for i in de_.length():
		r = r.replace(de_[i], para[i])
	return r


## O tipo que vale: o do objeto, senão o do catálogo; "auto" decide pelo tamanho (já com a escala).
static func hitbox_tipo(entrada: Dictionary, objeto := {}) -> String:
	var tipo := String(objeto.get("hitbox", {}).get("tipo", "")) if typeof(objeto.get("hitbox")) == TYPE_DICTIONARY else ""
	if tipo == "" or tipo == "auto":
		tipo = String(entrada.get("hitbox", {}).get("tipo", "auto"))
	if tipo != "auto":
		return tipo
	var tam := tamanho(entrada, objeto)
	if tam.y < PASSA_MAX_M:
		return "passa"
	if tam.y <= SUBIR_MAX_M and minf(tam.x, tam.z) >= 0.4:
		return "sobe"
	return "barra"


## Altura (m, a partir da base do objeto) onde se pisa quando ele "sobe": hitbox.topo (do objeto ou do
## catálogo, na escala do catálogo) vezes as escalas; sem ela, o alto da caixa (cadeira: o assento, não o encosto).
static func altura_topo(entrada: Dictionary, objeto := {}) -> float:
	var h: Dictionary = objeto.get("hitbox", {}) if typeof(objeto.get("hitbox")) == TYPE_DICTIONARY else {}
	var t = h.get("topo", entrada.get("hitbox", {}).get("topo"))
	if t == null:
		return tamanho(entrada, objeto).y
	return float(t) * float(entrada.get("escala", 1.0)) * escala_de(objeto).y


## Tamanho no mundo (x, altura, z) do objeto: o do catálogo vezes as escalas (catálogo e objeto).
static func tamanho(entrada: Dictionary, objeto := {}) -> Vector3:
	var t: Array = entrada.get("tamanho", [1, 1, 1])
	return Vector3(float(t[0]), float(t[1]), float(t[2])) * float(entrada.get("escala", 1.0)) * escala_de(objeto)


## Escala do objeto da receita: número (igual nos 3 eixos) ou [x, y, z].
static func escala_de(objeto: Dictionary) -> Vector3:
	var e = objeto.get("escala", 1.0)
	if typeof(e) == TYPE_ARRAY and e.size() >= 3:
		return Vector3(float(e[0]), float(e[1]), float(e[2]))
	if typeof(e) in [TYPE_FLOAT, TYPE_INT]:
		return Vector3.ONE * float(e)
	return Vector3.ONE


## Nome do asset do objeto ("asset", ou o "modelo" das receitas antigas).
static func asset_de(objeto: Dictionary) -> String:
	return String(objeto.get("asset", objeto.get("modelo", "")))
