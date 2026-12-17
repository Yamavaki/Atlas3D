# Estruturas

`MalhaEstrutura.construir(construcao, materiais, pedaco_m)` → `{no, pecas}`.
`MalhaEstrutura.planta(andar)` → nós, faces e contorno de cada cômodo (planta lógica, sem 3D).

Etapa 1: cada trecho de parede vira caixas retas cortadas em pedaços de 3 casas, com um pilar em cada nó
(fecha o canto sem duas paredes uma sobre a outra). O piso de cada cômodo é a face do grafo que contém o
`ponto` do cômodo, recuada meia espessura de parede. Emendas em ângulo, curvas e aberturas: Etapa 2.
