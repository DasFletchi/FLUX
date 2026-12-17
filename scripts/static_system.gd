extends Node

const DIRECTIONS = [
	Vector3i.BACK,
	Vector3i.FORWARD,
	Vector3i.LEFT,
	Vector3i.RIGHT,
	Vector3i.UP,
	Vector3i.DOWN
]

func _ready() -> void:
	var voxel_tool = get_parent().get_node_or_null("VoxelTerrain").get_voxel_tool()
