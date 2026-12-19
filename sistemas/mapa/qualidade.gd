class_name Qualidade
extends RefCounted
## Níveis de qualidade num lugar só: o que cada nível liga e a meta de desempenho dele.
## Entrada: nome do nível ("baixo", "medio", "alto") e as medidas do quadro. Saída: os ajustes e os avisos.
## Sem nó e sem cena: o ConstrutorMapa lê os ajustes, o painel lê as metas.
##
## As metas são o teto para o aparelho de cada nível manter o quadro no tempo:
##   baixo = notebook i3-7020U + HD 620 + 4 GB, a meta mínima do Gustavo (30 quadros por segundo);
##   medio = o mesmo processador com uma placa simples; os dois a 30 quadros por segundo ESTÁVEIS (decidido
##   pelo Gustavo): a meta confere o PIOR quadro estimado no i3 (MaquinaFraca), não a média; a placa só no
##   baixo (HD 620);
##   alto = PC com placa boa. São estimativas; a etapa do celular troca pelos números medidos lá.
## Espaço para depois (Etapa 12): LOD por distância e limite de tochas com sombra entram como campos novos aqui.

const NIVEIS := {
	"baixo": {
		"aparelho": "notebook i3-7020U + Intel HD 620, 4 GB (30 quadros por segundo estáveis)",
		"msaa": Viewport.MSAA_DISABLED,
		"escala_3d": 0.75,  # a cena 3D é desenhada a 75% da tela e esticada (a HD 620 pesa nos pixels); a interface não
		"ssao": false,
		"sombra_sol": false,
		"divisoes_sol": 2,
		"sombra_tochas": false,
		"luz_pintada": true,  # as tochas viram luz pintada pela CamadaVisao (não vaza parede, custa 0 desenho)
		"textura_cor": "_cor512.jpg",
		"normal": false,
		"modelo_baixo": true,
		"faixas_telhado": 6,  # faixas de um telhado curvo (cúpula, abóbada, sino)
		"passos_curva": 6,  # pedacinhos por quarto de círculo de uma parede curva (só a malha)
		"passo_terreno": 2,  # pontos do terreno por vértice da malha (2 = um a cada 2 m)
		"regiao_lotes": 64.0,  # m: região dos lotes de desenho (luz pintada: sem limite de luzes por malha; com tochas de verdade é menor)
		"espalhados_m": 25.0,  # m: grama e flores do pincel de espalhar somem além disto (da câmera)
		"resolucao_olho": 128,  # pixels de cada lado do cubo da visão 3D do token (OlhoVisao)
		"estimar_fraca": true,  # a meta de tempo confere a estimativa no i3-7020U (MaquinaFraca), não este PC
		"estimar_gpu": true,  # e a placa estimada na Intel HD 620
		"meta": {"desenhos": 300, "triangulos": 150000, "vram_mb": 256, "quadro_ms": 33.3},
	},
	"medio": {
		"aparelho": "o mesmo i3-7020U com placa de vídeo simples (30 quadros por segundo estáveis)",
		"msaa": Viewport.MSAA_DISABLED,
		"ssao": false,
		"sombra_sol": true,
		"divisoes_sol": 2,
		"sombra_tochas": true,
		"luz_pintada": false,
		"textura_cor": "_cor.jpg",
		"normal": true,
		"modelo_baixo": false,
		"faixas_telhado": 8,
		"passos_curva": 12,
		"passo_terreno": 1,
		"regiao_lotes": 32.0,  # cidade: poucas tochas por região de 32 m (o limite é 16 luzes por malha)
		"espalhados_m": 35.0,
		"luz_longe_m": 45.0,  # tocha mais longe da câmera que isto se apaga devagar (não ilumina nem faz sombra)
		"sombra_luz_longe_m": 25.0,  # sombra de tocha só até aqui da câmera (cada sombra de tocha = 6 passadas)
		"tochas_com_sombra": 4,  # no máximo tantas tochas com sombra (as mais perto; ver SombrasTochas)
		"atlas_sombras": 2048,
		"resolucao_olho": 256,
		"estimar_fraca": true,
		"meta": {"desenhos": 800, "triangulos": 500000, "vram_mb": 1024, "quadro_ms": 33.3},
	},
	"alto": {
		"aparelho": "PC com placa boa",
		"msaa": Viewport.MSAA_4X,
		"ssao": true,
		"sombra_sol": true,
		"divisoes_sol": 4,
		"sombra_tochas": true,
		"luz_pintada": false,
		"textura_cor": "_cor.jpg",
		"normal": true,
		"modelo_baixo": false,
		"faixas_telhado": 12,
		"passos_curva": 24,
		"passo_terreno": 1,
		"regiao_lotes": 16.0,
		"espalhados_m": 70.0,
		"luz_longe_m": 90.0,
		"sombra_luz_longe_m": 45.0,
		"tochas_com_sombra": 12,
		"atlas_sombras": 4096,
		"resolucao_olho": 384,
		"estimar_fraca": false,
		"meta": {"desenhos": 2000, "triangulos": 2000000, "vram_mb": 2048, "quadro_ms": 16.7},
	},
}

## Nomes das medidas, na ordem em que o painel mostra.
const MEDIDAS := ["desenhos", "triangulos", "vram_mb", "quadro_ms"]
const NOMES := {"desenhos": "desenhos", "triangulos": "triângulos", "vram_mb": "VRAM (MB)", "quadro_ms": "quadro (ms)"}


## Os ajustes de um nível (nível desconhecido vale "medio").
static func de(nivel: String) -> Dictionary:
	return NIVEIS.get(nivel, NIVEIS["medio"])


## O que passou da meta do nível: [{medida, valor, meta}], vazio se está tudo dentro.
## medidas: {desenhos, triangulos, vram_mb, quadro_ms}; a que faltar não é conferida.
static func estouros(nivel: String, medidas: Dictionary) -> Array:
	var meta: Dictionary = de(nivel).meta
	var saida: Array = []
	for m: String in MEDIDAS:
		if medidas.has(m) and float(medidas[m]) > float(meta[m]):
			saida.append({"medida": m, "valor": float(medidas[m]), "meta": float(meta[m])})
	return saida


## Quanto da meta já foi usado (0 a 1 ou mais): a maior fração entre as medidas.
static func uso(nivel: String, medidas: Dictionary) -> float:
	var meta: Dictionary = de(nivel).meta
	var maior := 0.0
	for m: String in MEDIDAS:
		if medidas.has(m):
			maior = maxf(maior, float(medidas[m]) / float(meta[m]))
	return maior
