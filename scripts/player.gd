extends CharacterBody3D

@export var SPEED = 4.317
@export var auto_jump_cooldown = 0.3
@export var JUMP_VELOCITY = 6.42
@export var mouse_sensitivity: float = 0.002
@export var temp_block_id_to_place: int = 8

@onready var terrain = get_parent().get_node_or_null("VoxelTerrain") #zieht sich die voxel terrain node und ist fine wenn er null kriegt
@onready var camera_3d: Camera3D = $Camera3D
@onready var voxel_viewer: VoxelViewer = $VoxelViewer
@onready var voxel_tool : VoxelTool = terrain.get_voxel_tool()
@onready var block_interactor: BlockInteractor = $Interactor
@onready var bi: BlockInteractor = $Interactor

var current_speed
var jump_cooldown: float = 0.0
var _first_tick: bool = true

# Video-Worktree extras (TNT / Hydrogen Bomb / Fly Cam / Shake / minimal HUD)
var fly_mode: bool = false
var slowmo_enabled: bool = false
var _shake_strength: float = 0.0
var _shake_time: float = 0.0
var _shake_duration: float = 0.0
var _hud_layer: CanvasLayer
var _hud_label: Label
var _cam_base_pos: Vector3 = Vector3.ZERO
var _shake_rng := RandomNumberGenerator.new()

func _enter_tree() -> void:
	var auth_id = name.to_int()
	set_multiplayer_authority(auth_id) #gives each player authority over the correct character.
	print("[PLAYER '", name, "'] _enter_tree: Setting authority to ", auth_id, " | Local peer ID is: ", multiplayer.get_unique_id())
	if multiplayer.is_server() and auth_id != 1:#This does not cancel each other out because the multiplayer.is_server() checks if you are the machine that pressed the host button, and remember our game is host authoritative so we control and have access to every node. And then we check with auth_id if the current node is not the host, so we can do TeamViewer type shit and control the other player's VoxelViewer.
		$VoxelViewer.set_network_peer_id(auth_id) #You just have to use the function because I guess `zylann.voxel` is just built like that and feels like a C++ quirk of `zylann.voxel`.
		$VoxelViewer.requires_data_block_notifications = true


func _ready() -> void:
	print("[PLAYER '", name, "'] _ready: Node Authority is ", get_multiplayer_authority(), " | is_multiplayer_authority()? ", is_multiplayer_authority(), " | Position: ", global_position)
	if terrain: #wenn er einen terrain findet/wenn terrain fine ist
		print("[PLAYER '", name, "'] Waiting for terrain to mesh at ", global_position, "...")
		set_physics_process(false)
		while not terrain.is_area_meshed(AABB(terrain.to_local(global_position) - Vector3(1, 2, 1), Vector3(2, 2, 2))): #hier braucht man warum auch immer diesen crazy shit we mit to local weil wir unsere welt ja in der transform auf 0.25 haben. und mit dem vecor minus ding type shit da das ist für die AABB, wo die spawnen soll und checken soll
			await get_tree().process_frame #ALLES WAS IN READY UNTER DIESER SCHLEIFE STEHT SKIPPEN
		print("[PLAYER '", name, "'] Terrain meshed! Resuming physics process.")
		set_physics_process(true)
	if is_multiplayer_authority():
		print("[PLAYER '", name, "'] Making Camera3D current because we have authority.")
		camera_3d.make_current()
		$CSGMesh3D.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_cam_base_pos = camera_3d.position
		_shake_rng.randomize()
		_build_video_hud()
		_update_video_hud()
	else:
		print("[PLAYER '", name, "'] Skipping Camera3D because we do NOT have authority.")


func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		if _first_tick:
			_first_tick = false
			print("[PLAYER '", name, "'] Physics process is actively running!")
		if Input.is_action_just_pressed("esc"):
			toggle_mm()
		if _shake_time > 0.0:
			_shake_time = maxf(0.0, _shake_time - delta)
			var p: float = _shake_time / maxf(0.001, _shake_duration)
			var mag: float = _shake_strength * p * p * 0.22
			camera_3d.position = _cam_base_pos + Vector3(
				_shake_rng.randf_range(-mag, mag),
				_shake_rng.randf_range(-mag, mag),
				_shake_rng.randf_range(-mag * 0.5, mag * 0.5)
			)
		else:
			camera_3d.position = _cam_base_pos

		if fly_mode:
			var fdir := Input.get_vector("a", "d", "w", "s")
			var move_dir := (transform.basis * Vector3(fdir.x, 0, fdir.y)).normalized()
			var fspeed: float = SPEED * (3.6 if Input.is_action_pressed("shift") else 1.8)
			velocity.x = move_dir.x * fspeed
			velocity.z = move_dir.z * fspeed
			var vy: float = 0.0
			if Input.is_action_pressed("space"):
				vy += 1.0
			if Input.is_physical_key_pressed(KEY_CTRL):
				vy -= 1.0
			velocity.y = vy * fspeed
			move_and_slide()
			return

		# Add the gravity.
		if not is_on_floor():
			velocity += get_gravity() * delta
		# Handle jump.
		if Input.is_action_just_pressed("space") and is_on_floor(): #you can still jump faster than that by murdering ur spacebar
			velocity.y = JUMP_VELOCITY
		if jump_cooldown > 0.0: #Läuft die Stoppuhr gerade noch?
			jump_cooldown -= delta #Ziehe die vergangene Zeit (0,016s) von der Restzeit ab.
		if Input.is_action_pressed("space") and is_on_floor() and jump_cooldown <= 0.0:
			velocity.y = JUMP_VELOCITY
			jump_cooldown = auto_jump_cooldown
		# Get the input direction.
		var input_dir := Input.get_vector("a", "d", "w", "s")
		var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		# 1. ZUERST den Speed für diesen Frame festlegen (bevor bewegt oder gebremst wird!)
		current_speed = SPEED
		if Input.is_action_pressed("shift"):
			current_speed = SPEED * 1.3 # Setzt den Sprint-Speed sauber fest
		# 2. JETZT die Bewegung berechnen
		if direction:
			velocity.x = direction.x * current_speed
			velocity.z = direction.z * current_speed
		else:
			velocity.x = move_toward(velocity.x, 0, current_speed)
			velocity.z = move_toward(velocity.z, 0, current_speed)
		move_and_slide()

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera_3d.rotate_x(-event.relative.y * mouse_sensitivity)
		camera_3d.rotation.x = clamp(camera_3d.rotation.x, -PI/2, PI/2) #clamped halt die rotation um x rum die hälfte von PI (180) auf beiden seiten
	if Input.is_action_just_pressed("break block"):
		bi.request_delete_block()
	if Input.is_action_just_pressed("loose_block"):
		var voxel_result = bi.pick_block()
		if voxel_result:
			Net.server_function("loose_block2",[voxel_result.position] )
	if Input.is_action_just_pressed("add_block"):
		bi.request_place_block(temp_block_id_to_place)

	if event is InputEventKey and event.pressed and not event.echo:
		var exp_mgr = get_parent().get_node_or_null("ExplosionManager")
		match event.physical_keycode:
			KEY_1:
				temp_block_id_to_place = 1
				_update_video_hud()
			KEY_2:
				temp_block_id_to_place = 8
				_update_video_hud()
			KEY_3:
				temp_block_id_to_place = 9
				_update_video_hud()
			KEY_C:
				fly_mode = not fly_mode
				velocity = Vector3.ZERO
				_update_video_hud()
			KEY_V:
				if exp_mgr:
					exp_mgr.toggle_smoke()
					_update_video_hud()
			KEY_B:
				slowmo_enabled = not slowmo_enabled
				Engine.time_scale = 0.35 if slowmo_enabled else 1.0
				_update_video_hud()
			KEY_H:
				if _hud_layer:
					_hud_layer.visible = not _hud_layer.visible
			KEY_F:
				if exp_mgr:
					var hit = bi.pick_block(10.0)
					if hit and exp_mgr.ignite_at_voxel(hit.position):
						pass
					elif temp_block_id_to_place == 8:
						var forward: Vector3 = -camera_3d.global_transform.basis.z
						exp_mgr.throw_primed_tnt(camera_3d.global_position + forward * 0.9, forward)
					elif temp_block_id_to_place == 9:
						var forward: Vector3 = -camera_3d.global_transform.basis.z
						if hit:
							exp_mgr.spawn_primed_hbomb_at(exp_mgr.voxel_to_world(hit.previous_position), 2.3)
						else:
							exp_mgr.spawn_primed_hbomb_at(camera_3d.global_position + forward * 3.0, 2.3)
			KEY_G:
				if exp_mgr:
					exp_mgr.ignite_all_placed()
			KEY_T:
				if exp_mgr:
					var hit = bi.pick_block(160.0)
					if hit:
						exp_mgr.spawn_airdrop_hbomb(exp_mgr.voxel_to_world(hit.previous_position))
					else:
						var forward: Vector3 = -camera_3d.global_transform.basis.z
						exp_mgr.spawn_airdrop_hbomb(global_position + Vector3(forward.x, 0, forward.z).normalized() * 32.0)


func add_camera_shake(strength: float, duration: float) -> void:
	if strength >= _shake_strength or _shake_time <= 0.0:
		_shake_strength = strength
		_shake_duration = duration
		_shake_time = duration


func _build_video_hud() -> void:
	_hud_layer = CanvasLayer.new()
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.72)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	panel.add_theme_stylebox_override("panel", sb)

	_hud_label = Label.new()
	_hud_label.add_theme_font_size_override("font_size", 14)
	_hud_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	panel.add_child(_hud_label)
	margin.add_child(panel)
	_hud_layer.add_child(margin)
	add_child(_hud_layer)


func _update_video_hud() -> void:
	if not _hud_label:
		return
	var sel: String = "Grass"
	if temp_block_id_to_place == 8:
		sel = "TNT"
	elif temp_block_id_to_place == 9:
		sel = "H-BOMB"
	var fly_txt: String = "AN" if fly_mode else "AUS"
	var slow_txt: String = "0.35x" if slowmo_enabled else "1x"
	var exp_mgr = get_parent().get_node_or_null("ExplosionManager")
	var smoke_txt: String = "AN" if (exp_mgr == null or exp_mgr.smoke_enabled) else "AUS"
	_hud_label.text = "[1] Grass [2] TNT [3] H-Bomb (%s) | [RMB] Setzen [F] Zünden [G] Alle [T] Air-Drop [V] Wolken:%s [B] Speed:%s [C] Fly:%s [H] HUD" % [sel, smoke_txt, slow_txt, fly_txt]





func toggle_mm():
	if Input.is_action_just_pressed("esc"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: #input mouse mode is the actual var we can read this from
			Input.mouse_mode = Input.MOUSE_MODE_CONFINED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		print("[PLAYER '", name, "'] Mouse mode toggled to: ", Input.mouse_mode)
