extends Node3D
#this script is gonna spawn a new multimesh instance for each new block

@export var visible_instance_count: int = 0
@export var instance_count: int = 5000
@export var block_size: Vector3 = Vector3(0.5, 0.5, 0.5)
@export var t_till_mmi_plus: int = 20
@export var mmi_plus: int = 5000
@export var sleep_tolerancy_ms: int = 500
@export var simulation_distance: int = 250
@export var VOXEL_LINEAR_DAMP = 0
@export var max_lerp_distance: float = 0.75
@export var max_lerp_base_speed: float = 1.5 #this is not how fast the block is lerping, it is how fast it may be when the lerp check hits so it really only affects the blocks that are stuck and not moving much
@export var lerp_speed: float = 12.0
@export var stuck_time_threshold: float = 0.2
@export var min_lerp_age_in_ms: int = 1000
@onready var world: Node3D = $".."

var space: RID #RID stands for Resource ID, and is a low-level handle to a resource in Godot. In this case, it's used to reference the physics space of the world.
var shared_shape: RID

var terrain: VoxelTerrain
var voxel_tool: VoxelTool

# In low-level Godot, I need these just like other variables to pass into functions and do stuff with them.
# HOWEVER, 'shared_shape' is not the box shape information itself, but only points to it,
# because there is only one central physics server. Imagine it like in a club you get your ID for the jacket and then you can tell
# the staff with your id what you want to do with that, you dont do It yourself, because again there's only one central physics server.


# Das Dictionary speichert keine Kopien, sondern fungiert wie ein Symlink / Wegweiser direkt auf das echte MMI im Szenenbaum.
var active_multimeshes: Dictionary = {}
var block_bodies: Dictionary = {}
var block_birth_date: Dictionary = {}
var block_flight_data: Dictionary = {}

var block_materials_in_int = {
	1: preload("res://scenes/blocks/materials/grass.tres"),
	2: preload("res://scenes/blocks/materials/dirt.tres"),
	3: preload("res://scenes/blocks/materials/stone.tres"),
	4: preload("res://scenes/blocks/materials/sandstone.tres"),
	5: preload("res://scenes/blocks/materials/loam.tres"),
	6: preload("res://scenes/blocks/materials/oak.tres"),
}


func _ready() -> void:
	space = world.get_world_3d().space
	shared_shape = PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shared_shape, block_size * 0.5) #we need the * 0.5 because the low level Godot uses half extends means we gotta half our values because it starts from the center
	# This part of the game needs "hyperoptimization", it is shaving of compute if we set this one time in the ready. Instead of everytime when we're creating a new block in the spb() function
	terrain = world.get_node("VoxelTerrain") as VoxelTerrain
	voxel_tool = terrain.get_voxel_tool()

@rpc("authority", "reliable")
func spb(block_id: int, position: Vector3) -> void:
	if active_multimeshes.has(block_id):
		print("[MULTI MESH MANAGER] Adding block to existing MultiMeshInstance for block ID: ", block_id)
		var mmi = active_multimeshes[block_id]
		var instance_id = mmi.multimesh.visible_instance_count
		mmi.multimesh.set_instance_transform(instance_id, Transform3D(Basis(), position))
		mmi.multimesh.visible_instance_count += 1
		# now starts the part where we start to become little hackers lol. now where pushing stuff around in the CPU's L1 Cache (i jsut wanted to say the word "L1 Cache" it sounds so smart idk, prolyl is true though)
		var body: RID = PhysicsServer3D.body_create() #just the new object we will configure now we coudve named it anything else, it irrelevant its just a name
		PhysicsServer3D.body_add_shape(body, shared_shape)
		PhysicsServer3D.body_set_space(body, space)
		PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP_MODE,
			PhysicsServer3D.BODY_DAMP_MODE_REPLACE)
		PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP, VOXEL_LINEAR_DAMP) #DISABLE THAT STOPPID LINEAR DAMPP AHHHHHHHH
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_RIGID) #making this as an RID would give us no extra performance because it is litterally just a number 0 is Static 1 is Kinematic (only changeable with code) 2 is Rigid (behaviour like a rigidbodie like the name sais lol)
		var body_transform = Transform3D(Basis(), position)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, body_transform)
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_SLEEPING, false)
		block_birth_date[body] = Time.get_ticks_msec()
		if not block_bodies.has(block_id):
			block_bodies[block_id] = [] #dann machen wir dafür platz i mdict und packen da ein array rein, das array hält dann alle blöcke dieses typs
		block_bodies[block_id].append(body) #jetzt packen wir den body in das array rein, das wir gerade gemacht haben
		var new_velocity = VPhysics.calc_pos_master(position, Vector3.ZERO, terrain, voxel_tool)
		if new_velocity.found:
			PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, new_velocity.velocity)
			block_flight_data[body] = {
				"start_pos": position,
				"velocity": new_velocity.velocity,
				"elapsed": 0.0,
				"target_pos": new_velocity.target_pos,
				"stuck_time": 0.0,
				"is_lerping": false,
				"lerp_progress": 0.0,
			}
	else:
		print("[MULTI MESH MANAGER] Creating new MultiMeshInstance for block ID: ", block_id)
		_spawn_new_mmi(block_id)
		spb(block_id, position) #recursive call to add the block after creating the new MultiMeshInstance
	if visible_instance_count > instance_count -t_till_mmi_plus :
		instance_count += mmi_plus
		print("[MULTI MESH MANAGER] Instance count increased to: ", instance_count, " for block ID: ", block_id)



func _spawn_new_mmi(block_id: int) -> void:
	var mmi = MultiMeshInstance3D.new()
	mmi.name = str("MultiMeshInstance: ", block_id)

	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.mesh = BoxMesh.new()
	mmi.multimesh.mesh.material = block_materials_in_int[block_id]
	mmi.multimesh.mesh.size = block_size

	mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mmi.multimesh.instance_count = instance_count
	mmi.multimesh.visible_instance_count = visible_instance_count

	add_child(mmi)
	active_multimeshes[block_id] = mmi #with this we save this new mmi unter its block id wich is an integer, dang we writing some smart code today lol
	print("[MULTI MESH MANAGER] New MultiMeshInstance created for block ID: ", block_id, " | Total active MultiMeshInstances: ", active_multimeshes.size())



func _physics_process(delta: float) -> void: # we need the underscore, because else Godot wont recognize the physics process as physics process
	for block_id in block_bodies: #macht hier kurz on the fly eine neue var mit dem namen block_id und geht die dann hoch
		# gehe durch jede block_id, die in block_bodies existiert
		var mmi2 = active_multimeshes[block_id] #i just like to make it 2 because why not idk, this grabs the right MultiMeshInstance3D
		var bodies = block_bodies[block_id] #this grabs the right array of RIDs for this block_id, now we need to choose wich one to change/link the position to

		# Warum rückwärts zählen mit range(bodies.size() - 1, -1, -1)?
		# Stell dir eine Schlange vor: Platz 0 (Anton), Platz 1 (Berta), Platz 2 (Caesar).
		# Wenn du vorwärts zählst und Anton (0) löschst, rücken Berta und Caesar auf (Berta wird 0, Caesar wird 1).
		# Der Loop springt aber stur zu Platz 1 (Caesar) -> Berta wird komplett übersprungen!
		# Und bei Platz 2 crasht Godot, weil es Platz 2 gar nicht mehr gibt (Index out of bounds).
		# Beim RÜCKWÄRTS zählen (2 -> 1 -> 0) löscht man von hinten: Vorne verschiebt sich nichts, niemand wird übersprungen und nix crasht!
		for index in range(bodies.size() - 1, -1, -1):
			var body_transform = PhysicsServer3D.body_get_state(bodies[index], PhysicsServer3D.BODY_STATE_TRANSFORM)
			var ready_to_snap: bool = false
			var age_in_ms = Time.get_ticks_msec() - block_birth_date[bodies[index]] #grabs the correct birth date from our dict's up here cuz of scope thingy (i need it for the lerp thingy)
			if block_flight_data.has(bodies[index]):
				var data = block_flight_data[bodies[index]]
				if data["is_lerping"]:
					data["lerp_progress"] = minf(data["lerp_progress"] + delta * lerp_speed, 1.0)
					body_transform = data["lerp_start"].interpolate_with(Transform3D(Basis(), data["target_pos"]), data["lerp_progress"])
					PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_TRANSFORM, body_transform)
					if data["lerp_progress"] >= 1.0:
						ready_to_snap = true
				else:
					var real_vel: Vector3 = PhysicsServer3D.body_get_state(bodies[index], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
					VPhysics.homing_misflight_handler(body_transform.origin, real_vel, terrain, voxel_tool, data)
					match data["action"]:
						"reaim":
							PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, data.velocity)
							PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
						"land":
							# Stop horizontal drift & spin so it settles cleanly onto the target voxel
							PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3(0.0, minf(real_vel.y, 0.0), 0.0))
							PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
							body_transform = Transform3D(Basis(), Vector3(data.target_pos.x, body_transform.origin.y, data.target_pos.z))
							PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_TRANSFORM, body_transform)
							block_flight_data.erase(bodies[index])
						"stop_tracking":
							block_flight_data.erase(bodies[index])
					data["elapsed"] += delta #just like a cheaper stopwatch (down here becuz we first need to let physcs process do its things, or else we will get outdated parameters)
					if block_flight_data.has(bodies[index]):
						if real_vel.length() < max_lerp_base_speed and age_in_ms > min_lerp_age_in_ms: #body_transform.origin.distance_to(data.target_pos) < max_lerp_distance and
							data["stuck_time"] += delta
							if data["stuck_time"] >= stuck_time_threshold:
								data["is_lerping"] = true
								data["lerp_start"] = body_transform
								data["lerp_progress"] = 0.0
								PhysicsServer3D.body_set_mode(bodies[index], PhysicsServer3D.BODY_MODE_KINEMATIC)
								PhysicsServer3D.body_set_collision_mask(bodies[index], 0)
								var target_voxel  = _find_free_voxel_above(VPhysics.real_to_voxel(data["target_pos"], terrain, voxel_tool), bodies[index])
								data["target_pos"] = VPhysics.voxel_to_real(target_voxel, terrain, voxel_tool)

  
						else:
							data["stuck_time"] = 0.0

			mmi2.multimesh.set_instance_transform(index, body_transform)
			# Godot's PhysicsServer3D doesn't have separate functions like 'body_is_sleeping()' or 'body_get_position()', because the devs were lazy (ofc).
			# Instead, it uses one universal query function: 'body_get_state(who, what_to_check)'.
			# 1st param: Which physics body (bodies[index])
			# 2nd param: What state to check (e.g. BODY_STATE_TRANSFORM or BODY_STATE_SLEEPING)
			var sleeping = PhysicsServer3D.body_get_state(bodies[index], PhysicsServer3D.BODY_STATE_SLEEPING)
			var is_sleeping_ready: bool = age_in_ms > sleep_tolerancy_ms and sleeping and not block_flight_data.get(bodies[index], {}).get("is_lerping", false)

			if is_sleeping_ready or ready_to_snap: #sleeping means Vector3.ZERO, just in a low level PhysicsServer3D Language
				var snap_pos: Vector3 = block_flight_data[bodies[index]]["target_pos"] if ready_to_snap else body_transform.origin
				var raw_voxel := Vector3i(terrain.to_local(snap_pos).floor())
				var voxel_pos := _find_free_voxel_above(raw_voxel, bodies[index])
				if not ready_to_snap and voxel_pos.y < raw_voxel.y:
					# Block hat in der Luft über einem Loch geschlafen -> weich ins echte Boden-Voxel runterlerpen
					PhysicsServer3D.body_set_mode(bodies[index], PhysicsServer3D.BODY_MODE_KINEMATIC)
					PhysicsServer3D.body_set_collision_mask(bodies[index], 0)
					block_flight_data[bodies[index]] = {
						"target_pos": VPhysics.voxel_to_real(voxel_pos, terrain, voxel_tool),
						"is_lerping": true,
						"lerp_start": body_transform,
						"lerp_progress": 0.0,
					}
					continue

				print("[MULTI MESH MANAGER] Block at index ", index, " for block ID ", block_id, " is not moving. Snapping to voxel grid.")

				# Sort out stuff
				block_birth_date.erase(bodies[index])
				block_flight_data.erase(bodies[index])
				PhysicsServer3D.free_rid(bodies[index]) # Free the RID to avoid memory leaks
				bodies.remove_at(index) # Remove the body from the array
				mmi2.multimesh.visible_instance_count -= 1 # Decrease the visible instance count
				if multiplayer.is_server():
					Net.server_function("change_block_forwarder", [voxel_pos, block_id]) #voxelterrain as a host shares it's progress/deletions with every client


@rpc("authority", "reliable")
func _spb_on_client(block_id: int, position: Vector3) -> void:
	spb(block_id, position)


func _is_voxel_occupied(voxel_pos: Vector3i, self_body: RID) -> bool:
	if voxel_tool.get_voxel(voxel_pos) != 0:
		return true
	for other_body in block_flight_data:
		if other_body != self_body and block_flight_data[other_body]["is_lerping"]:
			if VPhysics.real_to_voxel(block_flight_data[other_body]["target_pos"], terrain, voxel_tool) == voxel_pos:
				return true
	return false


func _find_free_voxel_above(voxel_pos: Vector3i, self_body: RID) -> Vector3i:
	var down_steps := 0
	while voxel_tool.get_voxel(voxel_pos) == 0 and not _is_voxel_occupied(voxel_pos + Vector3i.DOWN, self_body) and down_steps < 64:
		voxel_pos.y -= 1
		down_steps += 1
	var steps := 0
	while _is_voxel_occupied(voxel_pos, self_body) and steps < 64:
		voxel_pos.y += 1
		steps += 1
	return voxel_pos
