class_name StaticSystem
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
@export var max_overhang_size: int = 4000

const BLOCKS: Dictionary = {
	1: { "name": "grass",     "max_support": 10,     "weight": 5 },   # 1 Block Überhang
	2: { "name": "dirt",      "max_support": 35,     "weight": 15 },  # 2 Blöcke Überhang
	3: { "name": "stone",     "max_support": 160,    "weight": 30 },  # 5 Blöcke Überhang (10-11 Brücke)
	4: { "name": "sandstone", "max_support": 110,    "weight": 25 },  # 4 Blöcke Überhang (8-9 Brücke)
	5: { "name": "loam",      "max_support": 50,     "weight": 15 },  # 3 Blöcke Überhang
	6: { "name": "oak",       "max_support": 90,     "weight": 10 },  # 8 Blöcke Überhang (16-17 Brücke!)
	7: { "name": "bedrock",   "max_support": 999999, "weight": 0 },   # Unzerstörbarer Boden-Anker (Höhe 0)
	8: { "name": "tnt",       "max_support": 45,     "weight": 12 },
	9: { "name": "hbomb",     "max_support": 120,    "weight": 35 },
	10: { "name": "scorch",   "max_support": 130,    "weight": 25 },
}
#lowk irgendwann mal so ein centralized ding wäre fire

func _ready() -> void:
	voxel_tool = get_parent().get_node_or_null("VoxelTerrain").get_voxel_tool()




# checking if we got more than 6 blocks of air wich is potentially saving us 80% of the voxel reads
func is_thick_ground(check_pos: Vector3i) -> bool:
	var air_count: int = 0
	var max_air: int = 45 - grounded_mini_chunk_min_voxel #46 is our 3x3x5 "hole that we check"
	for offset_x in range(-1, 2):
		for offset_z in range(-1, 2):
			for offset_y in range(5):
				if voxel_tool.get_voxel(check_pos + Vector3i(offset_x, -offset_y, offset_z)) == 0:
					air_count += 1
					if air_count > max_air:
						return false
	return true


func is_grounded(voxel_pos: Vector3i, block_id: int, grounded_cache: Dictionary) -> bool:
	if block_id == 0:
		return false
	if grounded_cache.has(voxel_pos):
		return grounded_cache[voxel_pos]
	if block_id == BEDROCK_BLOCK_ID or voxel_pos.y <= BEDROCK_Y:
		grounded_cache[voxel_pos] = true
		return true

	var column: Array[Vector3i] = []
	var result: bool = false

	#now the dig down bedrock check
	for i in range(bedrock_check_max_try):
		var check_pos := voxel_pos + Vector3i.DOWN * i
		if grounded_cache.has(check_pos):
			result = grounded_cache[check_pos]
			break
		var check_block_id := voxel_tool.get_voxel(check_pos)
		if check_block_id == BEDROCK_BLOCK_ID or check_pos.y <= BEDROCK_Y:
			result = true
			break
		if check_block_id != 0:
			column.append(check_pos)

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
				break
		elif horizontal_solids >= horizontal_min_voxel and is_thick_ground(check_pos):
			# now the 3x3x5 check
			result = true
			break

	for pos in column:
		grounded_cache[pos] = result
	grounded_cache[voxel_pos] = result
	return result


func static_update(voxel_pos: Vector3i) -> void:
	var targets: Array[Vector3i] = [voxel_pos]
	if voxel_tool.get_voxel(voxel_pos) == 0:
		targets.clear()
		for direction in DIRECTIONS:
			targets.append(voxel_pos + direction)

	var grounded_cache: Dictionary = {} #both just live for that click and click only
	var checked_this_click: Dictionary = {}
	for target_pos in targets:
		if checked_this_click.has(target_pos):
			continue
		var block_id: int = voxel_tool.get_voxel(target_pos)
		if block_id == 0 or block_id == BEDROCK_BLOCK_ID or is_grounded(target_pos, block_id, grounded_cache):
			continue
		var result: Dictionary = collect_overhang(target_pos, grounded_cache, checked_this_click)
		if not result.is_empty():
			check_weight(result["overhang"], result["anchors"], grounded_cache)




func collect_overhang(start_pos: Vector3i, grounded_cache: Dictionary, checked_this_click: Dictionary) -> Dictionary:
	# 1. Startblock checken (Luft oder Bedrock sofort ueberspringen)
	var start_id: int = voxel_tool.get_voxel(start_pos)
	if start_id == 0 or start_id == BEDROCK_BLOCK_ID or start_pos.y <= BEDROCK_Y:
		return {}

	var overhang: Dictionary = {start_pos: true} #true einfach nur ein bastard dummy
	var anchors: Dictionary = {}
	var queue: Array[Vector3i] = [start_pos]
	checked_this_click[start_pos] = true


	# 2. Alle verbundenen nicht-geerdeten Bloecke + ihre Boden-Anker sammeln
	while queue.size() > 0:
		var current_pos: Vector3i = queue.pop_back()

		for direction in DIRECTIONS:
			var neighbor_pos: Vector3i = current_pos + direction

			# Schon einsortiert? -> ueberspringen
			if overhang.has(neighbor_pos) or anchors.has(neighbor_pos):
				continue #continue just skips the current run and fast fowards to the next one

			# Luft? -> ueberspringen
			var neighbor_block_id: int = voxel_tool.get_voxel(neighbor_pos)
			if neighbor_block_id == 0:
				continue

			# Steht fest -> nur als Anker merken (nicht weiter in den Berg laufen)
			if is_grounded(neighbor_pos, neighbor_block_id, grounded_cache):
				anchors[neighbor_pos] = true
				continue

			# Sonst gehört er zum Ueberhang -> Limit pruefen, dann einsammeln
			if overhang.size() >= max_overhang_size:
				print("[OVERHANG] Overhang size exceeded max limit of ", max_overhang_size, ". STOPPING")
				return {} #return nothing cuz we failed

			overhang[neighbor_pos] = true
			checked_this_click[neighbor_pos] = true
			queue.append(neighbor_pos)

	# 3. Gar kein Anker gefunden -> schwebt komplett frei -> FloodFill uebernimmt
	if anchors.is_empty():
		print("[OVERHANG] No anchors found for overhang starting at ", start_pos, ". Nuking overhang :)")
		var flood_fill_node = get_parent().get_node_or_null("FloodFill")
		if flood_fill_node:
			flood_fill_node.flood_fill(start_pos)
		return {} #return nothin cuz we failed

	return { "overhang": overhang, "anchors": anchors }


func check_weight(overhang: Dictionary, anchors: Dictionary, grounded_cache: Dictionary) -> void:
	var distances: Dictionary = {}
	var parents: Dictionary = {}
	var queue: Array[Vector3i] = []
	for anchor in anchors:
		distances[anchor] = 0
		queue.append(anchor)

	#1. correctly index eaches blocks in rings
	var index: int = 0 #while doesnt make a var of its own unlike a for-loop
	while index < queue.size(): #just check off every anchor in that list
		var current_pos: Vector3i = queue[index] #we appended the vector3i a few lines more up with queue.append(anchor)
		index += 1

		for direction in DIRECTIONS:
			var neighbor_pos: Vector3i = current_pos + direction

			if not overhang.has(neighbor_pos):
				continue

			if not distances.has(neighbor_pos):
				distances[neighbor_pos] = distances[current_pos] + 1
				parents[neighbor_pos] = [current_pos] #we need those fancy brackets to make it a list, so we can append that later to the array
				queue.append(neighbor_pos)
			elif distances[neighbor_pos] == distances[current_pos] + 1:
				parents[neighbor_pos].append(current_pos)

	#2. count down the weight from the back
	var loads: Dictionary = {}
	var break_pos = null
	while queue.size() > 0:
		var current_pos: Vector3i = queue.pop_back() #better than some random ahh for in range with number.... i know this :3

		if anchors.has(current_pos):
			continue #skip the anchors cuz theyre the base of the overhang and dont need to be checked for weight

		var block_id: int = voxel_tool.get_voxel(current_pos)
		var block_weight: int = BLOCKS[block_id]["weight"]
		var total_load: float = block_weight + loads.get(current_pos, 0.0)
		var block_parents: Array = parents[current_pos] #this is an array for all the parents of the current block

		if not block_parents.has(current_pos + Vector3i.DOWN): #if under ourselves is no parent block that we could transfer weight to
			if total_load >= BLOCKS[block_id]["max_support"]:
				print("[OVERHANG] Block at ", current_pos, " exceeded max support of ", BLOCKS[block_id]["max_support"], ". Nuking overhang :)")
				break_pos = current_pos

		var share: float = total_load / float(block_parents.size()) #fairly share the weight of that block fair and square between each parent
		for random_ahh_var_name_goofy_goof_ahhhh_its_1_am_on_a_monday_I_should_sleep: Vector3i in block_parents:
			loads[random_ahh_var_name_goofy_goof_ahhhh_its_1_am_on_a_monday_I_should_sleep] = loads.get(random_ahh_var_name_goofy_goof_ahhhh_its_1_am_on_a_monday_I_should_sleep, 0.0) + share

	if break_pos == null:
		return
	Net.server_function("loose_block2", [break_pos])
	var flood_fill_node = get_parent().get_node_or_null("FloodFill")
	if flood_fill_node:
		for direction in DIRECTIONS:
			var neighbor_pos: Vector3i = break_pos + direction
			var neighbor_block_id: int = voxel_tool.get_voxel(neighbor_pos)
			if neighbor_block_id != 0 and not is_grounded(neighbor_pos, neighbor_block_id, {}): #give him not the cache it could be altered and weird and idk
				flood_fill_node.flood_fill(neighbor_pos)
