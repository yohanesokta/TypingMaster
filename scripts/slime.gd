class_name Slime
extends AnimatedSprite2D

signal hit_taken
signal attack_hit
signal defeated
signal vanished

@export var max_hits: int = 1
@export var attack_hit_frame: int = 9

var hits: int = 0
var is_dead: bool = false
var is_attacking: bool = false
var _has_dealt_attack_hit: bool = false

func _ready() -> void:
	if not is_in_group(&"slime"):
		add_to_group(&"slime")
	if not is_in_group(&"enemy"):
		add_to_group(&"enemy")
	if sprite_frames != null:
		if sprite_frames.has_animation(&"idle"):
			sprite_frames.set_animation_loop(&"idle", true)
		if sprite_frames.has_animation(&"walk"):
			sprite_frames.set_animation_loop(&"walk", true)
		if sprite_frames.has_animation(&"attack"):
			sprite_frames.set_animation_loop(&"attack", false)
		if sprite_frames.has_animation(&"hurt"):
			sprite_frames.set_animation_loop(&"hurt", false)
		if sprite_frames.has_animation(&"death"):
			sprite_frames.set_animation_loop(&"death", false)
	animation_finished.connect(_on_animation_finished)
	frame_changed.connect(_on_frame_changed)
	if sprite_frames != null and sprite_frames.has_animation(&"idle"):
		play(&"idle")

func take_hit() -> void:
	if is_dead:
		return
	hits += 1
	is_attacking = false
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"modulate", Color(1.5, 0.3, 0.3), 0.1)
	tween.tween_property(self, ^"modulate", Color.WHITE, 0.15)
	if hits < max_hits:
		hit_taken.emit()
		if sprite_frames != null and sprite_frames.has_animation(&"hurt"):
			play(&"hurt")
	else:
		is_dead = true
		defeated.emit()
		_handle_defeat()

func attack_player() -> void:
	if is_dead or is_attacking:
		return
	is_attacking = true
	_has_dealt_attack_hit = false
	if sprite_frames != null and sprite_frames.has_animation(&"attack"):
		play(&"attack")

func _on_frame_changed() -> void:
	if is_dead or not is_attacking or _has_dealt_attack_hit:
		return
	if animation == &"attack" and frame >= attack_hit_frame:
		_has_dealt_attack_hit = true
		attack_hit.emit()

func _on_animation_finished() -> void:
	if is_dead:
		return
	if animation == &"attack":
		is_attacking = false
		_has_dealt_attack_hit = false
		if sprite_frames != null and sprite_frames.has_animation(&"idle"):
			play(&"idle")
	elif animation == &"hurt":
		if sprite_frames != null and sprite_frames.has_animation(&"idle"):
			play(&"idle")

func _handle_defeat() -> void:
	if sprite_frames != null and sprite_frames.has_animation(&"death"):
		play(&"death")
		await animation_finished
		var fade_tween: Tween = create_tween()
		fade_tween.tween_property(self, ^"modulate:a", 0.0, 0.3)
		await fade_tween.finished
	else:
		var tween: Tween = create_tween()
		tween.tween_property(self, ^"modulate:a", 0.0, 0.6)
		tween.parallel().tween_property(self, ^"scale", Vector2(scale.x * 1.3, 0.05), 0.6)
		await tween.finished
	vanished.emit()
	queue_free()
