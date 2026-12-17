extends SceneTree
## Roda todos os testes sem tela:
##   godot --headless --path . -s res://testes/rodar_testes.gd
## Sai com código 0 se tudo passou e 1 se algo falhou. Filtro opcional: -- nome_do_arquivo

const PASTA := "res://testes/unidade/"


func _initialize() -> void:
	await process_frame  # a raiz só entra na árvore depois do primeiro quadro
	var filtro := ""
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		filtro = args[0]
	var arquivos: Array[String] = []
	for f in DirAccess.get_files_at(PASTA):
		if f.begins_with("teste_") and f.ends_with(".gd") and (filtro == "" or f.contains(filtro)):
			arquivos.append(f)
	arquivos.sort()
	var total_casos := 0
	var total_conf := 0
	var todas: Array[String] = []
	var t0 := Time.get_ticks_msec()
	for f in arquivos:
		var script: GDScript = load(PASTA + f)
		if script == null or not script.can_instantiate():
			todas.append("%s: o arquivo de teste não compila" % f)
			print("  FALHA %s (não compila)" % f)
			continue
		var t: TesteBase = script.new()
		t.arvore = self
		var casos := 0
		for m in script.get_script_method_list():
			var nome: String = m.name
			if not nome.begins_with("teste_"):
				continue
			t._caso = "%s › %s" % [f.get_basename(), nome]
			var antes := t.falhas.size()
			await t.call(nome)
			casos += 1
			print(("  ok    " if t.falhas.size() == antes else "  FALHA ") + t._caso)
		total_casos += casos
		total_conf += t.conferencias
		todas.append_array(t.falhas)
	print("")
	for f in todas:
		print("FALHA: ", f)
	print("%d arquivos, %d casos, %d conferências, %d falhas (%d ms)" % [arquivos.size(), total_casos, total_conf, todas.size(), Time.get_ticks_msec() - t0])
	quit(0 if todas.is_empty() else 1)
