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
@export var max_overhang_size: int = 512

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


func collect_overhang(start_pos: Vector3i) -> Dictionary:
	# 1. Startblock checken (Luft oder Bedrock sofort ueberspringen)
	var start_id: int = voxel_tool.get_voxel(start_pos)
	if start_id == 0 or start_id == BEDROCK_BLOCK_ID or start_pos.y <= BEDROCK_Y:
		return {}

	var overhang: Dictionary = {start_pos: true} #true einfach nur ein bastard dummy
	var anchors: Dictionary = {}
	var queue: Array[Vector3i] = [start_pos]

	# 2. Alle verbundenen nicht-geerdeten Bloecke + ihre Boden-Anker sammeln
	while queue.size() > 0:
		var current_pos: Vector3i = queue.pop_back()

		for direction in DIRECTIONS:
			var neighbor_pos: Vector3i = current_pos + direction

			# Schon einsortiert? -> ueberspringen
			if overhang.has(neighbor_pos) or anchors.has(neighbor_pos):
				continue

			# Luft? -> ueberspringen
			var neighbor_block_id: int = voxel_tool.get_voxel(neighbor_pos)
			if neighbor_block_id == 0:
				continue

			# Steht fest -> nur als Anker merken (nicht weiter in den Berg laufen)
			if is_grounded(neighbor_pos, neighbor_block_id):
				anchors[neighbor_pos] = true
				continue

			# Sonst gehoert er zum Ueberhang -> Limit pruefen, dann einsammeln
			if overhang.size() >= max_overhang_size:
				print("[OVERHANG] Overhang size exceeded max limit of ", max_overhang_size, ". STOPPING")
				return {} #return nothing cuz we failed

			overhang[neighbor_pos] = true
			queue.append(neighbor_pos)

	# 3. Gar kein Anker gefunden -> schwebt komplett frei -> FloodFill uebernimmt
	if anchors.is_empty():
		print("[OVERHANG] No anchors found for overhang starting at ", start_pos, ". Nuking overhang :)")
		var flood_fill_node = get_parent().get_node_or_null("FloodFill")
		if flood_fill_node:
			flood_fill_node.flood_fill(start_pos)
		return {} #return nothin cuz we failed

	return { "overhang": overhang, "anchors": anchors }
