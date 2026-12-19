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
@export var bedrock_check_max_try: int = 512
var voxel_tool: VoxelTool
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity") #my gawd i dont wanna make that own physics per biome system lol

@export var horizontal_min_voxel: int = 3 #from 6
@export var grounded_mini_chunk_min_voxel: int = 40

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

func _ready() -> void:
	voxel_tool = get_parent().get_node_or_null("VoxelTerrain").get_voxel_tool()


func is_grounded(voxel_pos: Vector3i, block_id: int) -> bool:
	if block_id == 0:
		return false
	if block_id == BEDROCK_BLOCK_ID or voxel_pos.y <= BEDROCK_Y:
		return true
	if voxel_tool.get_voxel(voxel_pos + Vector3i.DOWN) == BEDROCK_BLOCK_ID: #if the block below us is bedrock
		return true

	#now the dig down bedrock check
	for i in range(bedrock_check_max_try):
		var check_pos := voxel_pos + Vector3i.DOWN * i
		var check_block_id := voxel_tool.get_voxel(check_pos)
		if check_block_id == BEDROCK_BLOCK_ID or check_pos.y <= BEDROCK_Y:
			return true

		#check neighbour blocks (nur die 4 horizontalen Seiten in DIRECTIONS)
		var horizontal_solids := 0
		for direction in DIRECTIONS:
			if direction.y != 0:
				continue
			var neighbor_pos: Vector3i = check_pos + direction
			var neighbor_block_id := voxel_tool.get_voxel(neighbor_pos)
			if neighbor_block_id != 0:
				horizontal_solids += 1

		if check_block_id == 0:
			if horizontal_solids < horizontal_min_voxel:
				return false
		elif horizontal_solids >= horizontal_min_voxel:
			# now the 3x3x5 check
			var solid_count := 0
			for offset_x in range(-1, 2): #looks weird but if you think bout it we just run through every block and check it, bit like a 3d printer... or a machine..... idk its fancy....
				for offset_z in range(-1, 2):
					for offset_y in range(5):
						if voxel_tool.get_voxel(check_pos + Vector3i(offset_x, -offset_y, offset_z)) != 0:
							solid_count += 1
			if solid_count >= grounded_mini_chunk_min_voxel:
				return true

	return false


func static_update(voxel_pos: Vector3i) -> void:
	pass
