class_name MaquinaFraca
extends RefCounted
## Estimativa do tempo de CPU numa máquina fraca (notebook antigo de 2 núcleos), para a meta não enganar
## num PC forte. Mede uma vez uma conta fixa em GDScript (o que mais pesa no nosso quadro é script) e
## compara com o tempo que a mesma conta leva na máquina de referência. fator() >= 1: quantas vezes a
## fraca é mais lenta que esta. Estimativa, não medida: confirmar num aparelho de verdade (Etapa 12).

## Microssegundos da conta de medir() na máquina fraca de referência (estimado: ~1,6× a nuvem de teste,
## onde ela leva ~4.400 us; um PC forte de hoje leva perto da metade da nuvem).
const REFERENCIA_US := 7000.0
const NUCLEOS := 2  ## a máquina fraca: o que vai para outro núcleo ainda divide o quadro com o principal
const FATOR_MAX := 8.0

static var _fator := -1.0


## Quantas vezes a máquina fraca é mais lenta que esta (1 = esta já é fraca ou mais lenta).
static func fator() -> float:
	if _fator < 0.0:
		var melhor := INF
		for i in 3:  # o melhor de 3 (o primeiro pega a cache fria)
			melhor = minf(melhor, medir())
		_fator = clampf(REFERENCIA_US / maxf(melhor, 1.0), 1.0, FATOR_MAX)
	return _fator


## Uma conta fixa (laços, vetores, dicionário e lista, como nos sistemas do jogo). Devolve microssegundos.
static func medir() -> float:
	var t0 := Time.get_ticks_usec()
	var d := {}
	var soma := Vector2.ZERO
	var lista := PackedVector2Array()
	for i in 20000:
		var v := Vector2(i % 97, i % 89) * 0.5
		soma += v.rotated(0.01 * (i % 7))
		d[i % 512] = v.length()
		if i % 4 == 0:
			lista.append(v)
	var _x := soma.length() + float(d.size()) + lista.size()
	return float(Time.get_ticks_usec() - t0)


## Tempo (ms) que o quadro de "cpu_ms" medido aqui levaria na máquina fraca.
static func estimar(cpu_ms: float) -> float:
	return cpu_ms * fator()
