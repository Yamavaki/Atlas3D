class_name RecorteParedes
extends RefCounted
## Recorte das paredes como no The Sims: a parede que está virada para a câmera e tem um cômodo atrás dela
## (do ponto de vista da câmera) fica baixa, um toco, na parede INTEIRA, de ponta a ponta. A parede do
## fundo (atrás dela é a rua) fica de pé.
## Com foco (pedido do Gustavo, 17/12): só corta a parede que fica entre a câmera e o cômodo do foco (o
## cômodo do token seguido, ou o cômodo debaixo do mouse do mestre). Paredes de outros cômodos ficam de pé;
## foco fora de qualquer cômodo não corta nada.
##
## Cada parede tem um índice (UV2.x da malha; 0 = nunca corta: piso, pilar, escada, telhado). Aqui fica,
## por índice, a altura do corte no mundo, numa textura que o material_mesa.gdshader lê no vértice.
## Entrada: registro das paredes (MalhaEstrutura chama "parede" e "miolo" ao montar) e, a cada quadro, a
## direção em que a câmera olha e quais construções/andares podem ser cortados. Saída: a textura.

const TOCO := 0.6        ## altura (m, acima do piso do andar) da parede cortada
const LIMIAR := 0.12     ## parede quase de lado para a câmera (|seno| menor que isto) não corta
const LARGURA := 256     ## largura da textura de índices
const SEM_CORTE := 1.0e6
const ALCANCE := 3.0     ## padrão: quantos metros de chão atrás de si uma parede tapa (a "sombra" dela)
const ALTURA_TAPA := 2.5 ## altura (m) de parede que conta para a sombra (a câmera passa por cima do resto)
const SEM_FOCO := Vector3(INF, INF, INF)  ## decidir sem foco: corta todas as paredes da regra

## Por índice: {construcao, cota (piso do andar, mundo), n (Vector2 no mundo, para o lado A),
## dentro_a, dentro_b} para parede; {construcao, cota, miolo: [índices]} para o encontro de paredes.
var _pedido: Array = []  ## o último pedido do decidir (igual = nada a fazer)
var alcance := ALCANCE  ## sombra da parede (m); a CamadaVisao acerta pela inclinação da câmera
var _itens: Dictionary = {}
var _comodos: Array = []  # [{construcao, cota, poli (mundo), caixa}]
var _livres: Array[int] = []
var _proximo := 1
var _cortadas: Dictionary = {}   # índice -> altura do corte no mundo
var _imagem: Image
var textura: ImageTexture
var _sujo := true


func limpar() -> void:
	_itens.clear()
	_comodos.clear()
	_livres.clear()
	_proximo = 1
	_cortadas.clear()
	_sujo = true


func _novo_indice() -> int:
	if not _livres.is_empty():
		return _livres.pop_back()
	_proximo += 1
	return _proximo - 1


## Registra um trecho de parede. n = normal do lado A (no mundo, horizontal); dentro_a/dentro_b = há
## cômodo daquele lado. cota = altura do piso do andar no mundo; a, b = pontas no mundo (x, z). Devolve o
## índice (vai no UV2.x).
func parede(construcao: String, cota: float, n: Vector2, dentro_a: bool, dentro_b: bool, a := Vector2.ZERO, b := Vector2.ZERO) -> int:
	var i := _novo_indice()
	_itens[i] = {"construcao": construcao, "cota": cota, "n": n.normalized(), "dentro_a": dentro_a, "dentro_b": dentro_b, "a": a, "b": b}
	_sujo = true
	return i


## Registra um cômodo (contorno no mundo, x e z) para achar o cômodo do foco.
func comodo(construcao: String, cota: float, poli: PackedVector2Array) -> void:
	_comodos.append({"construcao": construcao, "cota": cota, "poli": poli, "caixa": Vetor2D.caixa(poli).grow(0.01)})


## O cômodo onde está o ponto p (x = x, y = altura do piso, z = z), ou {}. pode = {construção: cota do
## andar à vista}: o cômodo do andar à vista da casa debaixo do ponto vale primeiro, seja qual for a altura
## de p (casa com base mais alta ou mais baixa, andar de cima de outra casa).
func comodo_em(p: Vector3, pode := {}) -> Dictionary:
	var q := Vector2(p.x, p.z)
	var melhor := {}
	var visto := {}
	for c: Dictionary in _comodos:
		if not (c.caixa as Rect2).has_point(q) or not Geometry2D.is_point_in_polygon(q, c.poli):
			continue
		if pode.has(c.construcao) and absf(float(pode[c.construcao]) - float(c.cota)) < 0.01:
			visto = c
		if absf(float(c.cota) - p.y) <= 0.6 and (melhor.is_empty() or float(c.cota) > float(melhor.cota)):
			melhor = c
	return visto if not visto.is_empty() else melhor


## A parede (pontas a, b) fica entre a câmera e o cômodo P? A "sombra" da parede (o trecho de chão que
## ela tapa, olhando na direção "olhar": a parede arrastada ALCANCE metros para trás) cai em cima do
## cômodo. Assim a parede de dentro de uma sala em L que separa outro cômodo não corta: a sombra dela cai
## no outro cômodo, não na sala.
static func tapa(a: Vector2, b: Vector2, P: PackedVector2Array, olhar: Vector2, sombra := ALCANCE) -> bool:
	var d := b - a
	var L := d.length()
	if L < 0.05:
		return false
	var u := d / L
	var folga := minf(0.15, L * 0.25)  # as pontas encostam nas paredes de lado: não contam
	var a2 := a + u * folga
	var b2 := b - u * folga
	var atras := olhar * sombra
	var Q := PackedVector2Array([a2, b2, b2 + atras, a2 + atras])
	var area := 0.0
	for R in Geometry2D.intersect_polygons(Q, P):
		area += absf(Vetor2D.area(R))
	return area > 0.25


## Registra o topo de um encontro de 3 ou mais paredes: corta junto quando alguma delas corta.
func miolo(construcao: String, cota: float, paredes: Array) -> int:
	var i := _novo_indice()
	_itens[i] = {"construcao": construcao, "cota": cota, "miolo": paredes.duplicate()}
	_sujo = true
	return i


## Esquece as paredes de uma construção (ela vai ser refeita ou apagada).
func tirar(construcao: String) -> void:
	_comodos = _comodos.filter(func(c): return c.construcao != construcao)
	for i in _itens.keys():
		if _itens[i].construcao == construcao:
			_itens.erase(i)
			_cortadas.erase(i)
			_livres.append(i)
	_sujo = true


func quantas() -> int:
	return _itens.size()


## A regra (pura, para os testes): a câmera olha na direção "olhar" (horizontal, da câmera para a cena).
## Corta quando a parede está de frente para a câmera e do lado de trás dela há um cômodo.
static func corta(n: Vector2, dentro_a: bool, dentro_b: bool, olhar: Vector2) -> bool:
	var s := n.dot(-olhar)  # > 0: a câmera está do lado A
	if s > LIMIAR:
		return dentro_b
	if s < -LIMIAR:
		return dentro_a
	return false


## Decide de novo quais paredes cortam. pode = {id da construção: cota (mundo) do andar que pode ser
## cortado}: só esse andar (o mais alto que aparece) corta; quem não está ali fica inteiro.
## ligado = false: nada corta. foco = ponto (x, altura do piso, z) do token ou do mouse: só corta o que
## tapa o cômodo dele (SEM_FOCO: corta tudo o que a regra manda). Só mexe na textura quando algo muda.
func decidir(olhar: Vector2, pode: Dictionary, ligado: bool, foco := SEM_FOCO) -> bool:
	if olhar.length_squared() < 1e-6:
		olhar = Vector2(0, -1)
	olhar = olhar.normalized()
	# câmera, foco e andares iguais aos do quadro anterior: nada muda (a conta percorre todas as paredes)
	var pedido := [olhar, ligado, foco, alcance, pode]
	if not _sujo and pedido == _pedido:
		return false
	_pedido = pedido
	var novas := {}
	var alvo := {}
	if ligado and foco != SEM_FOCO:
		alvo = comodo_em(foco, pode)
		ligado = not alvo.is_empty()
	if ligado:
		for i in _itens:
			var it: Dictionary = _itens[i]
			if it.has("miolo") or not pode.has(it.construcao) or absf(float(pode[it.construcao]) - float(it.cota)) > 0.01:
				continue
			if not alvo.is_empty() and (it.construcao != alvo.construcao or absf(float(it.cota) - float(alvo.cota)) > 0.01 or not tapa(it.a, it.b, alvo.poli, olhar, alcance)):
				continue
			if corta(it.n, it.dentro_a, it.dentro_b, olhar):
				novas[i] = float(it.cota) + TOCO
		for i in _itens:
			var it: Dictionary = _itens[i]
			if it.has("miolo") and it.miolo.any(func(j): return novas.has(j)):
				novas[i] = float(it.cota) + TOCO
	if not _sujo and novas == _cortadas:
		return false
	_cortadas = novas
	_sujo = false
	_montar_textura()
	return true


func cortada(i: int) -> bool:
	return _cortadas.has(i)


func cortadas() -> Dictionary:
	return _cortadas


## Altura (mundo) do corte da parede i, ou SEM_CORTE.
func altura(i: int) -> float:
	return float(_cortadas.get(i, SEM_CORTE))


func _montar_textura() -> void:
	var alt := maxi(1, ceili(float(_proximo) / LARGURA))
	if _imagem == null or _imagem.get_height() != alt:
		_imagem = Image.create(LARGURA, alt, false, Image.FORMAT_RF)
	_imagem.fill(Color(SEM_CORTE, 0, 0))
	for i in _cortadas:
		_imagem.set_pixel(i % LARGURA, floori(float(i) / LARGURA), Color(float(_cortadas[i]), 0, 0))
	if textura == null or textura.get_height() != alt:
		textura = ImageTexture.create_from_image(_imagem)
	else:
		textura.update(_imagem)
