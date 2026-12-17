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
