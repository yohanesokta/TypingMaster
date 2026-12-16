class_name EnemySpawner
extends Node2D

signal enemy_spawned(enemy: Node2D)
signal sentence_clusters_queued(sentence: String, enemy_count: int)

const DEFAULT_SLIME_SCENE: PackedScene = preload("res://scenes/slime.tscn")
const DEFAULT_BAT_SCENE: PackedScene = preload("res://scenes/bat.tscn")

@export var enemy_scenes: Array[PackedScene] = []
@export var camera: Camera2D
@export var spawn_y: float = 508.0
@export var bat_min_y: float = 355.0
@export var bat_max_y: float = 395.0
@export var cluster_enemy_spacing: float = 68.0
@export var space_gap_distance: float = 320.0
@export var sentence_gap_distance: float = 420.0
@export var spawn_ahead_margin: float = 240.0
@export var despawn_behind_margin: float = 320.0
@export var max_active_enemies: int = 18

var next_spawn_x: float = 0.0
var spawned_enemies: Array[Node2D] = []
var pending_spawns: Array[Dictionary] = []

var _cursor_initialized: bool = false
var _last_cluster_was_bat: bool = false

func _ready() -> void:
	if enemy_scenes.is_empty():
		enemy_scenes.append(DEFAULT_SLIME_SCENE)
		enemy_scenes.append(DEFAULT_BAT_SCENE)

func _physics_process(_delta: float) -> void:
	var active_camera: Camera2D = _get_active_camera()
	if active_camera == null:
		return

	var viewport_half_width: float = get_viewport_rect().size.x * 0.5
	var camera_left: float = active_camera.global_position.x - viewport_half_width
	var camera_right: float = active_camera.global_position.x + viewport_half_width

	_cleanup_enemies(camera_left - despawn_behind_margin)

	var spawn_trigger_x: float = camera_right + spawn_ahead_margin
	while not pending_spawns.is_empty() and spawned_enemies.size() < max_active_enemies:
		var next_entry: Dictionary = pending_spawns[0]
		var target_x: float = float(next_entry["x"])
		if target_x > spawn_trigger_x:
			break
		pending_spawns.remove_at(0)
		var spawn_x: float = maxf(target_x, camera_right + 120.0)
		_instantiate_queued_enemy(next_entry, spawn_x)

func queue_sentence_clusters(sentence: String) -> int:
	var words: PackedStringArray = sentence.split(" ", false)
	if words.is_empty():
		return 0

	var active_camera: Camera2D = _get_active_camera()
	var min_start_x: float = 1350.0
	if active_camera != null:
		var viewport_half_width: float = get_viewport_rect().size.x * 0.5
		min_start_x = active_camera.global_position.x + viewport_half_width + 160.0

	if not _cursor_initialized:
		_cursor_initialized = true
		next_spawn_x = min_start_x
	else:
		next_spawn_x = maxf(next_spawn_x, min_start_x)

	var total_queued: int = 0
	for word_idx: int in range(words.size()):
		var word: String = words[word_idx]
		var letter_count: int = word.length()
		if letter_count <= 0:
			continue

		var cluster_scene: PackedScene = _pick_cluster_scene()
		var is_bat_cluster: bool = _is_bat_scene(cluster_scene)
		var cluster_bat_y: float = randf_range(minf(bat_min_y, bat_max_y), maxf(bat_min_y, bat_max_y))

		for char_idx: int in range(letter_count):
			var enemy_y: float = cluster_bat_y if is_bat_cluster else spawn_y
			pending_spawns.append({
				"x": next_spawn_x,
				"y": enemy_y,
				"scene": cluster_scene,
				"word": word,
				"char_index": char_idx,
			})
			total_queued += 1
			if char_idx < letter_count - 1:
				next_spawn_x += cluster_enemy_spacing

		# Space between words creates a clear pause/gap between clusters
		if word_idx < words.size() - 1:
			next_spawn_x += space_gap_distance
		else:
			next_spawn_x += sentence_gap_distance

	sentence_clusters_queued.emit(sentence, total_queued)
	return total_queued

func clear_pending_spawns() -> void:
	pending_spawns.clear()
	_cursor_initialized = false

func get_remaining_queued_and_active_count() -> int:
	var alive_count: int = 0
	for enemy: Node2D in spawned_enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			if enemy is Slime and (enemy as Slime).is_dead:
				continue
			if enemy is Bat and (enemy as Bat).is_dead:
				continue
			alive_count += 1
	return alive_count + pending_spawns.size()

func _instantiate_queued_enemy(entry: Dictionary, spawn_x: float) -> void:
	var scene: PackedScene = entry["scene"] as PackedScene
	if scene == null:
		scene = DEFAULT_SLIME_SCENE

	var instance: Node = scene.instantiate()
	if not (instance is Node2D):
		instance.queue_free()
		return

	var enemy: Node2D = instance as Node2D
	var spawn_pos_y: float = float(entry["y"])
	add_child(enemy)
	if enemy is Bat:
		enemy.global_position = Vector2(spawn_x, spawn_pos_y)
		(enemy as Bat).set_flight_altitude(spawn_pos_y)
	else:
		enemy.global_position = Vector2(spawn_x, spawn_pos_y)
	spawned_enemies.append(enemy)
	enemy_spawned.emit(enemy)

func _cleanup_enemies(despawn_x: float) -> void:
	var i: int = spawned_enemies.size() - 1
	while i >= 0:
		var enemy: Node2D = spawned_enemies[i]
		if not is_instance_valid(enemy):
			spawned_enemies.remove_at(i)
		elif enemy.global_position.x < despawn_x:
			enemy.queue_free()
			spawned_enemies.remove_at(i)
		i -= 1

func _pick_cluster_scene() -> PackedScene:
	var valid_scenes: Array[PackedScene] = []
	for scene: PackedScene in enemy_scenes:
		if scene != null:
			valid_scenes.append(scene)
	if valid_scenes.is_empty():
		return DEFAULT_SLIME_SCENE
	if valid_scenes.size() == 1:
		return valid_scenes[0]

	# Alternate with slight randomness so Slime packs and Bat flocks both appear lively
	var bat_scenes: Array[PackedScene] = []
	var ground_scenes: Array[PackedScene] = []
	for s: PackedScene in valid_scenes:
		if _is_bat_scene(s):
			bat_scenes.append(s)
		else:
			ground_scenes.append(s)

	if not bat_scenes.is_empty() and not ground_scenes.is_empty():
		var choose_bat: bool = (not _last_cluster_was_bat) if randf() < 0.7 else _last_cluster_was_bat
		_last_cluster_was_bat = choose_bat
		if choose_bat:
			return bat_scenes[randi() % bat_scenes.size()]
		return ground_scenes[randi() % ground_scenes.size()]

	return valid_scenes[randi() % valid_scenes.size()]

func _is_bat_scene(scene: PackedScene) -> bool:
	if scene == null:
		return false
	return scene.resource_path.to_lower().contains("bat")

func _get_active_camera() -> Camera2D:
	if camera != null and is_instance_valid(camera):
		return camera
	camera = get_viewport().get_camera_2d()
	return camera
