# Núcleo

Nada aqui cria nós do Godot nem desenha: são dados e contas, testados sem tela.

## Receita (`receita/`)

- `Receita.ler(caminho)` → `{dados, erros, avisos}`. Receitas v1 viram v2 na memória.
- `Receita.para_texto(dados)` / `Receita.gravar(caminho, dados)`: o mesmo dado sempre vira o mesmo texto
  (ordem de chaves fixa, números sem `.0`, listas curtas numa linha).
- `Receita.validar(dados)`: formato, versão, grade, ids únicos, trechos ligando nós que existem.
- Caminho: lista de passos; num dicionário o passo é a chave, numa lista é o `id` do item.
  Ex.: `["construcoes", "c1", "andares", "a0", "trechos", "t2"]`. `Receita.resolver(dados, caminho)`.
- Campos que o app não conhece são mantidos ao ler e gravar.

## Comandos (`comandos/`)

```gdscript
var h := Historico.new(receita)
h.mudou.connect(func(lote, sentido): print(Historico.alcance(lote)))
h.exec([Operacoes.muda(receita, ["objetos", "o1"], {"giro": 45})], "girar mesa")
h.exec([Operacoes.cria(["objetos"], {"id": Receita.novo_id(receita, "o"), "modelo": "...", "pos": [1, 0, 2]})], "pôr barril")
h.desfazer()
```

- Operações: `cria`, `apaga`, `muda` (null apaga o campo), `move`. Um lote é tudo ou nada.
- `exec(ops, nome, junta)`: ajustes seguidos com a mesma `junta` em menos de 0,9 s viram um passo (arrastar).
- Os lotes são dados puros: dá para gravar, mandar pela rede e aplicar em outra cópia.

## Geometria (`geometria/`)

`Vetor2D`: limpa, arredonda, fita, tampa, dist_seg, dist_poli, dentro, caixa, area, comprimento,
ponto_em, projeta, forma_pontos, simplifica, curva (Bézier). Pontos em metros, `Vector2(x, z)`.
União e recorte de polígonos: `Geometry2D` do Godot. `GrafoPlanar.faces(nos, ligacoes)` acha os cômodos.

Os testes comparam com o `vetor.js` do Atlas rodado no Node (`testes/dados/vetor_atlas.json`).
Diferença conhecida: arcos de exatamente 90° podem sair com um segmento a menos (32 bits contra 64 do JS).

## Grade (`grade/`)

`Grade.de_receita(dados)`: `casa_de`, `centro(casa, tamanho)`, `casas_ocupadas`, `encaixar`,
`encaixar_no_centro`, `distancia_casas` (diagonal "1" ou "1-2-1").

## Estruturas (`estruturas/`)

- `Planta.do_andar(andar)` → nós, trechos, emendas, faces e cômodos. Cômodo = face fechada do grafo,
  achada sozinha. Na receita, `comodos` guarda só o que o mestre mudou (piso, teto, tipo, nome), preso por
  um `ponto` de dentro; sem registro vale `piso_padrao` / `teto_padrao` do andar. Ilha de paredes dentro
  de um cômodo vira furo no piso dele.
- `EdicaoParedes`: `desenhar`, `desenhar_linha`, `sala`, `apagar`, `mover_no`, `mudar_trecho` devolvem
  `{ops, nome, andar}` para o `Historico` (nada é mudado na receita recebida). Parede nova parte as que
  cruza e reaproveita nós (canto, T, cruz); parede repetida não é criada; apagar dissolve o nó que ficou
  entre duas paredes iguais em linha; cômodo dividido herda piso, teto e tipo.
- `Encaixe.calcular(p, andar, grade, opc)`: nó perto > parede perto > grade (inteira, meia, quarto) > livre;
  com `angulo`, 15 em 15°.

## Emendas (`geometria/emendas.gd`)

`Emendas.calcular(nos, trechos)`: polígono de cada parede com as pontas cortadas no encontro (L, T, cruz,
ângulo qualquer, espessuras diferentes) e o miolo dos nós com três ou mais paredes. Sem sobreposição nem
fresta: os testes conferem que a soma das áreas é a área ocupada. Ângulo muito fechado (ponta maior que 8
espessuras) vira chanfro. Lado A da parede = à esquerda de quem anda de `de` para `para` (normal (-dz, dx)).

## Portas e janelas (`estruturas/edicao_paredes.gd`)

- Aberturas ficam no andar: `{id, tipo: porta|janela|vao, trecho, d, largura_m, altura_m, peitoril_m, estado_inicial}`.
  `d` é a distância do nó `de` até o meio da abertura. Parede partida ou apagada leva as aberturas junto.
- `EdicaoParedes.por_abertura`, `mover_abertura`, `apagar_abertura`; `lugar_da_abertura` diz onde cabe (-1 = não cabe).

## Consulta (`consulta/`)

- `Bloqueios.da_receita(dados, portas_abertas)`: segmentos no mundo com máscara `MOV`, `VISAO`, `LUZ`.
  Parede e porta fechada barram tudo; janela barra só o movimento; porta aberta e vão não barram.
  `o_que_barra(a, b, mascara, cota)` e `cruza(...)`. Índice espacial em baldes de 4 m (mapa grande fica rápido).
- `Caminho.achar(bloqueios, grade, de, para, tamanho, cota)`: A* nas 8 vizinhas; diagonal não espreme entre
  duas paredes; token grande confere todas as casas que ocupa. `Caminho.casas(grade, caminho)` segue a regra
  de diagonal da grade ("1" ou "1-2-1").
- `Superficies.de(bloqueios, grade)` (grade de superfícies, como no BG3): em cada casa, os chãos onde se fica
  em pé (terreno, piso, degrau, telhado) com altura, andar, dono e livre; `ligacoes(no)` com as 8 vizinhas e a
  escada; `regiao`/`ligados` (sem A*), `preparar` + `avancar(usec)` para percorrer aos poucos. Um nó é
  `Vector3i(x, y, índice do chão)`. As regras de passo (degrau, encosta, pulo para o telhado) moram aqui.
- `Caminho.achar_andares(...)`: A* sobre os chãos (`achar_chaos`); `Caminho.superficies(bl, grade)` guarda a
  grade de superfícies do último par.

## Jogo (`jogo/`)

- `EstadoMesa`: portas abertas e casa de cada token. Começa da receita (`estado_inicial`, `tokens_iniciais`) e
  acompanha a receita com `sincronizar`. Mudar o estado não mexe na receita nem no histórico.

## Visão, luz e névoa (Etapa 4)

- `Visao.poligono(bloqueios, origem, alcance, mascara, cota)`: até onde se vê (máscara `VISAO`) ou até onde a
  luz chega (máscara `LUZ`). Janela deixa ver e deixa a luz passar; porta fechada e parede não.
  `Visao.ve(bl, a, b)`, `Visao.dentro(poligono, p)`.
- `Luz.da_receita(dados)`, `Luz.em(bl, luzes, p)` (0..1, para a regra), `Luz.poligonos(bl, luzes)`.
- `Nevoa.cobrindo(caixa)`: grade de 0,25 m (no máximo 2048 × 2048). `ver(poligonos)` troca o visível e soma ao
  explorado; `pintar_luz(luzes, poligonos)` pinta a luz das tochas. Os bytes viram texturas na CamadaVisao.
- `Historico.externo(lote, sentido)`: aplica um lote que veio da rede sem entrar no Desfazer daqui.

## Formas modeladas (`formas/`, Etapa 8B)

- `Formas`: peças (caixa, cilindro, esfera, cone, prisma, extrusão, torno, varredura, grupo) com `op`
  somar/subtrair/cruzar em ordem; `param` (padrão do tipo), `xf_da_peca`/`xf_da_forma`, `hash_forma`
  (cache da malha; pos/giro/escala da forma ficam fora), `caixa`, `achar`/`caminho` (peças em grupos).
- `Perfil2D`: curvas Bézier com alças de entrada e saída separadas (`pontos`) e booleanas 2D
  (`poligonos`: união dos de fora menos os buracos).
- `EdicaoFormas`: criar, pôr/mudar/ordenar/duplicar/apagar peças, agrupar/desagrupar; devolve `{ops, nome}`.
- `OcupacaoFormas`: onde a forma barra o token e onde se pisa nela (amostra dentro/fora por colunas de 25 cm, sem CSG; qualquer thread; cache por hash, girar em y e mover não refazem). `barra` da forma: auto/sobe/barra/nada. Bloqueios._formas põe no mundo (OcupacaoFormas.preparar calcula as que faltam em todos os núcleos). No laço quente, só arrays empacotados: ler Dictionary/objeto por nome trava entre threads (medido).
- `SalvarForma` (sistemas/mapa): guarda a forma assada como asset do mestre (UV em metros, material do mapa vira Standard; pintura e decals não vão). Usa `ImportarAsset.gravar`.
- `PinturaFormas`: pintura em camadas (até 4) de uma forma: máscara 3D RGBA no espaço da forma (<= 64 voxels por lado, >= 5 cm), zstd + base64 na receita; pincel esférico; imagens para ImageTexture3D. O material_mesa (com_pintura) mistura as camadas.
- `Decals` (`assets/`): decals soltos (imagem do atlas, pos, normal, giro, tamanho, cor, preso_a forma, camada do andar); lugar no mundo e editar com desfazer. Desenho: LotesDecals (sistemas/mapa, MultiMesh por região, decal.gdshader); raio: RaioSuperficie (sistemas/editor).
- `Detalhes` (`assets/`): pincel de detalhes, decals aos milhares em blocos de 32 m (12 bytes cada: x/z cm, y cm, normal octaedro, quadro, giro, tamanho, camada da lista do bloco); recebe os pontos que o editor achou na superfície.
