# NOTICE (video/tnt-nuke branch only):
# This file (and the accompanying TNT / H-Bomb / scorch assets & hooks) is
# AI-generated without the author's supervision, strictly for a few seconds in a
# video. There is currently no intended use case in FLUX itself and it is not
# meant to be merged into main.

class_name ExplosionManager
extends Node3D

const TNT_BLOCK_ID: int = 8
const HBOMB_BLOCK_ID: int = 9
const SCORCH_BLOCK_ID: int = 10
const BEDROCK_BLOCK_ID: int = 7
const BEDROCK_Y: int = -160

const TNT_RADIUS: int = 8
const HBOMB_RADIUS: int = 28

@export var tnt_radius: int = 8
@export var hbomb_radius: int = 28
@export var hbomb_y_squash: float = 1.75
@export var tnt_blast_force_min: float = 18.0
@export var tnt_blast_force_max: float = 42.0
@export var hbomb_blast_force_min: float = 36.0
@export var hbomb_blast_force_max: float = 105.0
@export var rigidbodies_per_frame: int = 2000
@export var smoke_enabled: bool = true

const MAT_TNT = preload("res://scenes/blocks/materials/tnt.tres")
const MAT_HBOMB = preload("res://scenes/blocks/materials/hbomb.tres")
const MAT_SCORCH = preload("res://scenes/blocks/materials/scorch.tres")

const SFX_FUSE = preload("res://assets/video_tnt/sfx/fuse.wav")
const SFX_BEEP = preload("res://assets/video_tnt/sfx/beep.wav")
const SFX_WHISTLE = preload("res://assets/video_tnt/sfx/whistle.wav")
const SFX_TNT_BOOM = preload("res://assets/video_tnt/sfx/tnt_boom.wav")
const SFX_NUKE_BOOM = preload("res://assets/video_tnt/sfx/nuke_boom.wav")

var terrain: VoxelTerrain
var voxel_tool: VoxelTool
var multi_mesh_manager: Node3D

var placed_tnt: Dictionary = {}
var placed_hbomb: Dictionary = {}
var active_primed: Dictionary = {}

var _debris_queue: Array[Dictionary] = []
var _primed_tnts: Array[Dictionary] = []
var _primed_hbombs: Array[Dictionary] = []
var _airdrops: Array[Dictionary] = []
var _mushroom_clouds: Array[Dictionary] = []
var _smoke_nodes: Array[Node3D] = []
var _flash_waves: Array[Dictionary] = []

var _flash_layer: CanvasLayer
var _flash_rect: ColorRect
var _flash_alpha: float = 0.0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	terrain = get_parent().get_node_or_null("VoxelTerrain") as VoxelTerrain
	if terrain:
		voxel_tool = terrain.get_voxel_tool()
	multi_mesh_manager = get_parent().get_node_or_null("MultiMeshManager") as Node3D

	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = 50
	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(0.95, 0.99, 1.0, 0.0)
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_layer.add_child(_flash_rect)
	add_child(_flash_layer)


func register_block_placed(pos: Vector3i, block_id: int) -> void:
	if block_id == TNT_BLOCK_ID:
		placed_tnt[pos] = true
		placed_hbomb.erase(pos)
	elif block_id == HBOMB_BLOCK_ID:
		placed_hbomb[pos] = true
		placed_tnt.erase(pos)
	else:
		placed_tnt.erase(pos)
		placed_hbomb.erase(pos)


func register_block_removed(pos: Vector3i) -> void:
	placed_tnt.erase(pos)
	placed_hbomb.erase(pos)


func voxel_to_world(vpos: Vector3i) -> Vector3:
	return terrain.to_global(Vector3(vpos) + Vector3(0.5, 0.5, 0.5))


func world_to_voxel(wpos: Vector3) -> Vector3i:
	return Vector3i(terrain.to_local(wpos).floor())


func ignite_at_voxel(pos: Vector3i) -> bool:
	if not voxel_tool:
		return false
	var block_id: int = voxel_tool.get_voxel(pos)
	if block_id == TNT_BLOCK_ID:
		prime_tnt(pos, 1.65)
		return true
	elif block_id == HBOMB_BLOCK_ID:
		prime_hbomb(pos, 2.3)
		return true
	return false


func ignite_all_placed() -> int:
	var count: int = 0
	var tnt_list: Array = placed_tnt.keys().duplicate()
	var hb_list: Array = placed_hbomb.keys().duplicate()

	for pos in tnt_list:
		if voxel_tool.get_voxel(pos) == TNT_BLOCK_ID:
			prime_tnt(pos, 0.9 + _rng.randf_range(0.0, 0.95))
			count += 1
		else:
			placed_tnt.erase(pos)

	for pos in hb_list:
		if voxel_tool.get_voxel(pos) == HBOMB_BLOCK_ID:
			prime_hbomb(pos, 2.1 + _rng.randf_range(0.0, 0.35))
			count += 1
		else:
			placed_hbomb.erase(pos)

	return count


func throw_primed_tnt(origin_world: Vector3, dir: Vector3) -> void:
	var vpos: Vector3i = world_to_voxel(origin_world)
	var vel: Vector3 = dir.normalized() * 8.5 + Vector3(0, 3.8, 0)
	_spawn_primed_tnt_entity(origin_world, vpos, 1.8, vel, false)


func spawn_primed_hbomb_at(world_pos: Vector3, countdown: float = 2.2) -> void:
	var vpos: Vector3i = world_to_voxel(world_pos)
	_spawn_primed_hbomb_entity(world_pos, vpos, countdown, false)


func prime_tnt(pos: Vector3i, fuse_time: float = 1.6, launch_vel: Vector3 = Vector3.ZERO) -> void:
	if active_primed.has(pos):
		return
	placed_tnt.erase(pos)
	if voxel_tool and voxel_tool.get_voxel(pos) == TNT_BLOCK_ID:
		voxel_tool.set_voxel(pos, 0)
	active_primed[pos] = true
	var wpos: Vector3 = voxel_to_world(pos)
	var vel: Vector3 = launch_vel
	if vel == Vector3.ZERO:
		vel = Vector3(_rng.randf_range(-1.4, 1.4), 3.6, _rng.randf_range(-1.4, 1.4))
	_spawn_primed_tnt_entity(wpos, pos, fuse_time, vel, true)


func prime_hbomb(pos: Vector3i, countdown: float = 2.3) -> void:
	if active_primed.has(pos):
		return
	placed_hbomb.erase(pos)
	if voxel_tool and voxel_tool.get_voxel(pos) == HBOMB_BLOCK_ID:
		voxel_tool.set_voxel(pos, 0)
	active_primed[pos] = true
	var wpos: Vector3 = voxel_to_world(pos)
	_spawn_primed_hbomb_entity(wpos, pos, countdown, true)


func spawn_airdrop_hbomb(target_world_pos: Vector3) -> void:
	if not terrain:
		return
	var start_pos: Vector3 = target_world_pos + Vector3(0, 72.0, 0)
	var bomb: Node3D = _build_hbomb_warhead_mesh(2.4)
	bomb.global_position = start_pos
	# Point nosecone straight down
	bomb.rotation_degrees = Vector3(180, 0, 0)
	add_child(bomb)

	# Glowing plasma trail behind falling bomb
	var trail := _make_ember_particles(Color(0.35, 0.9, 1.0), 80, 0.7, 0.28, 4.0, Vector3(0, 4.0, 0))
	trail.position = Vector3(0, -1.1, 0)
	bomb.add_child(trail)

	# Huge ground target ring so viewer sees exactly where it lands
	var target_ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 4.2
	torus.outer_radius = 4.7
	torus.rings = 40
	torus.ring_segments = 12
	target_ring.mesh = torus
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.25, 0.95, 1.0, 0.85)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.emission_enabled = true
	rmat.emission = Color(0.2, 0.9, 1.0)
	rmat.emission_energy_multiplier = 3.5
	target_ring.material_override = rmat
	target_ring.global_position = target_world_pos + Vector3(0, 0.2, 0)
	target_ring.scale = Vector3(1.0, 0.14, 1.0)
	add_child(target_ring)

	var sfx := _play_sfx_3d(SFX_WHISTLE, start_pos, 6.0, 220.0)
	if sfx:
		sfx.reparent(bomb)

	_airdrops.append({
		"node": bomb,
		"ring": target_ring,
		"ring_mat": rmat,
		"target_y": target_world_pos.y + 0.5,
		"target_pos": target_world_pos,
		"vel_y": -14.0,
		"elapsed": 0.0,
	})


func _spawn_primed_tnt_entity(wpos: Vector3, key_pos: Vector3i, fuse_time: float, vel: Vector3, track_key: bool) -> void:
	var body := RigidBody3D.new()
	body.mass = 1.0
	body.continuous_cd = true
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(0.49, 0.49, 0.49)
	col.shape = box_shape
	body.add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.5, 0.5)
	mesh_inst.mesh = bm
	mesh_inst.material_override = MAT_TNT
	body.add_child(mesh_inst)

	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.98, 0.92)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.9, 0.72)
	flash_mat.emission_energy_multiplier = 3.2

	var sparks := _make_ember_particles(Color(1.0, 0.65, 0.15), 24, 0.35, 0.07, 1.8, Vector3(0, 2.2, 0))
	sparks.position = Vector3(0, 0.28, 0)
	body.add_child(sparks)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.15)
	light.light_energy = 1.4
	light.omni_range = 4.5
	body.add_child(light)

	add_child(body)
	body.global_position = wpos
	body.linear_velocity = vel
	body.angular_velocity = Vector3(_rng.randf_range(-2.2, 2.2), _rng.randf_range(-2.2, 2.2), _rng.randf_range(-2.2, 2.2))

	_play_sfx_3d(SFX_FUSE, wpos, -1.0, 35.0)

	_primed_tnts.append({
		"body": body,
		"mesh": mesh_inst,
		"flash_mat": flash_mat,
		"light": light,
		"key_pos": key_pos,
		"track_key": track_key,
		"elapsed": 0.0,
		"fuse": fuse_time,
	})


func _spawn_primed_hbomb_entity(wpos: Vector3, key_pos: Vector3i, countdown: float, track_key: bool) -> void:
	var bomb: Node3D = _build_hbomb_warhead_mesh(1.55)
	# Rest cleanly upright on the ground/voxel position
	bomb.global_position = wpos + Vector3(0, 0.95, 0)
	add_child(bomb)

	var light := OmniLight3D.new()
	light.light_color = Color(0.28, 0.9, 1.0)
	light.light_energy = 2.5
	light.omni_range = 12.0
	light.position = Vector3(0, 0.2, 0)
	bomb.add_child(light)

	# Inward energy spark aura
	var aura := _make_ember_particles(Color(0.35, 0.95, 1.0), 42, 0.55, 0.09, 2.8, Vector3(0, 1.5, 0))
	bomb.add_child(aura)

	_primed_hbombs.append({
		"node": bomb,
		"light": light,
		"core_mat": bomb.get_meta("core_mat"),
		"key_pos": key_pos,
		"track_key": track_key,
		"base_pos": bomb.global_position,
		"elapsed": 0.0,
		"fuse": countdown,
		"next_beep": 0.0,
	})


func _build_hbomb_warhead_mesh(scale_factor: float) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * scale_factor

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.22, 0.25, 0.29)
	metal_mat.metallic = 0.82
	metal_mat.roughness = 0.30

	var hazard_mat := StandardMaterial3D.new()
	hazard_mat.albedo_texture = MAT_HBOMB.albedo_texture
	hazard_mat.metallic = 0.55
	hazard_mat.roughness = 0.38
	hazard_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(0.45, 0.95, 1.0)
	core_mat.emission_enabled = true
	core_mat.emission = Color(0.25, 0.9, 1.0)
	core_mat.emission_energy_multiplier = 4.5
	root.set_meta("core_mat", core_mat)

	var fin_mat := StandardMaterial3D.new()
	fin_mat.albedo_color = Color(0.92, 0.68, 0.08)
	fin_mat.metallic = 0.35
	fin_mat.roughness = 0.45

	# Main armored cylinder body
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.36
	cyl.height = 1.05
	cyl.radial_segments = 16
	body.mesh = cyl
	body.material_override = hazard_mat
	root.add_child(body)

	# Domed nosecone
	var nose := MeshInstance3D.new()
	var nose_mesh := SphereMesh.new()
	nose_mesh.radius = 0.34
	nose_mesh.height = 0.56
	nose_mesh.radial_segments = 16
	nose_mesh.rings = 10
	nose.mesh = nose_mesh
	nose.material_override = metal_mat
	nose.position = Vector3(0, 0.52, 0)
	root.add_child(nose)

	# Tail cap
	var tail := MeshInstance3D.new()
	var tail_mesh := CylinderMesh.new()
	tail_mesh.top_radius = 0.36
	tail_mesh.bottom_radius = 0.18
	tail_mesh.height = 0.36
	tail_mesh.radial_segments = 16
	tail.mesh = tail_mesh
	tail.material_override = metal_mat
	tail.position = Vector3(0, -0.68, 0)
	root.add_child(tail)

	# Glowing Cherenkov fusion core torus ring
	var core := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.30
	torus.outer_radius = 0.40
	torus.rings = 24
	torus.ring_segments = 12
	core.mesh = torus
	core.material_override = core_mat
	core.position = Vector3(0, 0.08, 0)
	root.add_child(core)

	# 4 bold yellow tail fins
	for i in range(4):
		var fin := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.42, 0.32)
		fin.mesh = bm
		fin.material_override = fin_mat
		var angle: float = float(i) * (PI * 0.5)
		fin.position = Vector3(sin(angle) * 0.36, -0.58, cos(angle) * 0.36)
		fin.rotation.y = angle
		root.add_child(fin)

	return root


func toggle_smoke() -> bool:
	smoke_enabled = not smoke_enabled
	for c in _mushroom_clouds:
		var root: Node3D = c["root"]
		if is_instance_valid(root):
			root.visible = smoke_enabled
	for i in range(_smoke_nodes.size() - 1, -1, -1):
		var s: Node3D = _smoke_nodes[i]
		if is_instance_valid(s):
			s.visible = smoke_enabled
		else:
			_smoke_nodes.remove_at(i)
	return smoke_enabled


func _detonate_tnt(world_pos: Vector3) -> void:
	var center_vpos: Vector3i = world_to_voxel(world_pos)
	_play_sfx_3d(SFX_TNT_BOOM, world_pos, 5.0, 120.0)
	_apply_camera_shake(world_pos, 0.9, 0.55, 45.0)

	# 1-to-1: EVERY destroyed voxel becomes a real MultiMeshManager RigidBody!
	_excavate_and_blast(center_vpos, world_pos, maxi(3, tnt_radius), 1.0, false)

	# Punchy flash + optional smoke burst
	_spawn_flash_wave(world_pos, 6.2, 0.36, Color(1.0, 0.72, 0.25), 14.0, 18.0)

	if smoke_enabled:
		var smoke := _make_smoke_burst(Color(0.22, 0.20, 0.19, 0.88), 26, 1.8, 0.75, 4.8)
		smoke.global_position = world_pos
		add_child(smoke)
		_smoke_nodes.append(smoke)
		_auto_free(smoke, 3.0)

	var fire := _make_ember_particles(Color(1.0, 0.55, 0.12), 45, 0.75, 0.14, 9.5, Vector3(0, -10.0, 0))
	fire.global_position = world_pos
	fire.one_shot = true
	fire.explosiveness = 0.95
	add_child(fire)
	_auto_free(fire, 1.5)


func _detonate_hbomb(world_pos: Vector3) -> void:
	var center_vpos: Vector3i = world_to_voxel(world_pos)
	_play_sfx_global(SFX_NUKE_BOOM, 7.0)
	_apply_camera_shake(world_pos, 3.0, 4.4, 320.0)

	# Blinding cyan-white screen flash
	_flash_alpha = 1.0

	# Massive supersonic condensation dome + ground Mach ring + sky-blasting light
	_spawn_flash_wave(world_pos, 95.0, 1.35, Color(0.88, 0.96, 1.0), 220.0, 220.0)
	_spawn_mach_ring(world_pos, 150.0, 2.5, Color(1.0, 0.92, 0.75))

	# 1-to-1 TRUE PHYSICS: EVERY. SINGLE. DESTROYED. VOXEL. becomes a real MultiMeshManager RigidBody!
	_excavate_and_blast(center_vpos, world_pos, maxi(10, hbomb_radius), maxf(1.0, hbomb_y_squash), true)

	# Colossal multi-layered mushroom cloud (respects [V] smoke toggle!)
	if smoke_enabled:
		_spawn_mushroom_cloud(world_pos)


func _spawn_flash_wave(world_pos: Vector3, max_radius: float, duration: float, color: Color, light_energy: float, light_range: float) -> void:
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 28
	sm.rings = 16
	dome.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	dome.material_override = mat
	dome.global_position = world_pos
	dome.scale = Vector3.ONE * 0.5
	add_child(dome)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = light_energy
	light.omni_range = light_range
	light.global_position = world_pos + Vector3(0, 1.2, 0)
	add_child(light)

	_flash_waves.append({
		"node": dome,
		"mat": mat,
		"light": light,
		"elapsed": 0.0,
		"duration": duration,
		"max_radius": max_radius,
		"max_energy": light_energy,
		"base_color": color,
		"is_ring": false,
	})


func _spawn_mach_ring(world_pos: Vector3, max_radius: float, duration: float, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 16
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.72)
	ring.material_override = mat
	ring.global_position = world_pos + Vector3(0, 0.8, 0)
	ring.scale = Vector3(1.0, 0.35, 1.0)
	add_child(ring)

	_flash_waves.append({
		"node": ring,
		"mat": mat,
		"light": null,
		"elapsed": 0.0,
		"duration": duration,
		"max_radius": max_radius,
		"max_energy": 0.0,
		"base_color": color,
		"is_ring": true,
	})


func _spawn_mushroom_cloud(world_pos: Vector3) -> void:
	var cloud_root := Node3D.new()
	cloud_root.global_position = world_pos
	add_child(cloud_root)

	# 1. Incandescent rising fireball core
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.96, 0.72)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.85, 0.45)
	core_mat.emission_energy_multiplier = 6.5
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.roughness = 0.95

	var fireball := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 1.0
	fm.height = 2.0
	fm.radial_segments = 24
	fm.rings = 16
	fireball.mesh = fm
	fireball.material_override = core_mat
	fireball.position = Vector3(0, 2.0, 0)
	fireball.scale = Vector3.ONE * 3.0
	cloud_root.add_child(fireball)

	# Dynamic warm fireball light illuminating the crater & cloud undersides
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.62, 0.25)
	fire_light.light_energy = 42.0
	fire_light.omni_range = 85.0
	fire_light.position = Vector3(0, 6.0, 0)
	cloud_root.add_child(fire_light)

	# 2. Mushroom cap (16 overlapping billowing torus puffs)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.95, 0.72, 0.48)
	cap_mat.emission_enabled = true
	cap_mat.emission = Color(1.0, 0.45, 0.12)
	cap_mat.emission_energy_multiplier = 2.8
	cap_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cap_mat.roughness = 0.98

	var cap_puffs: Array[Dictionary] = []
	var cap_count: int = 16
	for i in range(cap_count):
		var a: float = (float(i) / float(cap_count)) * TAU + _rng.randf_range(-0.1, 0.1)
		var puff := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 1.0
		pm.height = 1.85
		pm.radial_segments = 16
		pm.rings = 10
		puff.mesh = pm
		puff.material_override = cap_mat
		cloud_root.add_child(puff)
		cap_puffs.append({
			"node": puff,
			"angle": a,
			"radius_mult": _rng.randf_range(0.84, 1.16),
			"y_off": _rng.randf_range(-1.4, 1.8),
			"size_mult": _rng.randf_range(0.85, 1.32),
		})

	# Cap dome top (6 dense puffy spheres forming rounded anvil crown)
	for i in range(6):
		var a: float = (float(i) / 6.0) * TAU
		var puff := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 1.0
		pm.height = 1.8
		pm.radial_segments = 16
		pm.rings = 10
		puff.mesh = pm
		puff.material_override = cap_mat
		cloud_root.add_child(puff)
		cap_puffs.append({
			"node": puff,
			"angle": a,
			"radius_mult": _rng.randf_range(0.28, 0.56),
			"y_off": _rng.randf_range(3.0, 5.2),
			"size_mult": _rng.randf_range(1.15, 1.48),
		})

	# 3. Churning vertical stem column (14 puffy stacked spheres)
	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.32, 0.27, 0.24, 0.94)
	stem_mat.emission_enabled = true
	stem_mat.emission = Color(0.85, 0.35, 0.1)
	stem_mat.emission_energy_multiplier = 0.85
	stem_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stem_mat.roughness = 1.0

	var stem_puffs: Array[Dictionary] = []
	var stem_count: int = 14
	for i in range(stem_count):
		var puff := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 1.0
		pm.height = 1.9
		pm.radial_segments = 14
		pm.rings = 10
		puff.mesh = pm
		puff.material_override = stem_mat
		cloud_root.add_child(puff)
		stem_puffs.append({
			"node": puff,
			"t": float(i) / float(stem_count - 1),
			"offset": Vector3(_rng.randf_range(-0.9, 0.9), 0, _rng.randf_range(-0.9, 0.9)),
			"size_mult": _rng.randf_range(0.85, 1.25),
		})

	# 4. Crisp white Wilson condensation skirt around stem
	var wilson_mat := StandardMaterial3D.new()
	wilson_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wilson_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wilson_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.72)

	var wilson := MeshInstance3D.new()
	var w_torus := TorusMesh.new()
	w_torus.inner_radius = 0.62
	w_torus.outer_radius = 1.0
	w_torus.rings = 32
	w_torus.ring_segments = 14
	wilson.mesh = w_torus
	wilson.material_override = wilson_mat
	wilson.position = Vector3(0, 10.0, 0)
	cloud_root.add_child(wilson)

	# 5. Expanding ground dust wall (18 billowing puffs racing outward)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.albedo_color = Color(0.56, 0.49, 0.42, 0.85)
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.roughness = 1.0

	var dust_puffs: Array[Dictionary] = []
	var dust_count: int = 18
	for i in range(dust_count):
		var a: float = (float(i) / float(dust_count)) * TAU
		var puff := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 1.0
		pm.height = 1.65
		pm.radial_segments = 12
		pm.rings = 8
		puff.mesh = pm
		puff.material_override = dust_mat
		cloud_root.add_child(puff)
		dust_puffs.append({
			"node": puff,
			"angle": a,
			"size_mult": _rng.randf_range(0.85, 1.35),
		})

	# 6. Drifting glowing ember / ash fallout across the huge blast zone
	var fallout := _make_ember_particles(Color(1.0, 0.48, 0.14), 260, 10.5, 0.36, 18.0, Vector3(0, -2.4, 0))
	fallout.position = Vector3(0, 42.0, 0)
	fallout.one_shot = true
	fallout.explosiveness = 0.25
	var fmat := fallout.process_material as ParticleProcessMaterial
	fmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fmat.emission_box_extents = Vector3(48.0, 12.0, 48.0)
	cloud_root.add_child(fallout)

	_mushroom_clouds.append({
		"root": cloud_root,
		"fireball": fireball,
		"core_mat": core_mat,
		"fire_light": fire_light,
		"cap_puffs": cap_puffs,
		"cap_mat": cap_mat,
		"stem_puffs": stem_puffs,
		"stem_mat": stem_mat,
		"wilson": wilson,
		"wilson_mat": wilson_mat,
		"dust_puffs": dust_puffs,
		"dust_mat": dust_mat,
		"elapsed": 0.0,
		"duration": 18.5,
	})


func _process(delta: float) -> void:
	_update_screen_flash(delta)
	_update_primed_tnts(delta)
	_update_primed_hbombs(delta)
	_update_airdrops(delta)
	_flush_debris_queue()
	_update_flash_waves(delta)
	_update_mushroom_clouds(delta)


func _update_screen_flash(delta: float) -> void:
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 0.92)
		var eased: float = _flash_alpha * _flash_alpha
		_flash_rect.color = Color(0.95, 0.98, 1.0, eased * 0.92)


func _update_primed_tnts(delta: float) -> void:
	for i in range(_primed_tnts.size() - 1, -1, -1):
		var item: Dictionary = _primed_tnts[i]
		item["elapsed"] += delta
		var t: float = item["elapsed"]
		var fuse: float = item["fuse"]
		var body: RigidBody3D = item["body"]
		var mesh: MeshInstance3D = item["mesh"]
		var light: OmniLight3D = item["light"]

		var progress: float = clampf(t / fuse, 0.0, 1.0)
		var flash_freq: float = lerpf(6.0, 26.0, progress * progress)
		var is_white: bool = sin(t * flash_freq * PI) > 0.0
		mesh.material_override = item["flash_mat"] if is_white else MAT_TNT
		light.light_energy = 4.2 if is_white else 1.2

		# Classic TNT swell right before blowing up
		if progress > 0.78:
			var sw: float = lerpf(1.0, 1.28, (progress - 0.78) / 0.22)
			mesh.scale = Vector3.ONE * sw

		if t >= fuse:
			var boom_pos: Vector3 = body.global_position
			if item["track_key"]:
				active_primed.erase(item["key_pos"])
			body.queue_free()
			_primed_tnts.remove_at(i)
			_detonate_tnt(boom_pos)


func _update_primed_hbombs(delta: float) -> void:
	for i in range(_primed_hbombs.size() - 1, -1, -1):
		var item: Dictionary = _primed_hbombs[i]
		item["elapsed"] += delta
		var t: float = item["elapsed"]
		var fuse: float = item["fuse"]
		var node: Node3D = item["node"]
		var light: OmniLight3D = item["light"]
		var core_mat: StandardMaterial3D = item["core_mat"]

		var progress: float = clampf(t / fuse, 0.0, 1.0)
		# Rapidly vibrating warhead + rising Cherenkov glow
		var jitter: float = lerpf(0.0, 0.05, progress * progress)
		node.global_position = item["base_pos"] + Vector3(
			_rng.randf_range(-jitter, jitter),
			_rng.randf_range(-jitter * 0.5, jitter),
			_rng.randf_range(-jitter, jitter)
		)
		var pulse: float = 0.5 + 0.5 * sin(t * lerpf(8.0, 40.0, progress))
		core_mat.emission_energy_multiplier = lerpf(3.0, 14.0, progress * (0.6 + 0.4 * pulse))
		light.light_energy = lerpf(2.2, 18.0, progress * progress)

		# Accelerating countdown beeps
		if t >= item["next_beep"]:
			var pitch: float = lerpf(0.9, 2.15, progress)
			_play_sfx_3d(SFX_BEEP, node.global_position, 2.5, 65.0, pitch)
			item["next_beep"] = t + lerpf(0.45, 0.09, progress)

		if t >= fuse:
			var boom_pos: Vector3 = item["base_pos"]
			if item["track_key"]:
				active_primed.erase(item["key_pos"])
			node.queue_free()
			_primed_hbombs.remove_at(i)
			_detonate_hbomb(boom_pos)


func _update_airdrops(delta: float) -> void:
	for i in range(_airdrops.size() - 1, -1, -1):
		var item: Dictionary = _airdrops[i]
		var node: Node3D = item["node"]
		var ring: MeshInstance3D = item["ring"]
		var rmat: StandardMaterial3D = item["ring_mat"]

		item["elapsed"] += delta
		item["vel_y"] -= 38.0 * delta
		node.global_position.y += item["vel_y"] * delta
		node.rotation.y += delta * 2.4

		var pulse: float = 0.85 + 0.25 * sin(item["elapsed"] * 18.0)
		ring.scale = Vector3(pulse, 0.12, pulse)
		rmat.albedo_color.a = 0.55 + 0.4 * absf(sin(item["elapsed"] * 14.0))

		var impact: bool = node.global_position.y <= item["target_y"]
		if not impact and voxel_tool:
			var vp: Vector3i = world_to_voxel(node.global_position)
			if voxel_tool.get_voxel(vp) != 0:
				impact = true

		if impact:
			var boom_pos: Vector3 = node.global_position
			node.queue_free()
			ring.queue_free()
			_airdrops.remove_at(i)
			_detonate_hbomb(boom_pos)


func _excavate_and_blast(center: Vector3i, world_center: Vector3, radius: int, y_squash: float, is_nuke: bool) -> void:
	if not voxel_tool or not multiplayer.is_server():
		return

	var r_y: int = int(ceil(float(radius) / y_squash))
	var r_max_sq: float = float(radius * radius)
	var f_min: float = hbomb_blast_force_min if is_nuke else tnt_blast_force_min
	var f_max: float = hbomb_blast_force_max if is_nuke else tnt_blast_force_max

	# STRICT 1-TO-1: ZERO cap, ZERO stride, ZERO deleted voxels! Every destroyed voxel -> RigidBody.
	var blasted: Array[Dictionary] = []

	for x in range(-radius, radius + 1):
		var xx: int = x * x
		var vx: int = center.x + x
		for z in range(-radius, radius + 1):
			var xz_sq: float = float(xx + z * z)
			if xz_sq > r_max_sq:
				continue
			var vz: int = center.z + z
			for y in range(-r_y, r_y + 1):
				var vy: int = center.y + y
				if vy <= BEDROCK_Y:
					continue
				var yf: float = float(y) * y_squash
				var dist_sq: float = xz_sq + yf * yf
				if dist_sq > r_max_sq:
					continue

				# Gentle organic rim irregularity (never leaves floating rings)
				var noise: float = _hash_noise(vx, vy, vz)
				var eff_r: float = float(radius) - noise * (2.1 if is_nuke else 0.9)
				if dist_sq > eff_r * eff_r:
					continue

				var pos := Vector3i(vx, vy, vz)
				var bid: int = voxel_tool.get_voxel(pos)
				if bid == 0 or bid == BEDROCK_BLOCK_ID:
					continue

				var wpos: Vector3 = voxel_to_world(pos)

				# Chain-detonate any TNT or H-Bomb caught in the blast with wild knockback!
				if bid == TNT_BLOCK_ID:
					var kick: Vector3 = (wpos - world_center)
					if kick.length_squared() < 0.01:
						kick = Vector3(_rng.randf_range(-1, 1), 1, _rng.randf_range(-1, 1))
					kick = (kick.normalized() + Vector3(0, 0.72, 0)).normalized() * _rng.randf_range(12.0, 24.0)
					prime_tnt(pos, _rng.randf_range(0.10, 0.40), kick)
					continue
				elif bid == HBOMB_BLOCK_ID:
					prime_hbomb(pos, _rng.randf_range(0.30, 0.75))
					continue

				voxel_tool.set_voxel(pos, 0)
				placed_tnt.erase(pos)
				placed_hbomb.erase(pos)

				blasted.append({
					"bid": bid,
					"wpos": wpos,
					"dist": sqrt(dist_sq),
					"radius": float(radius),
					"center": world_center,
					"f_min": f_min,
					"f_max": f_max,
					"is_nuke": is_nuke,
				})

	# Scorch only the remaining exposed crater bowl floor cleanly (no voxels deleted!)
	_scorch_crater_rim(center, radius, y_squash, is_nuke)

	print("[EXPLOSION] %s: converting ALL %d/%d destroyed voxels into real RigidBodies!" % ["H-BOMB" if is_nuke else "TNT", blasted.size(), blasted.size()])

	# Sort descending by distance so pop_back() erupts from ground zero outward like a shockwave!
	if is_nuke:
		blasted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist"] > b["dist"])
		_debris_queue.append_array(blasted)
		_flush_debris_queue()
	else:
		_spawn_debris_batch(blasted)


func _flush_debris_queue() -> void:
	if _debris_queue.is_empty():
		return
	var count: int = mini(maxi(200, rigidbodies_per_frame), _debris_queue.size())
	var batch: Array[Dictionary] = []
	for _i in range(count):
		batch.append(_debris_queue.pop_back())
	_spawn_debris_batch(batch)


func _spawn_debris_batch(batch: Array[Dictionary]) -> void:
	if not multi_mesh_manager:
		return
	for e in batch:
		var wpos: Vector3 = e["wpos"]
		var center: Vector3 = e["center"]
		var dist: float = e["dist"]
		var rad: float = maxf(1.0, e["radius"])
		var is_nuke: bool = e["is_nuke"]

		var out_vec: Vector3 = wpos - center
		if out_vec.length_squared() < 0.01:
			out_vec = Vector3(_rng.randf_range(-1.0, 1.0), 1.0, _rng.randf_range(-1.0, 1.0))
		out_vec = out_vec.normalized()
		# Massive upward + outward shockwave cone so every block rockets into the sky!
		var lift: float = _rng.randf_range(0.60, 1.38) if is_nuke else _rng.randf_range(0.45, 1.05)
		var dir: Vector3 = (out_vec + Vector3(_rng.randf_range(-0.22, 0.22), lift, _rng.randf_range(-0.22, 0.22))).normalized()
		var closeness: float = clampf(1.0 - dist / rad, 0.0, 1.0)
		var speed: float = lerpf(e["f_min"], e["f_max"], closeness) * _rng.randf_range(0.75, 1.38)
		var spin_max: float = 30.0 if is_nuke else 18.0
		var ang := Vector3(
			_rng.randf_range(-spin_max, spin_max),
			_rng.randf_range(-spin_max, spin_max),
			_rng.randf_range(-spin_max, spin_max)
		)
		multi_mesh_manager.call("spb_impulse", e["bid"], wpos, dir * speed, ang)


func _scorch_crater_rim(center: Vector3i, radius: int, y_squash: float, is_nuke: bool) -> void:
	# Clean dark ember floor coating along the exposed bottom of the crater bowl
	var inner_r: float = maxf(0.0, float(radius) - (3.0 if is_nuke else 1.8))
	var outer_r: float = float(radius) + 1.2
	var outer_sq: float = outer_r * outer_r
	var inner_sq: float = inner_r * inner_r
	var r_y: int = int(ceil(outer_r / y_squash))

	for x in range(-radius - 1, radius + 2):
		var xx: int = x * x
		for z in range(-radius - 1, radius + 2):
			var xz_sq: float = float(xx + z * z)
			if xz_sq > outer_sq:
				continue
			for y in range(-r_y, 2):
				var vy: int = center.y + y
				if vy <= BEDROCK_Y:
					continue
				var yf: float = float(y) * y_squash
				var d_sq: float = xz_sq + yf * yf
				if d_sq < inner_sq or d_sq > outer_sq:
					continue
				var pos := Vector3i(center.x + x, vy, center.z + z)
				var bid: int = voxel_tool.get_voxel(pos)
				if bid >= 1 and bid <= 6 and voxel_tool.get_voxel(pos + Vector3i.UP) == 0:
					var center_bias: float = clampf(1.0 - sqrt(xz_sq) / maxf(1.0, outer_r), 0.0, 1.0)
					if _rng.randf() < lerpf(0.18, 0.72 if is_nuke else 0.55, center_bias):
						voxel_tool.set_voxel(pos, SCORCH_BLOCK_ID)


func _update_flash_waves(delta: float) -> void:
	for i in range(_flash_waves.size() - 1, -1, -1):
		var w: Dictionary = _flash_waves[i]
		w["elapsed"] += delta
		var p: float = clampf(w["elapsed"] / w["duration"], 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - p, 3.0)
		var node: MeshInstance3D = w["node"]
		var mat: StandardMaterial3D = w["mat"]
		var col: Color = w["base_color"]

		var cur_r: float = maxf(0.4, ease_out * w["max_radius"])
		if w["is_ring"]:
			node.scale = Vector3(cur_r, lerpf(0.9, 2.2, p), cur_r)
			mat.albedo_color = Color(col.r, col.g, col.b, (1.0 - p) * (1.0 - p) * 0.72)
		else:
			node.scale = Vector3.ONE * cur_r
			mat.albedo_color = Color(col.r, col.g, col.b, pow(1.0 - p, 2.2) * 0.85)

		if w["light"] != null:
			var light: OmniLight3D = w["light"]
			light.light_energy = w["max_energy"] * pow(1.0 - p, 2.0)

		if p >= 1.0:
			node.queue_free()
			if w["light"] != null:
				(w["light"] as OmniLight3D).queue_free()
			_flash_waves.remove_at(i)


func _update_mushroom_clouds(delta: float) -> void:
	for i in range(_mushroom_clouds.size() - 1, -1, -1):
		var c: Dictionary = _mushroom_clouds[i]
		c["elapsed"] += delta
		var t: float = c["elapsed"]
		var dur: float = c["duration"]
		var p: float = clampf(t / dur, 0.0, 1.0)

		var rise_p: float = 1.0 - pow(1.0 - clampf(t / 7.5, 0.0, 1.0), 2.4)
		var fade: float = clampf((1.0 - p) / 0.28, 0.0, 1.0)

		var cap_height: float = lerpf(8.0, 68.0, rise_p) + t * 0.85
		var cap_radius: float = lerpf(7.0, 36.0, rise_p) + t * 0.45

		# Incandescent fireball cools white -> gold -> orange -> crimson -> smoke
		var fb: MeshInstance3D = c["fireball"]
		var core_mat: StandardMaterial3D = c["core_mat"]
		var fb_cool: float = clampf(t / 6.5, 0.0, 1.0)
		fb.position = Vector3(0, lerpf(4.0, cap_height - 3.0, rise_p), 0)
		var fb_scale: float = lerpf(7.0, 20.0, clampf(t / 4.2, 0.0, 1.0)) * (1.0 - 0.2 * maxf(0.0, fb_cool - 0.5))
		fb.scale = Vector3(fb_scale * 1.15, fb_scale * 0.85, fb_scale * 1.15)
		var fb_col: Color = Color(1.0, 0.96, 0.78).lerp(Color(1.0, 0.48, 0.10), clampf(fb_cool * 1.4, 0.0, 1.0)).lerp(Color(0.26, 0.18, 0.16), maxf(0.0, (fb_cool - 0.55) / 0.45))
		core_mat.albedo_color = Color(fb_col.r, fb_col.g, fb_col.b, fade * 0.94)
		core_mat.emission = fb_col
		core_mat.emission_energy_multiplier = lerpf(9.5, 0.2, fb_cool) * fade

		# Fireball light fades gently as embers cool
		var fl: OmniLight3D = c["fire_light"]
		fl.position = fb.position
		fl.omni_range = 180.0
		fl.light_energy = lerpf(80.0, 0.0, clampf(t / 10.5, 0.0, 1.0))

		# Cap puffs billow outward & roll upward
		var cap_mat: StandardMaterial3D = c["cap_mat"]
		var cap_col: Color = Color(1.0, 0.86, 0.62).lerp(Color(0.75, 0.48, 0.34), clampf(t / 5.5, 0.0, 1.0)).lerp(Color(0.32, 0.29, 0.28), clampf((t - 4.0) / 8.0, 0.0, 1.0))
		cap_mat.albedo_color = Color(cap_col.r, cap_col.g, cap_col.b, fade * 0.92)
		cap_mat.emission = Color(1.0, 0.42, 0.08)
		cap_mat.emission_energy_multiplier = lerpf(3.4, 0.0, clampf(t / 8.2, 0.0, 1.0))

		for pd in c["cap_puffs"]:
			var puff: MeshInstance3D = pd["node"]
			var a: float = pd["angle"] + t * 0.08
			var r: float = cap_radius * pd["radius_mult"]
			var y: float = cap_height + pd["y_off"] * lerpf(1.4, 3.2, rise_p)
			puff.position = Vector3(cos(a) * r, y, sin(a) * r)
			var s: float = lerpf(5.0, 15.0, rise_p) * pd["size_mult"] * (1.0 + p * 0.18)
			puff.scale = Vector3(s * 1.15, s * 0.92, s * 1.15)

		# Stem puffs stretch & slowly widen
		var stem_mat: StandardMaterial3D = c["stem_mat"]
		stem_mat.albedo_color = Color(0.36, 0.31, 0.28, fade * 0.88)
		stem_mat.emission_energy_multiplier = lerpf(1.2, 0.0, clampf(t / 6.0, 0.0, 1.0))

		for sd in c["stem_puffs"]:
			var puff: MeshInstance3D = sd["node"]
			var st: float = sd["t"]
			var y: float = lerpf(-2.0, cap_height - 3.0, st)
			# Classic pinched waist curving into base and cap
			var waist: float = 1.0 - 0.38 * sin(st * PI)
			var s: float = lerpf(5.5, 11.5, rise_p) * waist * sd["size_mult"] * (1.0 + p * 0.22)
			puff.position = Vector3(sd["offset"].x * (2.0 + t * 0.25), y, sd["offset"].z * (2.0 + t * 0.25))
			puff.scale = Vector3(s, s * 1.15, s)

		# White Wilson condensation skirt expands & dissolves
		var wilson: MeshInstance3D = c["wilson"]
		var wilson_mat: StandardMaterial3D = c["wilson_mat"]
		var wp: float = clampf((t - 0.2) / 5.5, 0.0, 1.0)
		wilson.position = Vector3(0, lerpf(12.0, 42.0, wp), 0)
		var wr: float = lerpf(5.0, 50.0, 1.0 - pow(1.0 - wp, 2.2))
		wilson.scale = Vector3(wr, lerpf(3.0, 6.0, wp), wr)
		wilson_mat.albedo_color.a = clampf(sin(wp * PI), 0.0, 1.0) * 0.65

		# Expanding ground dust wall around crater rim
		var dust_mat: StandardMaterial3D = c["dust_mat"]
		var dp: float = clampf(t / 6.8, 0.0, 1.0)
		var dr: float = lerpf(10.0, 92.0, 1.0 - pow(1.0 - dp, 2.5))
		dust_mat.albedo_color = Color(0.58, 0.51, 0.43, (1.0 - clampf((t - 2.0) / 8.5, 0.0, 1.0)) * 0.78)
		for dd in c["dust_puffs"]:
			var puff: MeshInstance3D = dd["node"]
			var a: float = dd["angle"]
			puff.position = Vector3(cos(a) * dr, lerpf(1.6, 6.8, dp), sin(a) * dr)
			var ds: float = lerpf(5.0, 14.0, dp) * dd["size_mult"]
			puff.scale = Vector3(ds * 1.3, ds * 0.78, ds * 1.3)

		if p >= 1.0:
			(c["root"] as Node3D).queue_free()
			_mushroom_clouds.remove_at(i)


func _make_ember_particles(color: Color, amount: int, lifetime: float, size: float, speed: float, gravity_vec: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 180.0
	mat.initial_velocity_min = speed * 0.45
	mat.initial_velocity_max = speed
	mat.gravity = gravity_vec
	mat.scale_min = 0.6
	mat.scale_max = 1.4
	p.process_material = mat

	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = color
	dmat.emission_enabled = true
	dmat.emission = color
	dmat.emission_energy_multiplier = 3.5
	mesh.material = dmat
	p.draw_pass_1 = mesh
	p.emitting = true
	return p


func _make_smoke_burst(color: Color, amount: int, lifetime: float, size: float, speed: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.92
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 110.0
	mat.initial_velocity_min = speed * 0.35
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, 1.8, 0)
	mat.damping_min = 2.0
	mat.damping_max = 4.0
	mat.scale_min = 0.8
	mat.scale_max = 2.2
	p.process_material = mat

	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 1.8
	mesh.radial_segments = 10
	mesh.rings = 6
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = color
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.roughness = 1.0
	mesh.material = dmat
	p.draw_pass_1 = mesh
	p.emitting = true
	return p


func _play_sfx_3d(stream: AudioStream, world_pos: Vector3, volume_db: float, max_dist: float, pitch: float = 1.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_distance = max_dist
	player.pitch_scale = pitch
	player.unit_size = 12.0
	add_child(player)
	player.global_position = world_pos
	player.play()
	player.finished.connect(player.queue_free)
	return player


func _play_sfx_global(stream: AudioStream, volume_db: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


func _apply_camera_shake(world_pos: Vector3, max_strength: float, duration: float, falloff_dist: float) -> void:
	var local_peer: String = str(multiplayer.get_unique_id())
	var player := get_parent().get_node_or_null(local_peer)
	if player and player.has_method("add_camera_shake"):
		var dist: float = player.global_position.distance_to(world_pos)
		var factor: float = clampf(1.0 - dist / falloff_dist, 0.15, 1.0)
		player.call("add_camera_shake", max_strength * factor, duration)


func _hash_noise(x: int, y: int, z: int) -> float:
	var h: int = (x * 374761393 + y * 668265263 + z * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 1023) / 1023.0


func _auto_free(node: Node, delay: float) -> void:
	get_tree().create_timer(delay).timeout.connect(func():
		if is_instance_valid(node):
			node.queue_free()
	)
