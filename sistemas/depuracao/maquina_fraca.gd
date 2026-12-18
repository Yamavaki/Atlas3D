class_name MaquinaFraca
extends RefCounted
## Estimativa do tempo de CPU e GPU na máquina-alvo do nível baixo (meta do Gustavo): notebook com
## i3-7020U (2 núcleos, 4 threads, 2,3 GHz sem turbo), Intel HD 620 e 4 GB de RAM. Mede uma vez uma conta
## fixa em GDScript (o que mais pesa no nosso quadro é script) e compara com o tempo dela no i3.
## fator() >= 1: quantas vezes o i3 é mais lento que esta máquina. Estimativa, não medida: confirmar num
## aparelho de verdade (Etapa 12).

## Microssegundos da conta de medir() no i3-7020U. Calibrado assim: o Ryzen 7 7800X3D do Gustavo leva
## ~3.700 us; o i3-7020U tem ~2,6× menos desempenho de 1 núcleo (PassMark ~1.450 contra ~3.800).
const REFERENCIA_US := 9500.0
const NUCLEOS := 2  ## i3-7020U: 2 núcleos com 4 threads
const THREADS := 4
const FATOR_MAX := 8.0
const NOME := "i3-7020U + HD 620"
## Placa de vídeo: quantas vezes a HD 620 é mais lenta que a desta máquina, pelo nome (G3DMark aproximado,
## HD 620 ~ 950). A primeira palavra-chave que aparece no nome vale; sem nenhuma: 10.
const GPU_FATORES := [
	["RTX 50", 34.0], ["RTX 40", 28.0], ["RTX 30", 20.0], ["RTX 20", 14.0], ["GTX 16", 9.0], ["GTX 10", 9.0],
	["RX 9", 30.0], ["RX 7", 24.0], ["RX 6", 18.0], ["RX 5", 10.0], ["ARC", 12.0], ["IRIS XE", 2.5],
	["UHD", 1.0], ["HD GRAPHICS", 1.0], ["HD 6", 1.0], ["RADEON(TM) GRAPHICS", 2.0], ["VEGA", 1.6],
	["LLVMPIPE", 1.0], ["SWIFTSHADER", 1.0],
]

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


static var _fator_gpu := -1.0


## Quantas vezes a HD 620 é mais lenta que a placa desta máquina (pelo nome; 1 = já é fraca).
static func fator_gpu() -> float:
	if _fator_gpu < 0.0:
		var nome := RenderingServer.get_video_adapter_name().to_upper()
		_fator_gpu = 10.0
		for par in GPU_FATORES:
			if nome.contains(String(par[0])):
				_fator_gpu = float(par[1])
				break
	return _fator_gpu


## Tempo (ms) que a placa levaria na HD 620 para o quadro de "gpu_ms" medido aqui.
static func estimar_gpu(gpu_ms: float) -> float:
	return gpu_ms * fator_gpu()


## Tempo (ms) que o quadro de "cpu_ms" medido aqui levaria na máquina fraca.
static func estimar(cpu_ms: float) -> float:
	return cpu_ms * fator()
