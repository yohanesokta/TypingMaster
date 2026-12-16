class_name Bat
extends AnimatedSprite2D

signal hit_taken
signal attack_hit
signal defeated
signal vanished

@export var max_hits: int = 1
@export var attack_hit_frame: int = 8
@export var bob_amplitude: float = 10.0
@export var bob_speed: float = 4.0
@export var ground_y: float = 515.0
@export var fall_gravity: float = 1200.0
@export var swoop_trigger_distance: float = 125.0
@export var swoop_target_y: float = 472.0

var hits: int = 0
var is_dead: bool = false
var is_attacking: bool = false

var _base_y: float = 365.0
var _bob_time: float = 0.0
var _is_falling_dead: bool = false
var _fall_velocity_y: float = 0.0
var _has_landed_dead: bool = false
var _has_dealt_attack_hit: bool = false
var _is_swooping: bool = false

func _ready() -> void:
	if not is_in_group(&"bat"):
		add_to_group(&"bat")
	if not is_in_group(&"enemy"):
		add_to_group(&"enemy")
	_base_y = global_position.y
	_bob_time = randf() * TAU
	if sprite_frames != null:
		for anim_name: StringName in [&"fly", &"fall"]:
			if sprite_frames.has_animation(anim_name):
				sprite_frames.set_animation_loop(anim_name, true)
		for anim_name: StringName in [&"attack", &"hurt", &"fly_to_fall", &"death"]:
			if sprite_frames.has_animation(anim_name):
				sprite_frames.set_animation_loop(anim_name, false)
	animation_finished.connect(_on_animation_finished)
	frame_changed.connect(_on_frame_changed)
	if sprite_frames != null and sprite_frames.has_animation(&"fly"):
		play(&"fly")

func set_flight_altitude(y_pos: float) -> void:
	_base_y = y_pos
	global_position.y = y_pos

func _physics_process(delta: float) -> void:
	if _is_falling_dead:
		_fall_velocity_y += fall_gravity * delta
		global_position.y += _fall_velocity_y * delta
		if global_position.y >= ground_y:
			global_position.y = ground_y
			_is_falling_dead = false
			_play_ground_death()
		return

	if is_dead:
		return

	if _is_swooping:
		global_position.y = move_toward(global_position.y, swoop_target_y, 380.0 * delta)
	else:
		_bob_time += delta * bob_speed
		global_position.y = _base_y + sin(_bob_time) * bob_amplitude

func swoop_and_attack() -> void:
	if is_dead:
		return
	_is_swooping = true
	attack_player()

func attack_player() -> void:
	if is_dead or is_attacking:
		return
	is_attacking = true
	_has_dealt_attack_hit = false
	if sprite_frames != null and sprite_frames.has_animation(&"attack"):
		play(&"attack")

func take_hit() -> void:
	if is_dead:
		return
	hits += 1
	is_attacking = false
	_is_swooping = false
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"modulate", Color(1.6, 0.3, 0.3), 0.08)
	tween.tween_property(self, ^"modulate", Color.WHITE, 0.12)
	if hits < max_hits:
		hit_taken.emit()
		if sprite_frames != null and sprite_frames.has_animation(&"hurt"):
			play(&"hurt")
	else:
		is_dead = true
		defeated.emit()
		_start_death_fall()

func _start_death_fall() -> void:
	if sprite_frames != null and sprite_frames.has_animation(&"fly_to_fall"):
		play(&"fly_to_fall")
	else:
		_begin_falling()

func _begin_falling() -> void:
	_is_falling_dead = true
	_fall_velocity_y = 140.0
	if sprite_frames != null and sprite_frames.has_animation(&"fall"):
		play(&"fall")

func _play_ground_death() -> void:
	if _has_landed_dead:
		return
	_has_landed_dead = true
	if sprite_frames != null and sprite_frames.has_animation(&"death"):
		play(&"death")
		await animation_finished
	var fade_tween: Tween = create_tween()
	fade_tween.tween_property(self, ^"modulate:a", 0.0, 0.3)
	await fade_tween.finished
	vanished.emit()
	queue_free()

func _on_frame_changed() -> void:
	if is_dead or not is_attacking or _has_dealt_attack_hit:
		return
	if animation == &"attack" and frame >= attack_hit_frame:
		_has_dealt_attack_hit = true
		attack_hit.emit()

func _on_animation_finished() -> void:
	if is_dead:
		if animation == &"fly_to_fall" and not _has_landed_dead:
			_begin_falling()
		return
	if animation == &"attack":
		is_attacking = false
		_has_dealt_attack_hit = false
		if sprite_frames != null and sprite_frames.has_animation(&"fly"):
			play(&"fly")
	elif animation == &"hurt":
		if sprite_frames != null and sprite_frames.has_animation(&"fly"):
			play(&"fly")
