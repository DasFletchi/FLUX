class_name VPhysics
#da diese funktion nur mathe ist mssen wir das hier auch an gar nichts childen oder so was doch tbh schonmal sehr nice ist. wir müssen jedoch den block interactor childen weil @rpc kann man nicht mit einer static klasse machen. Ausserdem müssen die cams ja auch um den raycast zu schiesen an jedem einzelnden spieler dran sein und shit.
extends Node

static var max_time: float = 10.0
static var gravity_vector = Vector3(0, -ProjectSettings.get_setting("physics/3d/default_gravity"), 0)
static var max_step: float = 0.25
static var last_free_position
static var safe_speed_min: float = 1.
static var last_free_time: float = 0.0
static var homing_missflight_tolerance: float = 0.3
static var dt: float = 1.0 / float(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass



static func calc_pos_master(starting_pos: Vector3, velocity: Vector3, terrain: VoxelTerrain, voxel_tool: VoxelTool):
	var t: float = 0.0
	var is_air: bool = true
	var future_position: Vector3
	last_free_time = 0.0 #just to be clean at every new run :3, its not hard and may or may not be fixing a bug idk tbf
	last_free_position = starting_pos #just to avoid null/nil errors would be annoying woudnt it
	while max_time > t and is_air == true:
		t = t + dt #make t delta so it adds up with Godot's Jolt
		var current_speed = (velocity + gravity_vector * t).length() #you always do times the time not add the time
		#A Vector3 is 3 numbers. .lenght() makes it one number, our speed
		future_position = calc_pos(starting_pos, velocity, t)
		is_air = calc_pos_checker(future_position, terrain, voxel_tool, t)
	if is_air == false:
		var final_voxel_position = real_to_voxel(last_free_position, terrain, voxel_tool)
		var final_real_position = voxel_to_real(final_voxel_position, terrain, voxel_tool)
		if last_free_time > dt and voxel_tool.get_voxel(final_voxel_position + Vector3i.DOWN) != 0:
			var new_velocity_compounded = (
				final_real_position - starting_pos
				- 0.5 * gravity_vector * last_free_time * (last_free_time + dt)
				#now the thing under the bruchstrich (sorry for german :sob:)
				#/ last_free_time we cant do that just yet because godot calcucates addition and subtraction precedence
			)
			var new_velocity = new_velocity_compounded / last_free_time
			return { "found": true, "target_pos": final_real_position, "velocity": new_velocity }
	return { "found": false }

static func calc_pos(starting_pos: Vector3, velocity: Vector3, time: float):
	var future_position = (
		starting_pos
		+ velocity * time
		+ 0.5 * gravity_vector * time * (time + dt)
	)
	#hätte ich auch hier als one liner schreiben könne aber so ist es leserlicher macht keinen unterschied ausser für dich der das hieer grade liest
	return future_position

static func calc_pos_checker(future_position: Vector3, terrain: VoxelTerrain, voxel_tool: VoxelTool, t: float):
	var half_extent: Vector3 = terrain.scale * 0.48 # Echte Würfel-Hälfte (leicht eingerückt, damit exakte Kanten nicht am Schacht anschlagen)
	var is_air: bool = true
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner = future_position + Vector3(sx * half_extent.x, sy * half_extent.y, sz * half_extent.z)
				var voxel_pos = Vector3i(terrain.to_local(corner).floor()) #das wandelt wie voxel pos aus dem rechner in die VoxelBuffer grössenordnung um. das .floor() rundet die zahl, aber in geiler.
				if voxel_tool.get_voxel(voxel_pos) != 0: #das gibt ein ja nein zurück
					is_air = false
					break
			if not is_air:
				break
		if not is_air:
			break
	if is_air == true:
		last_free_position = future_position
		last_free_time = t
	return is_air



static func real_to_voxel(future_position: Vector3, terrain: VoxelTerrain, voxel_tool: VoxelTool):
	var voxel_pos = Vector3i(terrain.to_local(future_position).floor())
	return voxel_pos


static func voxel_to_real(voxel_pos: Vector3i, terrain: VoxelTerrain, voxel_tool: VoxelTool):
	var real_pos = terrain.to_global(Vector3(voxel_pos) + Vector3(0.5, 0.5, 0.5)) #in that bracket, every voxel is still 1³
	return real_pos


static func homing_misflight_handler(pos: Vector3, velocity: Vector3, terrain: VoxelTerrain, voxel_tool: VoxelTool, data: Dictionary) -> Dictionary:
	data["action"] = "none"
	var expected_pos = calc_pos(data.start_pos, data.velocity, data.elapsed)
	if pos.distance_to(expected_pos) > homing_missflight_tolerance:
		var target_voxel = real_to_voxel(data.target_pos, terrain, voxel_tool)
		var has_floor = voxel_tool.get_voxel(target_voxel + Vector3i.DOWN) != 0
		if pos.distance_to(data.target_pos) < 0.35 and has_floor:
			data["action"] = "land"
			return data

		print("[VPHYSICS] Homing misflight detected! Adjusting velocity.")
		var new_velocity = calc_pos_master(pos, velocity, terrain, voxel_tool)
		if new_velocity.found:
			data.start_pos = pos
			data.velocity = new_velocity.velocity
			data.target_pos = new_velocity.target_pos
			data.elapsed = 0.0
			data["action"] = "reaim"
		else:
			print("[VPHYSICS] No valid trajectory found during homing misflight adjustment.")
			data["action"] = "stop_tracking"
	return data
