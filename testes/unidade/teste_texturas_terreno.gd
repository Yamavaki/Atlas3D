extends TesteBase
## Etapa 8 M3: texturas das camadas do terreno (textura padrão do material, tamanho, giro, fatias únicas).


func teste_textura_padrao_e_escolhida() -> void:
	igual(TexturasTerreno.base_da_camada({"material": "grama"}), TexturasTerreno.PASTA + "chao_grama", "grama usa a textura de grama")
	igual(TexturasTerreno.base_da_camada({"material": "pedra"}), "", "pedra sem textura")
	igual(TexturasTerreno.base_da_camada({"material": "grama", "textura": ""}), "", "textura vazia = sem textura")
	igual(TexturasTerreno.base_da_camada({"material": "grama", "textura": "res://x/y"}), "res://x/y", "textura escolhida")
	perto(TexturasTerreno.metros({}), TexturasTerreno.METROS_PADRAO, 1e-6, "tamanho padrão")
	perto(TexturasTerreno.metros({"metros": 0.01}), 0.25, 1e-6, "tamanho mínimo")


func teste_fatias_repetidas_uma_vez() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://mundo/terreno/terreno.gdshader")
	var cam: Array = [{"id": "a", "material": "grama"}, {"id": "b", "material": "terra", "metros": 2.0, "giro": 45.0},
		{"id": "c", "material": "grama"}, {"id": "d", "material": "pedra"}]
	TexturasTerreno.aplicar(m, cam, 256)
	var arr: Texture2DArray = m.get_shader_parameter("texturas")
	verdade(arr != null, "fez o array")
	igual(arr.get_layers(), 2, "grama e terra, uma fatia cada")
	igual(arr.get_width(), 256, "lado pedido")
	verdade(arr.has_mipmaps(), "com mipmaps")
	var ind: PackedInt32Array = m.get_shader_parameter("tex_indice")
	igual([ind[0], ind[1], ind[2], ind[3]], [0, 1, 0, -1], "índices das camadas")
	perto(float((m.get_shader_parameter("tex_escala") as PackedFloat32Array)[1]), 0.5, 1e-6, "1/metros")
	var luz: PackedFloat32Array = m.get_shader_parameter("tex_luz")
	verdade(luz[0] > 0.2 and luz[0] < 0.8, "luz média da grama")
	cam[1].metros = 8.0
	TexturasTerreno.aplicar(m, cam, 256)
	verdade(m.get_shader_parameter("texturas") == arr, "mesmo conjunto: não refaz o array")
	cam[3].textura = TexturasTerreno.PASTA + "tijolos"
	TexturasTerreno.aplicar(m, cam, 256)
	igual((m.get_shader_parameter("texturas") as Texture2DArray).get_layers(), 3, "textura nova: fatia nova")
