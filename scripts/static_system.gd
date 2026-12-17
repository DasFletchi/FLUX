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


@export var BLOCKS: Dictionary = {
	1: { "name": "grass",     "max_support": 10,     "weight": 5 },   # 1 Block Überhang
	2: { "name": "dirt",      "max_support": 35,     "weight": 15 },  # 2 Blöcke Überhang
	3: { "name": "stone",     "max_support": 160,    "weight": 30 },  # 5 Blöcke Überhang (10-11 Brücke)
	4: { "name": "sandstone", "max_support": 110,    "weight": 25 },  # 4 Blöcke Überhang (8-9 Brücke)
	5: { "name": "loam",      "max_support": 50,     "weight": 15 },  # 3 Blöcke Überhang
	6: { "name": "oak",       "max_support": 90,     "weight": 10 },  # 8 Blöcke Überhang (16-17 Brücke!)
	7: { "name": "bedrock",   "max_support": 999999, "weight": 0 },   # Unzerstörbarer Boden-Anker (Höhe 0)
}


func _ready() -> void:
	voxel_tool = get_parent().get_node_or_null("VoxelTerrain").get_voxel_tool()
