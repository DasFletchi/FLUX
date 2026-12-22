extends Node3D

var enet_peer = ENetMultiplayerPeer.new()
@export var player_scene : PackedScene
@export var simulation_distance: int = 250 #lowk i should make that to a savefile


@onready var host: Button = $CanvasLayer/VBoxContainer/HOST
@onready var join: Button = $CanvasLayer/VBoxContainer/JOIN
@onready var canvas_layer: CanvasLayer = $CanvasLayer
@onready var join_line_edit: LineEdit = $CanvasLayer/VBoxContainer/JoinLineEdit
@onready var multi_mesh_manager: Node3D = $MultiMeshManager

const NORAY_HOST = "tomfol.io"
const NORAY_PORT = 8890 #I cant just imageine a random fucking code right here because the noray server only listens to that port.

var loose_block = preload("res://scenes/loose_block.tscn")

# at runtime:
var bi: BlockInteractor:
	get: return find_child("Interactor", true, false)


var block_materials_in_int = {
	1: preload("res://scenes/blocks/materials/grass.tres"),
	2: preload("res://scenes/blocks/materials/dirt.tres"),
	3: preload("res://scenes/blocks/materials/stone.tres"),
	4: preload("res://scenes/blocks/materials/sandstone.tres"),
	5: preload("res://scenes/blocks/materials/loam.tres"),
	6: preload("res://scenes/blocks/materials/oak.tres"),
	7: preload("res://scenes/blocks/materials/black.tres"),
	8: preload("res://scenes/blocks/materials/tnt.tres"),
	9: preload("res://scenes/blocks/materials/hbomb.tres"),
	10: preload("res://scenes/blocks/materials/scorch.tres"),
}

# load = erst available machen wenn es gebraucht wird (caused kleine stutter aber bei etwas was man nur alle 40 minuten braucht egal)
# preload = lädt die ganze sache bei Spielstart in den RAM



func _ready() -> void:
	multiplayer.connected_to_server.connect(func(): print("[NET CLIENT] Connected to server! My peer ID: ", multiplayer.get_unique_id()))
	multiplayer.connection_failed.connect(func(): print("[NET CLIENT ERROR] Connection to server failed!"))
	multiplayer.server_disconnected.connect(func(): print("[NET CLIENT] Server disconnected!"))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(func(id): print("[NET EVENT] Peer disconnected with ID: ", id))


func _on_host_pressed() -> void:
	var errConnectNorayRelayServer = await Noray.connect_to_host(NORAY_HOST, NORAY_PORT)
	print("[WORLD] Noray.connect_to_host(NORAY_HOST, NORAY_PORT) result: ", errConnectNorayRelayServer, " (0 = OK)")
	print("[WORLD] HOST button pressed.")
	var errNorayRegisterHost = Noray.register_host()
	print("[WORLD] Registering Noray host")
	print("[WORLD] Noray.register_host() result: ", errNorayRegisterHost, " (0 = OK)")
	await Noray.on_pid
	print("[WORLD] MY OID: ", Noray.oid)
	await Noray.register_remote()
	print("[WORLD] My own port: ", Noray.local_port)
	var err = enet_peer.create_server(Noray.local_port)
	print("[WORLD] create_server result: ", err, " (0 = OK)")
	multiplayer.multiplayer_peer = enet_peer
	Noray.on_connect_nat.connect(nat_connect)
	Noray.on_connect_relay.connect(relay_connect)
	canvas_layer.hide()
	print("[WORLD] Spawning host with add_player(1)... My unique ID: ", multiplayer.get_unique_id())
	add_player(1)

func _on_join_pressed() -> void:
	print("[WORLD] JOIN button pressed.")
	await Noray.connect_to_host(NORAY_HOST, NORAY_PORT)
	print("[WORLD] Connecting to Noray Server.")
	join.hide()
	join_line_edit.show()
	var host_oid = join_line_edit.text
	if host_oid.is_empty():
		push_error("[WORLD] Insert OID code please")
		return
	var err = Noray.register_host()
	print("Noray Registering host ERROR CODE: ", err)

	await Noray.on_pid
	await Noray.register_remote()
	Noray.on_connect_nat.connect(join_game)
	print("trying to join game over nat")
	Noray.on_connect_relay.connect(join_game)
	print("trying to join game over relay")
	Noray.connect_nat(host_oid)
	canvas_layer.hide()


func add_player(id = 1):
	print("[WORLD] add_player called with id: ", id)
	var player = player_scene.instantiate() #instanciating this will only add it to the RAM, no place it in the game world.
	player.name =  str(id) #I think we can change that name with something the use rcan come up with its own mind, it just needs to be a a unique name per session
	print("[WORLD] Instantiated player with node name: '", player.name, "'. Adding child deferred...")
	call_deferred("add_child", player) #call deferred just means "call this when youre finished with your current task"


func kick_player(id):
	print("[WORLD] kick_player called for id: ", id)
	rpc("_kick_player", id)

@rpc("any_peer", "call_local")
func _kick_player(id):
	print("[WORLD] _kick_player called for id: ", id)
	if has_node(str(id)):
		get_node(str(id)).queue_free()
	else:
		print("[WORLD ERROR] Node '", str(id), "' not found to remove!")


func exit_game(id):
	multiplayer.peer_disconnected.connect(_kick_player)
	kick_player(id)


func _on_peer_connected(id):
	if not multiplayer.is_server():
		return
	print("New player joined! Network ID: ", id)
	add_player(id)

func nat_connect(address: String, port: int) -> void:
	await PacketHandshake.over_enet_peer(enet_peer, address, port)
	print("[MultiplayerManager] NAT connection from: ", address, ":", port)

func relay_connect(address: String, port: int) -> void:
	await PacketHandshake.over_enet_peer(enet_peer, address, port)
	print("[MultiplayerManager] Relay connection from: ", address, ":", port)


func join_game(address: String, port: int) -> void:
	enet_peer.create_client(address, port, 0, 0, 0, Noray.local_port) #we need the zeros just because 0 means unlimited
	multiplayer.multiplayer_peer = enet_peer #we cant do this before hand because godot only takes stuff that arent husks


func spawn_loose_block(position: Vector3):
	var terrain = $VoxelTerrain as VoxelTerrain
	var voxel_tool = terrain.get_voxel_tool()

	var block_id: int = voxel_tool.get_voxel(position) #get the block id at the position we want to spawn the loose block at

	if block_id == 0 or block_id == 7:
		print("[WORLD ERROR] No block found at position: ", position, ". Cannot spawn loose block.")
		return
	bi.delete_block(position)
	var block = loose_block.instantiate()
	add_child(block)

	# we could just hardcode it but this way its tuffer fr:
	var block_middle_local = Vector3(position) + Vector3(0.5, 0.5, 0.5)
	block.global_position = terrain.to_global(block_middle_local) #converting it to the real position

	if block_materials_in_int.has(block_id):
		block.set_material(block_materials_in_int[block_id])

	#block.linear_velocity = Vector3(0, 2.5, 0)
	print("[WORLD] Loose block spawned at: ", block.global_position, " with block ID: ", block_id)


func loose_block2(position):
	# for the new approach we'll be using the PhysicsServer3D and MultimeshInstances3D to see our blocks, wich will be way more performant than our current v1
	var terrain = $VoxelTerrain as VoxelTerrain
	var voxel_tool = terrain.get_voxel_tool()
	var voxel_pos := Vector3i(position)

	var block_id: int = voxel_tool.get_voxel(voxel_pos)

	if block_id == 0 or block_id == 7 or voxel_pos.y <= -160:
		print("[WORLD ERROR] No block found at position: ", position, ". Cannot spawn loose block.")
		return
	voxel_tool.set_voxel(voxel_pos, 0)
	var block_middle_local = Vector3(voxel_pos) + Vector3(0.5, 0.5, 0.5)
	var spawn_pos = terrain.to_global(block_middle_local)
	multi_mesh_manager.spb(block_id, spawn_pos)
	for peer_id in multiplayer.get_peers():
		var player = get_node_or_null(str(peer_id))
		if player and player.global_position.distance_to(spawn_pos) <= simulation_distance:
			multi_mesh_manager.spb.rpc_id(peer_id, block_id, spawn_pos) #die beiden vars für spb müssen sich ahinten anstellen

func change_block_forwarder(pos: Vector3i, block_id: int):
	if not multiplayer.is_server() or bi == null:
		return
	var terrain = $VoxelTerrain as VoxelTerrain
	var voxel_tool = terrain.get_voxel_tool()
	if pos.y <= -160 or block_id <= 0 or block_id == 7:
		return
	if voxel_tool.get_voxel(pos) != 0:
		return
	bi.change_block(pos, block_id)
