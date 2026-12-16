class_name Dool
extends AnimatedSprite2D

signal broken
signal vanished

@export var max_hits: int = 7

var hits: int = 0
var is_breaking: bool = false
var is_dead: bool = false

func _ready() -> void:
	if not is_in_group(&"dool"):
		add_to_group(&"dool")
	if sprite_frames != null:
		if sprite_frames.has_animation(&"hit"):
			sprite_frames.set_animation_loop(&"hit", false)
		if sprite_frames.has_animation(&"breaking"):
			sprite_frames.set_animation_loop(&"breaking", false)
	animation_finished.connect(_on_animation_finished)
	play(&"idle")

func play_hit_reaction() -> void:
	if is_breaking or is_dead:
		return
	hits += 1
	stop()
	play(&"hit")

func trigger_break() -> void:
	if is_breaking or is_dead:
		return
	hits = max_hits
	is_breaking = true
	play(&"breaking")
	_handle_breaking()

func take_hit() -> void:
	if is_breaking or is_dead:
		return
	hits += 1
	if hits < max_hits:
		stop()
		play(&"hit")
	else:
		is_breaking = true
		play(&"breaking")
		_handle_breaking()

func _on_animation_finished() -> void:
	if animation == &"hit" and not is_breaking:
		play(&"idle")

func _handle_breaking() -> void:
	await animation_finished
	broken.emit()
	await get_tree().create_timer(0.8).timeout
	is_dead = true
	vanished.emit()
	queue_free()
