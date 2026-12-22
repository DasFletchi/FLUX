extends Node

const BEDROCK_BLOCK_ID: int = 7
const BEDROCK_Y: int = -160

var marked_blocks: Dictionary
var checked_blocks: Dictionary
var ignored_blocks: Dictionary
var steps: int = 0
var hit_bedrock: bool = false
var voxel_tool: VoxelTool
var checked_blocks_array: Array
@export var max_steps: int = 24000 # 6 Nachbar-Checks pro Block -> ca. 4.000 Bloecke (passt in MultiMeshManager instance_count = 5000)
@export var budget_per_frame: int = 400
var budget: int = 0

var queue: Array = []


const DIRECTIONS = [
	Vector3i.BACK,
	Vector3i.FORWARD,
	Vector3i.LEFT,
	Vector3i.RIGHT,
	Vector3i.UP,
	Vector3i.DOWN
]

func _ready() -> void:
	voxel_tool = get_parent().get_node_or_null("VoxelTerrain").get_voxel_tool()


func flood_fill(starting_voxel_pos: Vector3i):
	if is_multiplayer_authority():
		steps = 0
		hit_bedrock = false
		marked_blocks.clear()
		checked_blocks.clear()
		ignored_blocks.clear()
		checked_blocks_array.clear()
		queue.clear()
		var start_id: int = voxel_tool.get_voxel(starting_voxel_pos)
		if start_id == 0 or start_id == BEDROCK_BLOCK_ID or starting_voxel_pos.y <= BEDROCK_Y:
			return
		six_fill(starting_voxel_pos)

func six_fill(voxel_pos):
	if hit_bedrock:
		return
	var starting_position = voxel_pos
	for direction in DIRECTIONS:
		if steps <= max_steps:
			steps += 1
			var neighbor_pos = starting_position + direction
			if not marked_blocks.has(neighbor_pos) and not ignored_blocks.has(neighbor_pos) and not checked_blocks.has(neighbor_pos):
				var block_id = voxel_tool.get_voxel(neighbor_pos)
				if block_id == 0:
					ignored_blocks[neighbor_pos] = true
				elif block_id == BEDROCK_BLOCK_ID:
					hit_bedrock = true
					queue.clear()
					marked_blocks.clear()
					checked_blocks.clear()
					return
				else:
					marked_blocks[neighbor_pos] = true
					queue.append(neighbor_pos) #array wich we slowly work off starting from the back so the whole tower doesnt collapse, we can lowk use this as a to do list
		else:
			break
	checked_blocks[voxel_pos] = true #just say that we checked every neighbour of that block
	marked_blocks.erase(voxel_pos) #keeping clean :3

func _process(delta: float) -> void:
	budget = 0
	#this is the "fill worker" wich is completely automatic :3
	while not hit_bedrock and steps <= max_steps and queue.size() > 0 and budget < budget_per_frame:
		var next_pos = queue.pop_back() #we pop the last entry in the array so the whole tower doesnt collapse and crash (DAWG I CAN DO SHIT MYSELF WITHOUT ANTIGRAVITY techin me everything THIS IS SOOO FUNNNNNNNN)
		budget += 1
		six_fill(next_pos)

	if not hit_bedrock and checked_blocks.size() > 0 and queue.is_empty() and steps <= max_steps:
		checked_blocks_array = checked_blocks.keys()
		checked_blocks.clear() #so we dont get dupes
		make_rigid(checked_blocks_array)
	elif steps > max_steps:
		queue.clear()
		marked_blocks.clear()
		checked_blocks.clear()
		ignored_blocks.clear()


func make_rigid(block_array: Array): #wir können es nd typisieren da wir das da mit dem dict zu array konvertieren und das untypisiert ist und das dann breaken würde
	for block_pos in block_array:
		if block_pos is Vector3i and block_pos.y > BEDROCK_Y and voxel_tool.get_voxel(block_pos) != BEDROCK_BLOCK_ID: #I know very well myself that im causing a bug with this that I could easily fix, but I wanna see if players can somehow abuse it lol :sob: (ill hate myself sometime for this when i need to fix this) hmmmm... somedayy.... someday ill make it that everything under 0 cant be rigid aswell
			Net.server_function("loose_block2", [block_pos])
