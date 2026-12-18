# Mesa 3D (Atlas3D)

Mesa virtual 3D em Godot 4.8 (GDScript, renderizador Compatibility) para jogar RPG com cenário 3D e
personagens em pé sobre tokens (2.5D). Arquitetura: documento "Mesa 3D — arquitetura geral do construtor de mundo".

## Rodar

- Interface: barra de cima (Mapa, desfazer, espaços Construir/Terreno/Grupos/Jogar, Vista, Rede, ?), ferramentas à esquerda,
  propriedades à direita (só as seções do modo), status embaixo. Vista > Escala aumenta/diminui a interface.

- Editor de paredes (Etapa 2): abrir `res://cenas/editor_paredes.tscn` e apertar F6.
  P parede, R sala, V mover canto, X apagar; Shift = ângulo de 15°, Alt = sem encaixe, G mostra a grade;
  Ctrl+Z / Ctrl+Y desfazem e refazem, Ctrl+S grava em `mapas/editor_paredes.json`, Ctrl+O abre outro mapa (janela de arquivos; menu "Mapa" na barra de cima), Ctrl+Shift+S salva com outro nome.
  Mapa > Limpar mapa tira tudo para começar do zero (Ctrl+Z desfaz; o arquivo só muda ao gravar).
  Botão direito gira a câmera; clique direito sem arrastar (ou Esc) termina a linha de paredes.
  Etapa 3: O porta, J janela, B vão (clique na parede; arraste uma que já existe; Delete apaga).
  T Jogar: N põe um token na casa do mouse, clique no token escolhe, clique numa casa anda (mostra o caminho
  e quantas casas custa), clique na porta abre e fecha. Abrir porta e andar não entram no Desfazer nem no arquivo.
  Porta, janela e vão: clique sem arrastar escolhe; o painel muda modelo (simples, dupla, portão, janela alta),
  largura, altura, peitoril e folhas.
  Etapa 4: no modo Jogar, escolher um token mostra só o que ele vê (névoa; o explorado fica apagado), como no
  Foundry; Esc solta e o mestre volta a ver tudo. F liga ou desliga essa troca automática. L põe uma tocha. No nível baixo a luz das tochas é pintada e não passa parede.
  Etapa 5 (andares): no painel, "+ Andar" cria um andar em cima com as paredes de fora do de baixo; Subir/Descer
  (PageUp/PageDown) trocam o andar ativo e escondem os de cima (corte). Linhas azuis = paredes do andar de baixo.
  K Sem piso: clique num cômodo tira o piso (mezanino, pé-direito duplo) e outro clique põe de volta.
  I Pilar: clique põe, arraste move, Delete (ou X) apaga; forma e tamanho no painel. Tipo "Guarda-corpo" na
  parede = parede baixa de varanda e mezanino (1 m; barra o movimento, não a visão). Pé-direito no painel
  (os andares de cima sobem junto). Sobrado de exemplo: `mapas/sobrado_teste.json`
  (refazer: `godot --headless --path . -s res://ferramentas/gerar_sobrado.gd`).
  H Escada: no painel escolha Em linha, Caracol ou De mão. Em linha: clique no pé, em cada curva (L, U) e de
  novo no último ponto (ou Enter). Caracol: clique no centro e depois no tamanho/começo. A escada sobe até o
  andar de cima e abre o buraco no piso dele; Delete (ou X) apaga. No Jogar, o token sobe e desce escadas
  sozinho pelo caminho e a vista acompanha o andar dele; cada andar guarda a sua névoa.
  Corte por casa: com o token escolhido no Jogar, só a casa onde ele está é cortada na altura dele; de fora,
  ele vê a casa inteira (todos os andares). O andar escondido pelo corte continua fazendo sombra (o sol não
  entra no térreo pela laje de cima). A linha de visão entre andares é em 3D (Visao.ve_entre): quem está na
  varanda vê e ataca quem está no pátio, mas a laje barra quem está embaixo dela.
  Recorte (como no The Sims): toda parede virada para a câmera com cômodo atrás fica um toco de 0,6 m, de
  ponta a ponta; a parede do fundo fica de pé. Vale para o mestre (no andar ativo) e para quem joga, em
  qualquer zoom, e muda ao girar a câmera. Casa com o telhado à vista (vista de fora) fica inteira. Pilares,
  escadas, pisos e telhados não são cortados; porta de parede cortada fica da altura do toco. C liga e
  desliga. Código: sistemas/mapa/recorte_paredes.gd + material_mesa.gdshader (a sombra não muda).
  Escada: o token anda degrau por degrau (cada casa da escada é um passo, na altura do degrau) e pode parar
  no meio. Clique num degrau para ir só até ele. Escada que termina numa parede sai pelo lado.
  Telhado (Etapa 5, parte 3): no painel, Telhado > Automático lê a planta e põe o telhado (L, T, U, cruz e
  pátio viram alas que se cruzam; a parte de um andar que não tem andar em cima ganha telhado na altura
  dele; varanda com guarda-corpo fica sem). "Ver tudo" (U) mostra as casas inteiras com o telhado; olhando
  um andar ou com o token dentro, o telhado some (e continua fazendo sombra). Cada ala tem tipo (quatro,
  duas, meia, plano, cone, cupula, mansarda, abobada), inclinação, beiral, perfil e altura máxima na
  receita (construcao.telhados). Vitrine:
  `godot --headless --path . -s res://ferramentas/gerar_telhados.gd` grava mapas/telhados_teste.json.
  Textura de telha: assets/terceiros/texturas/telhado_telhas_* (fora do git).
- O telhado é o último andar: Subir (PageUp) no andar mais alto vai para o "Telhado" (a casa aparece inteira,
  com ele, e o modo passa para Telhado); Descer volta. No modo Jogar, o token que sobe no telhado leva a
  vista para lá.
- Telhado à mão (Etapa 5, parte 4), modo Telhado (Y). Clique numa ala escolhe (o
  painel muda tipo, perfil, inclinação, beiral, base, altura máxima e material Telha/Vidro); com ela
  escolhida, clique perto de um lado troca água/oitão. Arrastar no chão do andar ativo cria uma ala em cima
  dele (telhado num andar do meio, com outro andar subindo ao lado). D: pátio descoberto. Delete tira a ala
  (ou a chaminé debaixo do mouse). Detalhes: + Água-furtada (clique num lado), + Lanternim (faixa de vidro
  embaixo), + Chaminé (clique no telhado; barra quem anda em cima).
- Telhado é andar: no modo Jogar, o mouse em cima do telhado à vista leva o token para lá (até 50° de
  inclinação; passa do terraço/varanda para o telhado rente e volta; escada de mão pode chegar nele).
- Névoa entre andares: quem está num andar vê o outro pelo vão (escada, mezanino, janela para fora); o
  shader escolhe a camada pela altura do pixel (até 3 andares além do token). Em cima do telhado, o próprio
  telhado tapa a casa embaixo.
- Rede (prova): no botão Rede da barra de cima, uma cópia aperta Hospedar e a outra Entrar (127.0.0.1). No Godot: Depurar >
  Personalizar instâncias de execução, 2 instâncias, argumentos `--hospedar` numa e `--entrar 127.0.0.1` na outra.
  Sem tela: `godot --headless --path . -s res://ferramentas/prova_rede.gd -- mestre` (e `-- jogador` em outro terminal).
- Sala de teste: abrir `res://cenas/prova1_sala.tscn` e apertar F6. Teclas 1, 2, 3 trocam o nível de qualidade
  (o 3 liga MSAA e oclusão de ambiente SSAO).
- Desempenho: F12 (ou o botão da barra de cima) troca escondido/resumo/completo; o painel mostra o tempo do quadro em ms (CPU e GPU), desenhos, triângulos e VRAM, e a
  meta do nível (`sistemas/mapa/qualidade.gd`): verde dentro, amarelo perto, vermelho com o que passou.
  O nível baixo é o do celular e do notebook de 4 GB (meta de 300 desenhos e 33 ms). Num PC bom o FPS bate no
  teto da tela; olhe os ms e os desenhos. Mapa grande de teste: `godot --path . -s res://ferramentas/medir_desenhos.gd -- 9 8 16`
  (salas em x, salas em z, tochas; imprime uma linha por nível).
- Testes (sem tela): `godot --headless --path . -s res://testes/rodar_testes.gd`
  (só um arquivo: acrescente `-- comandos`). Sai com código 0 quando tudo passa.
- Converter receita antiga: `godot --headless --path . -s res://ferramentas/migrar_receita.gd -- entrada.json [saida.json]`
- Print de uma cena (precisa de tela): `godot --path . -s res://ferramentas/foto_cena.gd -- res://cenas/prova1_sala.tscn alto foto.png`
- Print do editor desenhando uma casa com mouse simulado: `godot --path . -s res://ferramentas/foto_editor.gd -- baixo foto.png`
- Print da Etapa 3 (portas, janelas, token e caminho): `godot --path . -s res://ferramentas/foto_mesa.gd -- medio foto.png`
- Print da Etapa 4 (névoa ou mestre): `godot --path . -s res://ferramentas/foto_visao.gd -- baixo foto.png token`
- Print da Etapa 5 (sobrado por fora, térreo cortado, andar de cima, varanda): `godot --path . -s res://ferramentas/foto_andares.gd -- medio /tmp/andares`
- Print dos telhados (vitrine e sobrado): `godot --path . -s res://ferramentas/foto_telhado.gd -- medio /tmp/telhado`
- Print do recorte e do corte por casa: `godot --path . -s res://ferramentas/foto_recorte.gd -- medio /tmp/recorte`
- Print do recorte visto pelo mestre (dois lados da casa): `godot --path . -s res://ferramentas/foto_recorte_sims.gd -- medio /tmp/sims`

## Pastas

| Pasta | O que tem |
| --- | --- |
| `nucleo/receita` | Formato da receita (v2, em metros), texto estável, validação, ids, migração da v1 |
| `nucleo/comandos` | Operações em dados puros e o histórico com desfazer e refazer |
| `nucleo/geometria` | Geometria 2D da planta (porte do `vetor.js` do Atlas), faces de cômodos e emendas das paredes |
| `nucleo/estruturas` | Planta lógica de um andar, edição de paredes, andares, escadas e telhado, casas (`Construcoes`) e encaixe |
| `nucleo/terreno` | Terreno (alturas, camadas de pintura, água, furos) e a edição dele (pincéis, geradores) |
| `nucleo/grade` | Grade do jogo: 1 m, 1,5 m ou personalizada; casas ↔ metros, encaixe, distância |
| `nucleo/consulta` | O que barra movimento, visão e luz; caminho do token na grade; polígono de visão; luz lógica |
| `nucleo/jogo` | Estado da partida (portas abertas, tokens) e névoa (visível, explorado, luz pintada) |
| `sistemas/visao` | Camada de visão: névoa de guerra e luz pintada num quadro de tela (um desenho só) |
| `sistemas/rede` | Sala de rede (ENet): mestre hospeda, jogadores entram; só transporta lotes e estado |
| `mundo/estruturas` | Construção da receita → malha 3D: `MalhaEstrutura` (paredes, pisos, escadas, aberturas), `MalhaTelhado`, `PacoteMalha` (junta por pedaço e material + peças básicas) |
| `mundo/terreno` | Malha do terreno por pedaço, shader de camadas, `MontagemTerreno` (nós do terreno, água, fundações), `Fundacao` |
| `sistemas/mapa` | `ConstrutorMapa` (receita → cena, cortes, tokens, portas), qualidade, recorte das paredes |
| `sistemas/camera` | Câmera da mesa e `RaioTela` (onde o mouse corta uma altura) |
| `sistemas/editor` | Modo de construção: `EditorCena` (modos, histórico, arquivo, casa e andar ativos), uma ferramenta por modo, grade visível |
| `sistemas/editor/painel` | Painel do construtor em seções (`SecaoCasa`, `SecaoTelhado`, `SecaoParede`, `SecaoPecas`) e `UI` (peças de interface comuns) |
| `mapas/` | Receitas (`sala_teste.json` é a sala da Prova 1; `casa_teste.json` é a casa da Etapa 2) |
| `testes/` | Executor e testes; `testes/dados/` tem a v1 original e os resultados do Atlas para comparar |
| `ferramentas/` | Scripts de linha de comando |

## Regras do código

- A receita é a única fonte da verdade. Ninguém mexe nos nós 3D para mudar o mapa: monta-se um lote de
  `Operacoes` e passa-se ao `Historico`, que aplica, guarda o desfazer e avisa pelo sinal `mudou`.
- Cada módulo diz no topo do arquivo a entrada, a saída e o que nunca faz.
- Conta que aparece em dois lugares vira função num lugar só. Já existem, use em vez de refazer:
  - posição de casa: `Construcoes.xf` (planta), `Construcoes.xf3d` (3D), `Construcoes.base`, `Construcoes.cota_mundo`;
  - mouse: `RaioTela.no_plano` / `no_plano_2d`;
  - malha: `PacoteMalha` (`tri`, `parede`, `tampa`, `bloco`, `faixa`, `caixa_em_pe`);
  - interface: `UI` (`caixa`, `linha`, `botao`, `numero`, `escolha`, `escolher`, `marca`).
- Painel nunca calcula: lê do editor/ferramenta e chama uma função deles. Seção nova = um `SecaoPainel` novo.
- Arquivo passando de ~700 linhas é sinal de dois assuntos juntos: separar por assunto, não por tamanho.
- `assets/terceiros/` (Megascans, freestylized) e `addons/` (plugin godot-ai) não vão para o repositório.
