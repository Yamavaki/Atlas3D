extends TesteBase
## Importação de modelos (Etapa 8, A6): um .glb de fora vira asset do catálogo (base no chão, meio no
## centro, cm viram m, partes pelos materiais, modelo baixo quando pesado).

const GLB := "user://teste_importar/caixa_grande.glb"


func _glb(caminho: String, escala: float, segmentos: int) -> void:
	var raiz := Node3D.new()
	raiz.name = "Raiz"
	var a := MeshInstance3D.new()
	a.name = "Tampo"
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.1, 0.6) * escala
	var ma := StandardMaterial3D.new()
	ma.resource_name = "Madeira"
	ma.albedo_color = Color(0.6, 0.4, 0.2)
	bm.material = ma
	a.mesh = bm
	a.position = Vector3(3, 0.7, 2) * escala
	raiz.add_child(a)
	var b := MeshInstance3D.new()
	b.name = "Bola"
	var sm := SphereMesh.new()
	sm.radius = 0.2 * escala
	sm.height = 0.4 * escala
	sm.radial_segments = segmentos
	sm.rings = floori(segmentos / 2.0)
	var mb := StandardMaterial3D.new()
	mb.resource_name = "Metal"
	sm.material = mb
	b.mesh = sm
	b.position = Vector3(3, 0.2, 2) * escala
	raiz.add_child(b)
	a.owner = raiz
	b.owner = raiz
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(caminho.get_base_dir()))
	var doc := GLTFDocument.new()
	var estado := GLTFState.new()
	doc.append_from_scene(raiz, estado)
	doc.write_to_filesystem(estado, ProjectSettings.globalize_path(caminho))
	raiz.free()


func teste_importa_normaliza_e_cataloga() -> void:
	_glb(GLB, 100.0, 96)  # em centímetros, bola com muitos triângulos
	var r := ImportarAsset.importar(ProjectSettings.globalize_path(GLB), {"categoria": "moveis", "id": "teste_imp"})
	igual(r.get("erro", ""), "", "importou")
	igual(r.id, "teste_imp", "id pedido")
	verdade(r.avisos.any(func(x): return "centímetros" in x), "avisou dos centímetros")
	var e := Catalogo.padrao().de("teste_imp")
	igual(e.categoria, "moveis", "categoria")
	igual(e.partes, ["Madeira", "Metal"], "partes pelos materiais")
	var t: Array = e.tamanho
	perto(float(t[0]), 1.0, 0.02, "largura em metros")
	perto(float(t[1]), 0.75, 0.02, "altura em metros (bola no chão até o tampo)")
	var mod := BibliotecaAssets.modelo("teste_imp")
	verdade(not mod.is_empty(), "o modelo carrega")
	var cx: AABB = mod.caixa
	perto(cx.position.y, 0.0, 0.01, "base no chão")
	perto(cx.get_center().x, 0.0, 0.01, "meio no centro (x)")
	perto(cx.get_center().z, 0.0, 0.01, "meio no centro (z)")
	verdade(int(r.tris) > ImportarAsset.LIMITE_BAIXO, "bola pesada (%d)" % int(r.tris))
	var baixo := BibliotecaAssets.modelo("teste_imp", true)
	var tris_baixo := 0
	for p in baixo.pecas:
		var m: Mesh = p.malha
		for s in m.get_surface_count():
			tris_baixo += floori((m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3.0)
	verdade(tris_baixo > 0 and tris_baixo <= ImportarAsset.LIMITE_BAIXO * 1.5, "modelo baixo (%d)" % tris_baixo)
	igual(Catalogo.hitbox_tipo(e), "sobe", "hitbox automática pelo tamanho")
	# de novo com altura pedida: troca o mesmo id
	var r2 := ImportarAsset.importar(ProjectSettings.globalize_path(GLB), {"id": "teste_imp", "altura_m": 1.5})
	perto(float(Catalogo.padrao().de("teste_imp").tamanho[1]), 1.5, 0.02, "altura pedida")
	igual(r2.id, "teste_imp", "mesmo id")
	verdade(ImportarAsset.apagar("teste_imp"), "apagou")
	verdade(not Catalogo.padrao().itens.has("teste_imp"), "saiu do catálogo")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GLB))


func teste_botao_do_navegador() -> void:
	_glb(GLB, 1.0, 16)
	var cena: Node = load("res://cenas/editor_paredes.tscn").instantiate()
	var ed: EditorCena = cena.get_node("Editor")
	ed.arquivo = "res://mapas/sala_teste.json"
	arvore.root.add_child(cena)
	await arvore.process_frame
	ed.trocar_modo("objetos")
	var nav: NavegadorAssets = cena.find_children("*", "NavegadorAssets", true, false)[0]
	var feitos := nav.importar([ProjectSettings.globalize_path(GLB)])
	igual(feitos.size(), 1, "importou pelo navegador")
	var id := String(feitos[0])
	igual(ed.get_node("Objetos").asset_escolhido, id, "fica escolhido para colocar")
	verdade(Catalogo.padrao().itens.has(id), "no catálogo")
	verdade(ImportarAsset.apagar(id), "apagou")
	arvore.root.remove_child(cena)
	cena.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GLB))
