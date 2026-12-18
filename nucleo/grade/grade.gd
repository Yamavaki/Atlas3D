class_name Grade
extends RefCounted
## A grade do jogo, por cima do mundo em metros. O token ocupa casas inteiras; distância e área contam casas.
## Entrada: a seção "grade" da receita. Saída: conversões casa ↔ metros, encaixe e contagem de casas.
## Tamanhos comuns: 1 m (Nauren), 1,5 m (D&D) ou qualquer outro (por exemplo, 2 m).

const PREDEFINIDAS := {"1 m": 1.0, "1,5 m": 1.5, "2 m": 2.0}
## "1": toda casa vale 1, inclusive na diagonal. "1-2-1": diagonais alternam 1 e 2.
const REGRAS_DIAGONAL := ["1", "1-2-1"]

var tipo := "quadrada"
var lado_m := 1.5
var origem := Vector2.ZERO
var regra_diagonal := "1"


func _init(lado := 1.5, origem_m := Vector2.ZERO) -> void:
	lado_m = maxf(lado, 0.01)
	origem = origem_m


static func de_receita(dados: Dictionary) -> Grade:
	var g: Dictionary = dados.get("grade", {})
	var o: Array = g.get("origem", [0, 0])
	var grade := Grade.new(float(g.get("lado_m", 1.5)), Vector2(float(o[0]), float(o[1])))
	grade.tipo = String(g.get("tipo", "quadrada"))
	grade.regra_diagonal = String(g.get("diagonal", "1"))
	return grade


## A mesma grade (lado, origem, tipo, diagonal), mesmo sendo outro objeto.
func igual(outra: Grade) -> bool:
	return outra != null and is_equal_approx(lado_m, outra.lado_m) and origem.is_equal_approx(outra.origem) \
		and tipo == outra.tipo and regra_diagonal == outra.regra_diagonal


func para_dicionario() -> Dictionary:
	var d := {"tipo": tipo, "lado_m": lado_m, "origem": [origem.x, origem.y]}
	if regra_diagonal != "1":
		d["diagonal"] = regra_diagonal
	return d


## Casa que contém o ponto (em metros, plano X-Z).
func casa_de(p: Vector2) -> Vector2i:
	var q := (p - origem) / lado_m
	return Vector2i(floori(q.x), floori(q.y))


## Canto de menor x e z da casa, em metros.
func canto(casa: Vector2i) -> Vector2:
	return origem + Vector2(casa) * lado_m


## Centro de um bloco de tamanho × tamanho casas que começa na casa dada (token Médio = 1, Grande = 2...).
func centro(casa: Vector2i, tamanho := 1) -> Vector2:
	return canto(casa) + Vector2.ONE * lado_m * tamanho * 0.5


## Casas que um token de tamanho × tamanho ocupa.
func casas_ocupadas(casa: Vector2i, tamanho := 1) -> Array[Vector2i]:
	var saida: Array[Vector2i] = []
	for x in tamanho:
		for z in tamanho:
			saida.append(casa + Vector2i(x, z))
	return saida


## Encaixa um ponto nas linhas da grade (subdivisoes = 2 encaixa também nas meias casas).
func encaixar(p: Vector2, subdivisoes := 1) -> Vector2:
	var passo := lado_m / maxi(subdivisoes, 1)
	return origem + ((p - origem) / passo).round() * passo


## Encaixa no centro da casa mais próxima.
func encaixar_no_centro(p: Vector2, tamanho := 1) -> Vector2:
	var meio := Vector2.ONE * lado_m * tamanho * 0.5
	var c := casa_de(p - meio + Vector2.ONE * lado_m * 0.5)
	return centro(c, tamanho)


## Distância em casas entre duas casas, pela regra de diagonal escolhida.
func distancia_casas(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(b.x - a.x)
	var dz := absi(b.y - a.y)
	var diag := mini(dx, dz)
	var reto := maxi(dx, dz) - diag
	if regra_diagonal == "1-2-1":
		return reto + diag + floori(diag / 2.0)
	return reto + diag


func metros(n_casas: float) -> float:
	return n_casas * lado_m


func casas(metros_: float) -> float:
	return metros_ / lado_m
