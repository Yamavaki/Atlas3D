# Estruturas

`MalhaEstrutura.construir(construcao, materiais, pedaco_m, material_padrao)` → `{no, pecas}`
(`pecas` = superfícies = chamadas de desenho).

- Paredes: cada trecho vira o polígono das `Emendas` levantado até a altura (pé-direito do andar ou
  `altura_m` do trecho): topo, lado A (`material_a`), lado B (`material_b`) e tampa só nas pontas soltas.
  Parede longa é cortada ao longo do comprimento em pedaços de 3 casas.
- Pisos e tetos: o contorno de cada cômodo (pelo meio das paredes, para não haver fresta debaixo de porta),
  cortado nos pedaços do mapa; sobras finas na borda vão para o pedaço vizinho. O teto fica pronto e
  escondido até o corte de visão (Etapa 5).
- Tudo é juntado por pedaço e por material: uma MeshInstance3D por pedaço, uma superfície por material.
  Pedaço pequeno faz cada malha receber só as luzes perto dela (limite de luzes por malha no Compatibility).
- Mudar uma parede refaz só a construção dela (`ConstrutorMapa.atualizar(lote)`).

Ainda não: aberturas (Etapa 3), curvas e perfis como meia-parede e cerca (Etapa 6). Paredes de alturas
diferentes no mesmo nó deixam a ponta da mais alta sem tampa acima da mais baixa (resolver com os perfis).
