extends Node

const DIRECTIONS = [
	Vector3i.BACK,
	Vector3i.FORWARD,
	Vector3i.LEFT,
	Vector3i.RIGHT,
	Vector3i.UP,
	Vector3i.DOWN
]

const BEDROCK_BLOCK_ID: int = 7
const BEDROCK_Y: int = -160

var voxel_tool: VoxelTool
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity") #my gawd i dont wanna make that own physics per biome system lol


const BLOCKS: Dictionary = {
	1: { "name": "grass",     "max_support": 10,     "weight": 5 },   # 1 Block Überhang
	2: { "name": "dirt",      "max_support": 35,     "weight": 15 },  # 2 Blöcke Überhang
	3: { "name": "stone",     "max_support": 160,    "weight": 30 },  # 5 Blöcke Überhang (10-11 Brücke)
	4: { "name": "sandstone", "max_support": 110,    "weight": 25 },  # 4 Blöcke Überhang (8-9 Brücke)
	5: { "name": "loam",      "max_support": 50,     "weight": 15 },  # 3 Blöcke Überhang
	6: { "name": "oak",       "max_support": 90,     "weight": 10 },  # 8 Blöcke Überhang (16-17 Brücke!)
	7: { "name": "bedrock",   "max_support": 999999, "weight": 0 },   # Unzerstörbarer Boden-Anker (Höhe 0)
}
#lowk irgendwann mal so ein centralized ding wäre fire

var block_loads: Dictionary = {} #mit id und so
var parent_direction: Dictionary = {}


func _ready() -> void:
	voxel_tool = get_parent().get_node_or_null("VoxelTerrain").get_voxel_tool()


func check_ground(voxel_pos: Vector3i, block_id: int) -> bool:
	if block_id == BEDROCK_BLOCK_ID:
		return true
	var support = 0
	for direction in DIRECTIONS:
		var neighbor_pos = voxel_pos + direction
		var neighbor_block_id = voxel_tool.get_voxel(neighbor_pos)
		if neighbor_block_id != 0:
			pass


func check_neighbours(voxel_pos: Vector3i) -> void:
	var temp_6_block_highest_max: Dictionary = {}
	for direction in DIRECTIONS:
		var neighbor_pos = voxel_pos + direction
		var neighbor_block_id = voxel_tool.get_voxel(neighbor_pos)
		if neighbor_block_id != 0:
			temp_6_block_highest_max[neighbor_pos] = BLOCKS[neighbor_block_id]["max_support"]
	#in godot exists dict.values().max() however that unly gets thebiggest number not the key so the id (in our case the coordinate)
	var best_pos: Vector3i
	var best_support: int = -1
	for position in temp_6_block_highest_max:
		var support = temp_6_block_highest_max[position]
		if support > best_support:
			best_support = support
			best_pos = position
	parent_direction[voxel_pos] = best_pos - voxel_pos


func static_update(voxel_pos: Vector3i):
	for direction in DIRECTIONS:
		var neighbor_pos = voxel_pos + direction
		var neighbor_block_id = voxel_tool.get_voxel(neighbor_pos)
		if neighbor_block_id != 0:
			if block_loads[neighbor_pos] > BLOCKS[neighbor_block_id]["max_support"]:
				print("[STATIC SYSTEM] Block at ", neighbor_pos, " is unstable! Load: ", block_loads[neighbor_pos], " | Max Support: ", BLOCKS[neighbor_block_id]["max_support"])
				Net.server_rpc("loose_block2", neighbor_pos)
				block_loads.erase(neighbor_pos)
