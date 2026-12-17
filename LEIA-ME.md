# Mesa 3D (Atlas3D)

Mesa virtual 3D em Godot 4.8 (GDScript, renderizador Compatibility) para jogar RPG com cenário 3D e
personagens em pé sobre tokens (2.5D). Arquitetura: documento "Mesa 3D — arquitetura geral do construtor de mundo".

## Rodar

- Sala de teste: abrir `res://cenas/prova1_sala.tscn` e apertar F6. Teclas 1, 2, 3 trocam o nível de qualidade
  (o 3 liga MSAA e oclusão de ambiente SSAO).
- Testes (sem tela): `godot --headless --path . -s res://testes/rodar_testes.gd`
  (só um arquivo: acrescente `-- comandos`). Sai com código 0 quando tudo passa.
- Converter receita antiga: `godot --headless --path . -s res://ferramentas/migrar_receita.gd -- entrada.json [saida.json]`
- Print de uma cena (precisa de tela): `godot --path . -s res://ferramentas/foto_cena.gd -- res://cenas/prova1_sala.tscn alto foto.png`

## Pastas

| Pasta | O que tem |
| --- | --- |
| `nucleo/receita` | Formato da receita (v2, em metros), texto estável, validação, ids, migração da v1 |
| `nucleo/comandos` | Operações em dados puros e o histórico com desfazer e refazer |
| `nucleo/geometria` | Geometria 2D da planta (porte do `vetor.js` do Atlas) e faces de cômodos |
| `nucleo/grade` | Grade do jogo: 1 m, 1,5 m ou personalizada; casas ↔ metros, encaixe, distância |
| `mundo/estruturas` | Construção da receita → paredes, pilares e pisos em 3D |
| `sistemas/` | Construtor da cena, câmera, token em pé, tocha, painel de desempenho |
| `mapas/` | Receitas (`sala_teste.json` é a sala da Prova 1, já na v2) |
| `testes/` | Executor e testes; `testes/dados/` tem a v1 original e os resultados do Atlas para comparar |
| `ferramentas/` | Scripts de linha de comando |

## Regras do código

- A receita é a única fonte da verdade. Ninguém mexe nos nós 3D para mudar o mapa: monta-se um lote de
  `Operacoes` e passa-se ao `Historico`, que aplica, guarda o desfazer e avisa pelo sinal `mudou`.
- Cada módulo diz no topo do arquivo a entrada, a saída e o que nunca faz.
- `assets/terceiros/` (Megascans, freestylized) e `addons/` (plugin godot-ai) não vão para o repositório.
