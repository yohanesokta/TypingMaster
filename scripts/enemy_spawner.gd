class_name EnemySpawner
extends Node2D

signal enemy_spawned(enemy: Node2D)

const DEFAULT_SLIME_SCENE: PackedScene = preload("res://scenes/slime.tscn")

@export var enemy_scenes: Array[PackedScene] = []
@export var camera: Camera2D
@export var spawn_y: float = 485.0
@export var min_spawn_distance: float = 450.0
@export var max_spawn_distance: float = 700.0
@export var spawn_ahead_margin: float = 200.0
@export var despawn_behind_margin: float = 300.0
@export var max_active_enemies: int = 5
@export var auto_detect_existing_enemies: bool = true
@export var initial_spawn_x: float = 2250.0

var next_spawn_x: float = 0.0
var spawned_enemies: Array[Node2D] = []
var _is_initialized: bool = false

func _ready() -> void:
	if enemy_scenes.is_empty():
		enemy_scenes.append(DEFAULT_SLIME_SCENE)

func _physics_process(_delta: float) -> void:
	var active_camera: Camera2D = _get_active_camera()
	if active_camera == null:
		return

	if not _is_initialized:
		_initialize_spawn_cursor(active_camera)

	var viewport_half_width: float = get_viewport_rect().size.x * 0.5
	var camera_left: float = active_camera.global_position.x - viewport_half_width
	var camera_right: float = active_camera.global_position.x + viewport_half_width

	_cleanup_enemies(camera_left - despawn_behind_margin)

	var spawn_trigger_x: float = camera_right + spawn_ahead_margin
	while next_spawn_x <= spawn_trigger_x and spawned_enemies.size() < max_active_enemies:
		var spawn_x: float = maxf(next_spawn_x, camera_right + spawn_ahead_margin)
		_spawn_enemy_at(spawn_x)
		next_spawn_x = spawn_x + _pick_spawn_distance()

func _initialize_spawn_cursor(active_camera: Camera2D) -> void:
	_is_initialized = true
	var viewport_half_width: float = get_viewport_rect().size.x * 0.5
	var min_first_x: float = active_camera.global_position.x + viewport_half_width + spawn_ahead_margin

	if auto_detect_existing_enemies:
		var farthest_x: float = _find_farthest_existing_enemy_x()
		if farthest_x > -INF:
			next_spawn_x = maxf(farthest_x + _pick_spawn_distance(), min_first_x)
			return

	next_spawn_x = maxf(initial_spawn_x, min_first_x)

func _find_farthest_existing_enemy_x() -> float:
	var farthest_x: float = -INF
	for group_name: StringName in [&"slime", &"dool"]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if node is Node2D:
				var enemy_node: Node2D = node as Node2D
				if enemy_node.global_position.x > farthest_x:
					farthest_x = enemy_node.global_position.x
	return farthest_x

func _spawn_enemy_at(spawn_x: float) -> void:
	var scene: PackedScene = _pick_enemy_scene()
	if scene == null:
		return

	var instance: Node = scene.instantiate()
	if not (instance is Node2D):
		instance.queue_free()
		return

	var enemy: Node2D = instance as Node2D
	add_child(enemy)
	enemy.global_position = Vector2(spawn_x, spawn_y)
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

func _pick_enemy_scene() -> PackedScene:
	var valid_scenes: Array[PackedScene] = []
	for scene: PackedScene in enemy_scenes:
		if scene != null:
			valid_scenes.append(scene)
	if valid_scenes.is_empty():
		return DEFAULT_SLIME_SCENE
	var idx: int = randi() % valid_scenes.size()
	return valid_scenes[idx]

func _pick_spawn_distance() -> float:
	var low: float = minf(min_spawn_distance, max_spawn_distance)
	var high: float = maxf(min_spawn_distance, max_spawn_distance)
	return randf_range(low, high)

func _get_active_camera() -> Camera2D:
	if camera != null and is_instance_valid(camera):
		return camera
	camera = get_viewport().get_camera_2d()
	return camera
