class_name Sala
extends Node
## Rede mínima: uma cópia do app hospeda (mestre), as outras entram (jogadores). Só transporta mensagens.
## Entrada: dicionários de dados puros (lotes de operações, mudanças de estado). Saída: sinal "recebeu" do outro lado.
## Não sabe o que é parede ou token: quem aplica é o EditorCena. O mestre repassa o que um jogador manda aos outros.
##
## Linha de comando (Godot: Depurar > Personalizar instâncias): `-- --hospedar` ou `-- --entrar 127.0.0.1`.

signal conectou  ## hospedou ou entrou
signal entrou(id: int)  ## (mestre) um jogador chegou
signal saiu(id: int)
signal caiu  ## (jogador) perdeu o mestre ou não conseguiu entrar
signal recebeu(msg: Dictionary, de: int)

const PORTA := 24680

var mp: SceneMultiplayer
var papel := ""  ## "", "mestre" ou "jogador"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--hospedar")
	if i >= 0:
		hospedar.call_deferred()
	i = args.find("--entrar")
	if i >= 0:
		entrar.call_deferred(args[i + 1] if args.size() > i + 1 else "127.0.0.1")


func hospedar(porta := PORTA) -> Error:
	sair()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(porta, 16)
	if err != OK:
		return err
	_ligar(p)
	papel = "mestre"
	conectou.emit()
	return OK


func entrar(ip := "127.0.0.1", porta := PORTA) -> Error:
	sair()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(ip, porta)
	if err != OK:
		return err
	_ligar(p)
	papel = "jogador"
	return OK


func sair() -> void:
	if mp and mp.multiplayer_peer:
		mp.multiplayer_peer.close()
	mp = null
	papel = ""


func conectado() -> bool:
	return mp != null and mp.multiplayer_peer != null and mp.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func pares() -> PackedInt32Array:
	return mp.get_peers() if mp else PackedInt32Array()


## Manda a mensagem. Mestre: para = 0 manda a todos. Jogador: vai ao mestre, que repassa aos outros.
func enviar(msg: Dictionary, para := 0) -> void:
	if not conectado():
		return
	var bytes := var_to_bytes(msg)
	if papel == "jogador":
		mp.send_bytes(bytes, 1)
	else:
		mp.send_bytes(bytes, para)


## Roda a rede agora (os testes chamam; no jogo é cada quadro).
func girar() -> void:
	if mp and mp.multiplayer_peer:
		mp.poll()


func _process(_d: float) -> void:
	girar()


func _ligar(p: ENetMultiplayerPeer) -> void:
	mp = SceneMultiplayer.new()
	if is_inside_tree():
		mp.root_path = get_path()  # a SceneMultiplayer exige uma raiz, mesmo usando só send_bytes
	mp.multiplayer_peer = p
	mp.peer_packet.connect(_ao_chegar)
	mp.peer_connected.connect(func(id: int) -> void: if papel == "mestre": entrou.emit(id))
	mp.peer_disconnected.connect(func(id: int) -> void: saiu.emit(id))
	mp.connected_to_server.connect(func() -> void: conectou.emit())
	mp.connection_failed.connect(func() -> void: papel = ""; caiu.emit())
	mp.server_disconnected.connect(func() -> void: papel = ""; caiu.emit())


func _ao_chegar(de: int, pacote: PackedByteArray) -> void:
	var msg = bytes_to_var(pacote)  # sem objetos: só dados
	if typeof(msg) != TYPE_DICTIONARY:
		return
	if papel == "mestre":
		for outro in mp.get_peers():
			if outro != de:
				mp.send_bytes(pacote, outro)
	recebeu.emit(msg, de)
