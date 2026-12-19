extends Node
## Mesmos testes do rodar_testes.gd, mas como cena (para rodar pelo editor, com placa de vídeo):
## abre testes/rodar_testes.tscn com F6 ou pelo godot-ai; o resultado sai no Output e o jogo fecha sozinho.
## Filtro opcional: a propriedade "filtro" do nó.

@export var filtro := ""


func _ready() -> void:
	await get_tree().process_frame
	var arquivos: Array[String] = []
	for f in DirAccess.get_files_at("res://testes/unidade/"):
		if f.begins_with("teste_") and f.ends_with(".gd") and (filtro == "" or f.contains(filtro)):
			arquivos.append(f)
	arquivos.sort()
	var casos := 0
	var conf := 0
	var todas: Array[String] = []
	var t0 := Time.get_ticks_msec()
	for f in arquivos:
		var script: GDScript = load("res://testes/unidade/" + f)
		if script == null or not script.can_instantiate():
			todas.append("%s: o arquivo de teste não compila" % f)
			continue
		var t: TesteBase = script.new()
		t.arvore = get_tree()
		var tf := Time.get_ticks_msec()
		for m in script.get_script_method_list():
			var nome: String = m.name
			if not nome.begins_with("teste_"):
				continue
			t._caso = "%s › %s" % [f.get_basename(), nome]
			var antes := t.falhas.size()
			await t.call(nome)
			casos += 1
			if t.falhas.size() != antes:
				print("  FALHA ", t._caso)
		print("  %s: %d ms" % [f.get_basename(), Time.get_ticks_msec() - tf])
		conf += t.conferencias
		todas.append_array(t.falhas)
	for f in todas:
		print("FALHA: ", f)
	print("RESULTADO: %d arquivos, %d casos, %d conferências, %d falhas (%d ms)" % [arquivos.size(), casos, conf, todas.size(), Time.get_ticks_msec() - t0])
	get_tree().quit(0 if todas.is_empty() else 1)
