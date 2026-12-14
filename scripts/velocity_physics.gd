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
static var min_homing_flight_time: float = 0.15
static var fancy_spin: bool = false #true meas the topside of the block will always land on the top
static var spin_speed: float = 10
static var spin_tolerancy: float = 0.3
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
		if last_free_time >= min_homing_flight_time and voxel_tool.get_voxel(final_voxel_position + Vector3i.DOWN) != 0:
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

#TODO MAKE THAT ONLY THE CORRECT SIDE FACES UPWARDS (save for when adding textures to each block, switching it on or off with an export var would be cool aswell)
static func _nearest_axis(arrow: Vector3) -> Vector3:
	if absf(arrow.x) >= absf(arrow.y) and absf(arrow.x) >= absf(arrow.z): #absf means absolute float wich makes just any number a positive float
		return Vector3(sign(arrow.x), 0, 0) #sign function just looks the number if the number has a - then it replaced that number with a -1 if the number has a + in front of it it replaced the number with a +1 (OUR NEW ARROWS)
	if absf(arrow.y) >= absf(arrow.x) and absf(arrow.y) >= absf(arrow.z):
		return Vector3(0, sign(arrow.y), 0)
	if absf(arrow.z) >= absf(arrow.x) and absf(arrow.z) >= absf(arrow.y):
		return Vector3(0, 0, sign(arrow.z))
	return Vector3.UP #this should never happen but just in case it does, we return a up vector so the game doesnt crash, just in case putting a zero there would be faulty aswell



static func align_angular_velocity(current_basis: Basis) -> Vector3:
	#1 only in special cases when the thingy lies cracky and doesnt just use a fixed Vector.UP (so a fancy spin)
	if fancy_spin and current_basis.y.dot(Vector3.UP) <= spin_tolerancy:
		var upright_spin = current_basis.y.cross(Vector3.UP)
		if upright_spin.length() < 0.1:
			upright_spin = current_basis.x # bei genau 180 Grad einmal seitlich anschubsen
		return upright_spin * spin_speed
	#2. Where should the top point?
	var target_up: Vector3
	if fancy_spin:
		target_up = Vector3.UP #always look up
	else:
		target_up = _nearest_axis(current_basis.y) #we give him one arrow wich is 3 numbers x y and z each one has a float from 0-1 we technicly only need 2 arrows, because when the voxel is flat down the one number sais 1 aswell alrhough it isnt the correct way up because it is still straight

	#3 where should the right side go
	# .dot() misst die Überlappung von Nase (target_up) & Flügel (block_side),
	# damit diese Zeile aus 2 Pfeilen einen sauberen 90°-Pfeil ohne falsche Null macht.
	# das brauch man dafür: stell man sich vor der pilot hat mies bock auf fassrollen aber er fliegt dabei perfekt grade bei einem einzigen pfeil könnte man das nicht merken
	# da ja der eine perfekt grade ist und somit perfekt in die mitte zeigt und somit keine veränderung zeit, packt man aber nun einen woanders rausguckenden pfeil dran  und klatschen dem
	# zu einem haben wir die falschen null values draussen und wir wissen ganz die die basis also die rotation vom flugzeug (arme passagiere in der a380)
	var block_side = current_basis.x #hier ist x einfach einene pfeil der woanders rausguckt damit man eben alles abdeckt
	block_side = block_side - target_up * block_side.dot(target_up)

	var target_right = _nearest_axis(block_side)

	#4 missing 3rd side and spin everything
	var target_forward = target_right.cross(target_up)
	var spinn_needed: Vector3 = (
		current_basis.x.cross(target_right) # how much we need to spin to reach our target right, which is a 0 or an 1 (cross calculates how much we gotta spin :3 its ez lol)
		+ current_basis.y.cross(target_up)
		+ current_basis.z.cross(target_forward)
	)
	return spinn_needed * (spin_speed * 0.5) # times 0.5 so we can get the average :3
