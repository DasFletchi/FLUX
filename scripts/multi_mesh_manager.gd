extends Node3D
#this script is gonna spawn a new multimesh instance for each new block

@export var visible_instance_count: int = 0
@export var instance_count: int = 45000
@export var block_size: Vector3 = Vector3(0.5, 0.5, 0.5)
@export var t_till_mmi_plus: int = 20
@export var mmi_plus: int = 5000
@export var sleep_tolerancy_ms: int = 500
@export var simulation_distance: int = 250
@export var VOXEL_LINEAR_DAMP = 0
@export var actual_block_size: float = 0.495
@export var block_phys_friction: float = 0.8
@export var slippy_block_phys_friction: float = 0.05
@export var block_phys_bounce: float = 0.0
@export var max_phys_block_age_ms: int = 14000
@export var max_steps: int = 64
@export var slippy_max_2D_speed: float = 0.7
@export var slippy_max_position_error: float = 0.02
@export var slippy_max_proposed_angle_offset: float = 0.4
@export var slippy_min_speed: float = 0.15
@export var wedged_min_age_ms: int = 200
@export var wedged_max_vel: float = 0.35
@export var wedged_min_angle: float = 0.4
@export var wedged_jump_energy: float = 0.9
@export var wedged_speed_multiplier: float = 8.0
@export var wedged_speed_cap_lenght: float = 1.5
@export var slippy_blend_speed: float = 12.0
@export var air_align_blend_speed: float = 8.0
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
var blast_bodies: Dictionary = {}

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


func _ready() -> void:
	space = world.get_world_3d().space
	shared_shape = PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shared_shape, block_size * actual_block_size)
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
		PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_BOUNCE, block_phys_bounce)
		PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_FRICTION, block_phys_friction)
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
			}
	else:
		print("[MULTI MESH MANAGER] Creating new MultiMeshInstance for block ID: ", block_id)
		_spawn_new_mmi(block_id)
		spb(block_id, position) #recursive call to add the block after creating the new MultiMeshInstance
	if visible_instance_count > instance_count -t_till_mmi_plus :
		instance_count += mmi_plus
		print("[MULTI MESH MANAGER] Instance count increased to: ", instance_count, " for block ID: ", block_id)



func spb_impulse(block_id: int, position: Vector3, linear_vel: Vector3, angular_vel: Vector3) -> void:
	if not block_materials_in_int.has(block_id):
		return
	if not active_multimeshes.has(block_id):
		_spawn_new_mmi(block_id)
	var mmi: MultiMeshInstance3D = active_multimeshes[block_id]
	var instance_id: int = mmi.multimesh.visible_instance_count
	if instance_id >= mmi.multimesh.instance_count:
		return
	mmi.multimesh.set_instance_transform(instance_id, Transform3D(Basis(), position))
	mmi.multimesh.visible_instance_count += 1
	var body: RID = PhysicsServer3D.body_create()
	PhysicsServer3D.body_add_shape(body, shared_shape)
	PhysicsServer3D.body_set_space(body, space)
	PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP_MODE, PhysicsServer3D.BODY_DAMP_MODE_REPLACE)
	PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP, 0.04)
	PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_BOUNCE, 0.24)
	PhysicsServer3D.body_set_param(body, PhysicsServer3D.BODY_PARAM_FRICTION, 0.65)
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_RIGID)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), position))
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, linear_vel)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, angular_vel)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_SLEEPING, false)
	block_birth_date[body] = Time.get_ticks_msec()
	blast_bodies[body] = true
	if not block_bodies.has(block_id):
		block_bodies[block_id] = []
	block_bodies[block_id].append(body)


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
			var body_rid: RID = bodies[index]
			var body_transform = PhysicsServer3D.body_get_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
			var real_vel: Vector3 = PhysicsServer3D.body_get_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
			var age_in_ms = Time.get_ticks_msec() - block_birth_date[body_rid] #grabs the correct birth date from our dict's
			# Fast path for violently blasted rigidbodies: skip homing/alignment/voxel probing while airborne
			if blast_bodies.has(body_rid) and (age_in_ms < 1400 or real_vel.length() > 3.0):
				mmi2.multimesh.set_instance_transform(index, body_transform)
				continue
			var real_ang: Vector3 = PhysicsServer3D.body_get_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
			var voxel_pos  := Vector3i(terrain.to_local(body_transform.origin).floor())
			var steps := 0
			while voxel_tool.get_voxel(voxel_pos) != 0 and steps < max_steps:
				voxel_pos.y += 1
				steps += 1
			var align_ang: Vector3 = VPhysics.align_angular_velocity(body_transform.basis)
			var expected_pos = body_transform.origin
			if block_flight_data.has(bodies[index]):
				var data = block_flight_data[bodies[index]]
				expected_pos = VPhysics.calc_pos(data["start_pos"], data["velocity"], data["elapsed"])
			if (
				absf(real_vel.y) < 0.4 #wenn y movement sehr lahm ist
				and (
					not block_flight_data.has(bodies[index]) #entweder hat er keine flight data mehr
					or voxel_tool.get_voxel(voxel_pos + Vector3i.DOWN) != 0 #oder unter dem voxel ist ein richtiger block
					or (
						age_in_ms > 150 #oder wenn älter als 150ms
						and body_transform.origin.distance_to(expected_pos) > 0.04 #und weiter als 4 centimeter von der expected position weg ist
					)
				)
			):
				block_flight_data.erase(bodies[index])
				var position_error: Vector3 = (VPhysics.voxel_to_real(voxel_pos, terrain, voxel_tool) - body_transform.origin) * Vector3(1, 0, 1) #abstand berechnen, und dabei 0 achse rausnehmen, wäre lowk schon weird wenn der blöck plötzlich wie ein helikopter wegfliegt
				var make_block_slippy: bool = Vector2(real_vel.x, real_vel.z).length() <= slippy_max_2D_speed and not (position_error.length() < slippy_max_position_error and align_ang.length() < slippy_max_proposed_angle_offset and real_vel.length() <= slippy_min_speed)
				if make_block_slippy == true:
					PhysicsServer3D.body_set_param(bodies[index], PhysicsServer3D.BODY_PARAM_FRICTION, slippy_block_phys_friction)
					var wedged: bool = age_in_ms > wedged_min_age_ms and real_vel.length() < wedged_max_vel and align_ang.length() >= wedged_min_angle and voxel_tool.get_voxel(voxel_pos + Vector3i.DOWN) == 0
					var target_y: float = real_vel.y #just give him something to bite on if we arent wedged
					if wedged == true: #im hungry... i want potato wedges... :(
						print("[MULTI MESH MANAGER] Block at index ", index, " for block ID ", block_id, " is wedged.") #but lowk wedging just means the rotation is so fucked up that the voxel cant fit into a 1x1 hole
						target_y = maxf(real_vel.y, wedged_jump_energy)
					#goal velocity to voxel center
					var goal_vel: Vector3 = (position_error * wedged_speed_multiplier).limit_length(wedged_speed_cap_lenght)
					#lerping the current velocity to the goal one
					var new_velocity: Vector3 = real_vel.lerp(goal_vel, minf(delta * slippy_blend_speed, 1.0)) #minf is like maxf but its the opposite so it just returns the smaller number, in this case it just caps the percent of how fast were moving into the direction of goal_vel
					new_velocity.y = target_y
					#give it to daddy physicsserver und keep it awake so it can finish its job
					PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, new_velocity)
					PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, real_ang.lerp(align_ang, minf(delta * slippy_blend_speed, 1.0)))
					PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_SLEEPING, false)
				else:
					PhysicsServer3D.body_set_param(bodies[index], PhysicsServer3D.BODY_PARAM_FRICTION, block_phys_friction)


			elif block_flight_data.has(bodies[index]):
				PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, real_ang.lerp(align_ang, minf(delta * air_align_blend_speed, 1.0)))
				var data = block_flight_data[bodies[index]]
				if body_transform.origin.distance_to(expected_pos) > VPhysics.homing_missflight_tolerance:
					print("[MULTI MESH MANAGER] Homing misflight detected! Adjusting velocity.")
					var new_velocity = VPhysics.calc_pos_master(body_transform.origin, real_vel, terrain, voxel_tool)
					if new_velocity.found:
						if Vector2(real_vel.x, real_vel.z).length() > 0.25 and (real_vel.x * new_velocity.velocity.x + real_vel.z * new_velocity.velocity.z) < 0.0:
							print("[MULTI MESH MANAGER] Keeping natural momentum (no reverse/valid trajectory).")
							block_flight_data.erase(bodies[index])
						else:
							PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, new_velocity.velocity)
							data["start_pos"] = body_transform.origin
							data["velocity"] = new_velocity.velocity
							data["target_pos"] = new_velocity.target_pos
							data["elapsed"] = 0.0
					else:
						print("[MULTI MESH MANAGER] No valid trajectory found during homing misflight adjustment.")
						block_flight_data.erase(bodies[index])
				data["elapsed"] += delta #just like a cheaper stopwatch (down here becuz we first need to let physcs process do its things, or else we will get outdated parameters)

			mmi2.multimesh.set_instance_transform(index, body_transform)
			# Godot's PhysicsServer3D doesn't have separate functions like 'body_is_sleeping()' or 'body_get_position()', because the devs were lazy (ofc).
			# Instead, it uses one universal query function: 'body_get_state(who, what_to_check)'.
			# 1st param: Which physics body (bodies[index])
			# 2nd param: What state to check (e.g. BODY_STATE_TRANSFORM or BODY_STATE_SLEEPING)
			var sleeping = PhysicsServer3D.body_get_state(bodies[index], PhysicsServer3D.BODY_STATE_SLEEPING)
			if (age_in_ms > sleep_tolerancy_ms and sleeping) or (age_in_ms > max_phys_block_age_ms and real_vel.length() < 0.2): #sleeping means Vector3.ZERO, just in a low level PhysicsServer3D Language/if the block is older than 4 secs and not moving then well just force it into the voxel grid idfc im not gonna make it fancier its 2:29 AM fuck me
				if age_in_ms <= max_phys_block_age_ms and voxel_tool.get_voxel(voxel_pos + Vector3i.DOWN) == 0:
					PhysicsServer3D.body_set_state(bodies[index], PhysicsServer3D.BODY_STATE_SLEEPING, false)
					continue

				print("[MULTI MESH MANAGER] Block at index ", index, " for block ID ", block_id, " is not moving. Snapping to voxel grid.")

				# Sort out stuff
				block_birth_date.erase(bodies[index])
				block_flight_data.erase(bodies[index])
				blast_bodies.erase(bodies[index])
				PhysicsServer3D.free_rid(bodies[index]) # Free the RID to avoid memory leaks
				bodies.remove_at(index) # Remove the body from the array
				mmi2.multimesh.visible_instance_count -= 1 # Decrease the visible instance count
				if multiplayer.is_server() and voxel_pos.y > -160 and voxel_tool.get_voxel(voxel_pos) == 0 and voxel_tool.get_voxel(voxel_pos + Vector3i.DOWN) != 0:
					Net.server_function("change_block_forwarder", [voxel_pos, block_id]) #voxelterrain as a host shares it's progress/deletions with every client


@rpc("authority", "reliable")
func _spb_on_client(block_id: int, position: Vector3) -> void:
	spb(block_id, position)


func _exit_tree() -> void: #to avoid RID leaks, we just kill the RID thingy when a thingy exits the tree
	if shared_shape.is_valid():
		PhysicsServer3D.free_rid(shared_shape)
