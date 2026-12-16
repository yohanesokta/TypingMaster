class_name Player
extends CharacterBody2D

signal health_changed(current_health: int, max_health: int)
signal player_hurt
signal player_died
signal combo_updated(combo_count: int, time_ratio: float, is_visible: bool)
signal sentence_completed(completed_sentence: String)
signal hit_judged(judgement: String, enemy: Node2D)
signal sword_whiffed
signal respawn_requested

static var skip_tutorial_after_death: bool = false

const TUTORIAL_WORD: String = "samurai"
const POEM_SENTENCES: PackedStringArray = [
	"saya cahaya malam",
	"menerangi dunia ini",
	"pedang di angin",
	"langkah membelah kabut",
	"bayangan di senja",
	"bintang penuntun arah",
	"daun gugur pelan",
	"ombak menyapa karang",
	"fajar balik bukit",
	"bilah memecah hening",
	"api tak padam",
	"langit ungu sunyi",
	"angin membawa hujan",
	"kilatan memotong gelap",
	"jiwa tenang berdiri",
	"embun pagi turun",
	"jejak menuju cahaya",
	"awan lintasi bulan",
	"malam memeluk bumi",
	"sinar menembus awan",
]

const TutorialBannerClass: GDScript = preload("res://scripts/tutorial_banner.gd")
const TypingDisplayClass: GDScript = preload("res://scripts/typing_display.gd")
const StrikeZoneMarkerClass: GDScript = preload("res://scripts/strike_zone_marker.gd")

@export var base_speed: float = 160.0
@export var max_speed: float = 200.0
@export var jump_velocity: float = -450.0
@export var ground_slash_hop_velocity: float = -210.0
@export var air_slash_velocity: float = -320.0
@export var air_combo_hop_velocity: float = -120.0
@export var slash_dash_boost: float = 160.0
@export var slash_anim_speed_scale: float = 1.65
@export var push_force: float = 12000.0
@export var camera: Camera2D
@export var enemy_spawner: EnemySpawner
@export var tutorial_engage_range: float = 95.0
@export var late_min_x: float = 20.0
@export var perfect_line_x: float = 115.0
@export var perfect_half_width: float = 24.0
@export var early_max_x: float = 185.0
@export var enemy_aggro_range: float = 90.0
@export var max_health: int = 100
@export var combo_min_display: int = 8
@export var combo_duration: float = 8.0
@export var break_combo_on_miss: bool = true
@export var contact_hit_distance: float = 36.0
@export var contact_hit_cooldown: float = 0.8
@export var start_with_sky_drop: bool = true
@export var sky_respawn_y: float = -80.0

@onready var sprite: AnimatedSprite2D = get_node_or_null(^"PlayerSprites") as AnimatedSprite2D

var speed: float = 260.0
var health: int = 100
var is_combat_locked: bool = false
var is_typing_active: bool = false
var current_enemy: Node2D = null

var active_sentence: String = ""
var next_sentence: String = ""
var typed_index: int = 0
var is_tutorial_typing: bool = false
var is_endless_typing: bool = false

var combo_count: int = 0
var combo_peak: int = 0
var combo_timer: float = 0.0
var is_combo_displayed: bool = false

var _contact_cooldown_timer: float = 0.0
var _attack_anim_timer: float = 0.0
var _hurt_anim_timer: float = 0.0
var _dash_boost_timer: float = 0.0
var _air_hang_timer: float = 0.0
var _leap_tween: Tween = null
var _use_alt_attack: bool = false
var _is_respawning: bool = false
var _is_sky_dropping: bool = false
var _recent_key_times: Array[float] = []
var _elapsed_time: float = 0.0
var _last_poem_index: int = -1

var tutorial_banner: CanvasLayer
var typing_display: TypingDisplay
var strike_zone_marker: Node2D

func _ready() -> void:
	speed = base_speed
	health = max_health
	if sprite == null:
		sprite = get_node_or_null(^"CollisionShape2D/PlayerSprites") as AnimatedSprite2D
	if sprite != null and not sprite.animation_finished.is_connected(_on_sprite_animation_finished):
		sprite.animation_finished.connect(_on_sprite_animation_finished)
	if camera == null:
		camera = get_viewport().get_camera_2d()
	if enemy_spawner == null and get_parent() != null:
		enemy_spawner = get_parent().get_node_or_null(^"EnemySpawner") as EnemySpawner

	tutorial_banner = TutorialBannerClass.new()
	add_child(tutorial_banner)

	typing_display = TypingDisplayClass.new()
	add_child(typing_display)

	strike_zone_marker = StrikeZoneMarkerClass.new()
	add_child(strike_zone_marker)

	if skip_tutorial_after_death:
		_remove_tutorial_dolls()
	if start_with_sky_drop or skip_tutorial_after_death:
		_start_sky_respawn_drop()
	elif skip_tutorial_after_death:
		_start_endless_typing()

	health_changed.emit(health, max_health)
	combo_updated.emit(0, 0.0, false)

func _process(delta: float) -> void:
	_elapsed_time += delta
	if _attack_anim_timer > 0.0:
		_attack_anim_timer = maxf(0.0, _attack_anim_timer - delta)
		if _attack_anim_timer <= 0.0 and sprite != null:
			sprite.speed_scale = 1.0
	if _hurt_anim_timer > 0.0:
		_hurt_anim_timer = maxf(0.0, _hurt_anim_timer - delta)
	if _dash_boost_timer > 0.0:
		_dash_boost_timer = maxf(0.0, _dash_boost_timer - delta)
	if _air_hang_timer > 0.0:
		_air_hang_timer = maxf(0.0, _air_hang_timer - delta)

	_prune_recent_key_times()

	if combo_count <= 0:
		return
	combo_timer = maxf(0.0, combo_timer - delta)
	var ratio: float = clampf(combo_timer / maxf(0.01, combo_duration), 0.0, 1.0)
	if combo_timer <= 0.0:
		_reset_combo()
	elif is_combo_displayed:
		combo_count = clampi(ceili(float(combo_peak) * ratio), 1, combo_peak)
		combo_updated.emit(combo_count, ratio, true)

func _physics_process(delta: float) -> void:
	if _is_respawning:
		return
	if _is_sky_dropping:
		if not is_on_floor():
			velocity += get_gravity() * delta
		velocity.x = 0.0
		move_and_slide()
		if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Fall"):
			if sprite.animation != &"Fall":
				sprite.play(&"Fall")
		if is_on_floor():
			_finish_sky_respawn_drop()
		return

	if _contact_cooldown_timer > 0.0:
		_contact_cooldown_timer = maxf(0.0, _contact_cooldown_timer - delta)

	_check_enemy_aggro()
	_check_enemy_contact()
	_ensure_enemies_available_for_active_sentence()
	if _is_respawning:
		return

	if camera == null:
		camera = get_viewport().get_camera_2d()
	if enemy_spawner == null and get_parent() != null:
		enemy_spawner = get_parent().get_node_or_null(^"EnemySpawner") as EnemySpawner

	_update_dynamic_speed(delta)

	if not is_on_floor():
		if _air_hang_timer > 0.0:
			velocity.y = minf(velocity.y, 0.0)
		else:
			velocity += get_gravity() * 1.25 * delta

	if is_combat_locked:
		velocity.x = 0.0
		move_and_slide()
		_handle_rigid_collisions()
		return

	var dool_target: Dool = _find_tutorial_dool()
	if dool_target != null:
		_engage_tutorial_dool(dool_target)
		velocity.x = 0.0
		move_and_slide()
		_handle_rigid_collisions()
		return

	if not is_typing_active and Input.is_action_just_pressed(&"ui_accept") and is_on_floor():
		velocity.y = jump_velocity
	velocity.x = speed
	if _dash_boost_timer > 0.0:
		velocity.x += slash_dash_boost
	if camera != null:
		var screen_left: float = camera.global_position.x - (get_viewport_rect().size.x * 0.5) + 32.0
		var max_lead_x: float = camera.global_position.x - 180.0
		if global_position.x < screen_left:
			velocity.x = maxf(velocity.x, speed * 1.5)
		elif global_position.x > max_lead_x:
			velocity.x = minf(velocity.x, speed * 0.9)
	move_and_slide()
	_handle_rigid_collisions()
	_update_movement_animation()

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_typing_active or _is_respawning or _is_sky_dropping:
		return
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		var typed_char: String = _extract_typed_char(key_event)
		if typed_char.is_empty():
			return
		get_viewport().set_input_as_handled()
		_handle_typed_character(typed_char)

func _extract_typed_char(key_event: InputEventKey) -> String:
	if key_event.keycode == KEY_SPACE:
		return " "
	var key_str: String = OS.get_keycode_string(key_event.keycode).to_lower()
	if key_str.length() == 1 and key_str >= "a" and key_str <= "z":
		return key_str
	return ""

func _handle_typed_character(typed_char: String) -> void:
	if active_sentence.is_empty() or typed_index >= active_sentence.length():
		return
	var expected_char: String = active_sentence.substr(typed_index, 1).to_lower()
	if typed_char != expected_char:
		_on_wrong_char_typed()
		return

	if is_tutorial_typing:
		_on_tutorial_char_hit()
		return

	# Space represents the open gap between monster clusters (no monster needed)
	if expected_char == " ":
		_on_space_char_typed()
		return

	# Non-space letter: only succeeds if Samurai's sword actually hits a monster in reach!
	var target: Node2D = _find_sword_hit_enemy()
	if target == null:
		_on_sword_whiff()
		return

	_on_successful_sword_kill(target)

func _on_tutorial_char_hit() -> void:
	_recent_key_times.append(_elapsed_time)
	_register_combo_hit()
	typed_index += 1
	_play_slash_animation()
	if typed_index >= active_sentence.length():
		_complete_tutorial_word()
	else:
		if is_instance_valid(current_enemy) and current_enemy is Dool:
			(current_enemy as Dool).play_hit_reaction()
		typing_display.update_progress(typed_index)

func _on_space_char_typed() -> void:
	typed_index += 1
	if typed_index >= active_sentence.length():
		_advance_to_next_sentence()
	else:
		typing_display.update_progress(typed_index)

func _on_sword_whiff() -> void:
	_play_slash_animation()
	typing_display.play_error()
	sword_whiffed.emit()

func _on_successful_sword_kill(target: Node2D) -> void:
	var judgement: String = _evaluate_hit_judgement(target)
	_recent_key_times.append(_elapsed_time)
	_register_combo_hit()
	_slash_enemy_one_hit(target)
	hit_judged.emit(judgement, target)
	typed_index += 1

	if typed_index >= active_sentence.length():
		_advance_to_next_sentence()
	else:
		typing_display.update_progress(typed_index)

func _evaluate_hit_judgement(enemy: Node2D) -> String:
	var dist: float = enemy.global_position.x - global_position.x
	if absf(dist - perfect_line_x) <= perfect_half_width:
		return "PERFECT"
	elif dist > perfect_line_x + perfect_half_width:
		return "EARLY"
	return "LATE"

func _advance_to_next_sentence() -> void:
	var finished: String = active_sentence
	sentence_completed.emit(finished)
	active_sentence = next_sentence
	next_sentence = _pick_random_poem_sentence(active_sentence)
	typed_index = 0
	typing_display.complete_and_shatter(active_sentence, next_sentence)
	if enemy_spawner != null:
		enemy_spawner.queue_sentence_clusters(next_sentence)

func _on_wrong_char_typed() -> void:
	if _is_respawning:
		return
	typing_display.play_error()
	if break_combo_on_miss:
		_reset_combo()

	if is_tutorial_typing:
		_play_hurt_feedback()
		return

	var threat: Node2D = _find_nearest_combat_enemy(enemy_aggro_range + 40.0)
	if threat != null:
		_trigger_enemy_attack(threat)

func _slash_enemy_one_hit(enemy: Node2D) -> void:
	_spawn_slash_afterimage()
	_play_slash_animation(slash_anim_speed_scale)
	_dash_boost_timer = 0.12

	if enemy is Bat:
		_leap_to_aerial_target(enemy as Bat)
		(enemy as Bat).take_hit()
	elif enemy is Slime:
		if is_on_floor():
			velocity.y = ground_slash_hop_velocity
		else:
			velocity.y = minf(velocity.y, ground_slash_hop_velocity * 0.65)
		(enemy as Slime).take_hit()

func _leap_to_aerial_target(bat: Bat) -> void:
	if _leap_tween != null and _leap_tween.is_valid():
		_leap_tween.kill()
	var target_y: float = clampf(bat.global_position.y + 38.0, 320.0, 470.0)
	_air_hang_timer = 0.11
	velocity.y = air_combo_hop_velocity
	_leap_tween = create_tween()
	_leap_tween.tween_property(self, ^"global_position:y", target_y, 0.075).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

func _spawn_slash_afterimage() -> void:
	if sprite == null or sprite.sprite_frames == null or get_parent() == null:
		return
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var ghost: Sprite2D = Sprite2D.new()
	ghost.top_level = true
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.global_position = sprite.global_position
	ghost.scale = sprite.scale
	ghost.modulate = Color(1.0, 0.92, 0.78, 0.55)
	ghost.z_index = z_index - 1
	get_parent().add_child(ghost)
	var ghost_tween: Tween = ghost.create_tween()
	ghost_tween.tween_property(ghost, ^"modulate:a", 0.0, 0.16)
	ghost_tween.tween_callback(ghost.queue_free)

func _play_slash_animation(speed_mult: float = 1.0) -> void:
	_attack_anim_timer = 0.24
	if sprite == null or sprite.sprite_frames == null:
		return
	sprite.speed_scale = speed_mult
	var anim_name: StringName = &"Attack2" if (_use_alt_attack and sprite.sprite_frames.has_animation(&"Attack2")) else &"Attack"
	_use_alt_attack = not _use_alt_attack
	sprite.stop()
	sprite.play(anim_name)

func _find_tutorial_dool() -> Dool:
	if skip_tutorial_after_death:
		return null
	var dool_nodes: Array[Node] = get_tree().get_nodes_in_group(&"dool")
	if dool_nodes.is_empty() and get_parent() != null:
		var d_node: Node = get_parent().get_node_or_null(^"dool")
		if d_node is Dool:
			dool_nodes.append(d_node)
	for n: Node in dool_nodes:
		if n is Dool and not n.is_queued_for_deletion():
			var d: Dool = n as Dool
			if not d.is_breaking and not d.is_dead:
				var dist: float = d.global_position.x - global_position.x
				if dist > 0.0 and dist <= tutorial_engage_range:
					return d
	return null

func has_enemy_in_sword_range() -> bool:
	return _find_sword_hit_enemy() != null

func get_active_target_zone() -> String:
	var target: Node2D = _find_sword_hit_enemy()
	if target == null:
		return ""
	return _evaluate_hit_judgement(target)

func _find_sword_hit_enemy() -> Node2D:
	var closest: Node2D = null
	var min_dist: float = INF
	for group_name: StringName in [&"slime", &"bat"]:
		for n: Node in get_tree().get_nodes_in_group(group_name):
			if not (n is Node2D) or n.is_queued_for_deletion():
				continue
			if n is Slime and (n as Slime).is_dead:
				continue
			if n is Bat and (n as Bat).is_dead:
				continue
			var enemy_node: Node2D = n as Node2D
			var dist: float = enemy_node.global_position.x - global_position.x
			if dist >= late_min_x and dist <= early_max_x:
				if dist < min_dist:
					min_dist = dist
					closest = enemy_node
	return closest

func _find_nearest_combat_enemy(max_range: float) -> Node2D:
	var closest: Node2D = null
	var min_dist: float = INF
	for group_name: StringName in [&"slime", &"bat"]:
		for n: Node in get_tree().get_nodes_in_group(group_name):
			if not (n is Node2D) or n.is_queued_for_deletion():
				continue
			if n is Slime and (n as Slime).is_dead:
				continue
			if n is Bat and (n as Bat).is_dead:
				continue
			var enemy_node: Node2D = n as Node2D
			var dist: float = enemy_node.global_position.x - global_position.x
			if dist >= -24.0 and dist <= max_range:
				var abs_dist: float = absf(dist)
				if abs_dist < min_dist:
					min_dist = abs_dist
					closest = enemy_node
	return closest

func _engage_tutorial_dool(dool: Dool) -> void:
	is_combat_locked = true
	is_tutorial_typing = true
	is_endless_typing = false
	velocity.x = 0.0
	current_enemy = dool
	var camera_controller: CameraController = camera as CameraController
	if camera_controller != null:
		camera_controller.is_paused = true
	if sprite != null:
		sprite.play(&"Idle")
	if not skip_tutorial_after_death:
		tutorial_banner.show_message("TUTORIAL: Ketik \"samurai\" untuk menghancurkan boneka latihan!")
	active_sentence = TUTORIAL_WORD
	next_sentence = ""
	typed_index = 0
	typing_display.show_sentence(active_sentence, "", 0)
	is_typing_active = true

func _complete_tutorial_word() -> void:
	is_typing_active = false
	is_tutorial_typing = false
	var finished_word: String = active_sentence
	sentence_completed.emit(finished_word)
	typing_display.complete_and_shatter("", "")

	var dool: Dool = current_enemy as Dool
	if is_instance_valid(dool):
		dool.trigger_break()
		if not skip_tutorial_after_death:
			tutorial_banner.show_message("Hebat! Boneka hancur! Ketik kalimat untuk menebas semua musuh!")
		await dool.vanished
		if not skip_tutorial_after_death:
			tutorial_banner.fade_out()

	current_enemy = null
	is_combat_locked = false
	var camera_controller: CameraController = camera as CameraController
	if camera_controller != null:
		camera_controller.is_paused = false
	_start_endless_typing()

func _start_endless_typing() -> void:
	if _is_respawning:
		return
	is_tutorial_typing = false
	is_endless_typing = true
	is_typing_active = true
	active_sentence = _pick_random_poem_sentence("")
	next_sentence = _pick_random_poem_sentence(active_sentence)
	typed_index = 0
	typing_display.show_sentence(active_sentence, next_sentence, 0)
	if enemy_spawner != null:
		enemy_spawner.clear_pending_spawns()
		enemy_spawner.queue_sentence_clusters(active_sentence)
		enemy_spawner.queue_sentence_clusters(next_sentence)

func _ensure_enemies_available_for_active_sentence() -> void:
	if not is_endless_typing or enemy_spawner == null or active_sentence.is_empty():
		return
	var remaining_text: String = active_sentence.substr(typed_index)
	var remaining_letters: int = remaining_text.replace(" ", "").length()
	if remaining_letters <= 0:
		return
	if enemy_spawner.get_remaining_queued_and_active_count() < remaining_letters:
		enemy_spawner.queue_sentence_clusters(remaining_text.strip_edges())

func _pick_random_poem_sentence(exclude: String) -> String:
	if POEM_SENTENCES.is_empty():
		return "saya seorang lampu yang"
	if POEM_SENTENCES.size() == 1:
		return POEM_SENTENCES[0]
	var idx: int = randi() % POEM_SENTENCES.size()
	while idx == _last_poem_index or POEM_SENTENCES[idx] == exclude:
		idx = randi() % POEM_SENTENCES.size()
	_last_poem_index = idx
	return POEM_SENTENCES[idx]

func _update_dynamic_speed(delta: float) -> void:
	var cps: float = float(_recent_key_times.size()) / 2.0
	var target_speed: float = clampf(base_speed + cps * 24.0, base_speed, max_speed)
	speed = lerpf(speed, target_speed, minf(1.0, delta * 4.5))
	var camera_controller: CameraController = camera as CameraController
	if camera_controller != null and not is_combat_locked and not _is_sky_dropping:
		camera_controller.speed = speed

func _prune_recent_key_times() -> void:
	var cutoff: float = _elapsed_time - 2.0
	while not _recent_key_times.is_empty() and _recent_key_times[0] < cutoff:
		_recent_key_times.remove_at(0)

func _check_enemy_aggro() -> void:
	if is_combat_locked or _is_respawning or _is_sky_dropping:
		return
	for n: Node in get_tree().get_nodes_in_group(&"slime"):
		if n is Slime and not n.is_queued_for_deletion():
			var s: Slime = n as Slime
			if s.is_dead:
				continue
			var dist: float = s.global_position.x - global_position.x
			if dist > 0.0 and dist <= enemy_aggro_range:
				_trigger_enemy_attack(s)
	for n: Node in get_tree().get_nodes_in_group(&"bat"):
		if n is Bat and not n.is_queued_for_deletion():
			var b: Bat = n as Bat
			if b.is_dead:
				continue
			var dist: float = b.global_position.x - global_position.x
			if dist > 0.0 and dist <= minf(b.swoop_trigger_distance, enemy_aggro_range + 15.0):
				_trigger_enemy_attack(b)

func _trigger_enemy_attack(enemy: Node2D) -> void:
	if enemy is Slime:
		var s: Slime = enemy as Slime
		if not s.attack_hit.is_connected(_on_enemy_attack_hit):
			s.attack_hit.connect(_on_enemy_attack_hit)
		s.attack_player()
	elif enemy is Bat:
		var b: Bat = enemy as Bat
		if not b.attack_hit.is_connected(_on_enemy_attack_hit):
			b.attack_hit.connect(_on_enemy_attack_hit)
		b.swoop_and_attack()

func _on_enemy_attack_hit() -> void:
	if _contact_cooldown_timer > 0.0:
		return
	_contact_cooldown_timer = contact_hit_cooldown
	take_enemy_hit()

func take_enemy_hit() -> void:
	if _is_respawning:
		return
	var enemy_damage: int = maxi(1, roundi(float(max_health) * 0.25))
	health = maxi(0, health - enemy_damage)
	health_changed.emit(health, max_health)
	if health <= 0:
		_handle_death_and_respawn()
		return
	_play_hurt_feedback()

func _play_hurt_feedback() -> void:
	_hurt_anim_timer = 0.28
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Hurt"):
		sprite.play(&"Hurt")
	var tween: Tween = create_tween()
	tween.tween_property(self, ^"modulate", Color(1.5, 0.3, 0.3), 0.1)
	tween.tween_property(self, ^"modulate", Color.WHITE, 0.15)
	player_hurt.emit()

func _check_enemy_contact() -> void:
	if _contact_cooldown_timer > 0.0 or _is_respawning:
		return
	for group_name: StringName in [&"slime", &"bat"]:
		for n: Node in get_tree().get_nodes_in_group(group_name):
			if not (n is Node2D) or n.is_queued_for_deletion():
				continue
			if n is Slime and (n as Slime).is_dead:
				continue
			if n is Bat and (n as Bat).is_dead:
				continue
			var enemy_node: Node2D = n as Node2D
			if absf(enemy_node.global_position.x - global_position.x) <= contact_hit_distance and absf(enemy_node.global_position.y - global_position.y) <= 75.0:
				_contact_cooldown_timer = contact_hit_cooldown
				if break_combo_on_miss:
					_reset_combo()
				take_enemy_hit()
				return

func _update_movement_animation() -> void:
	if sprite == null:
		return
	if _attack_anim_timer > 0.0 or _hurt_anim_timer > 0.0:
		return
	if is_on_floor():
		if absf(velocity.x) > 1.0:
			if sprite.animation != &"Run":
				sprite.play(&"Run")
		else:
			if sprite.animation != &"Idle":
				sprite.play(&"Idle")
	else:
		if velocity.y < 0.0 and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Jump"):
			if sprite.animation != &"Jump":
				sprite.play(&"Jump")
		elif sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Fall"):
			if sprite.animation != &"Fall":
				sprite.play(&"Fall")

func _handle_death_and_respawn() -> void:
	if _is_respawning:
		return
	_is_respawning = true
	is_typing_active = false
	is_tutorial_typing = false
	is_endless_typing = false
	is_combat_locked = true
	velocity = Vector2.ZERO
	_reset_combo()
	if typing_display != null:
		typing_display.hide_display()
	if tutorial_banner != null:
		tutorial_banner.fade_out()
	var camera_controller: CameraController = camera as CameraController
	if camera_controller != null:
		camera_controller.is_paused = true
	player_died.emit()

	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Death"):
		sprite.play(&"Death")
		await sprite.animation_finished
		await get_tree().create_timer(0.25).timeout
		var fade_tween: Tween = create_tween()
		fade_tween.tween_property(self, ^"modulate:a", 0.0, 0.25)
		await fade_tween.finished
	else:
		if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Hurt"):
			sprite.play(&"Hurt")
		var death_tween: Tween = create_tween()
		death_tween.tween_property(self, ^"modulate:a", 0.0, 0.6)
		await death_tween.finished

	skip_tutorial_after_death = true
	respawn_requested.emit()
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.call_deferred(&"reload_current_scene")

func _start_sky_respawn_drop() -> void:
	_is_sky_dropping = true
	position.y = sky_respawn_y
	velocity = Vector2.ZERO
	var camera_controller: CameraController = camera as CameraController
	if camera_controller != null:
		camera_controller.is_paused = true
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"Fall"):
		sprite.play(&"Fall")

func _finish_sky_respawn_drop() -> void:
	_is_sky_dropping = false
	var camera_controller: CameraController = camera as CameraController
	if camera_controller != null:
		camera_controller.is_paused = false
	if sprite != null:
		sprite.play(&"Run")
	if skip_tutorial_after_death:
		_start_endless_typing()

func _remove_tutorial_dolls() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"dool"):
		if is_instance_valid(node):
			node.queue_free()
	if get_parent() != null:
		var d_node: Node = get_parent().get_node_or_null(^"dool")
		if is_instance_valid(d_node):
			d_node.queue_free()

func _register_combo_hit() -> void:
	combo_count += 1
	combo_peak = combo_count
	combo_timer = combo_duration
	if combo_count >= combo_min_display:
		is_combo_displayed = true
	combo_updated.emit(combo_count, 1.0, is_combo_displayed)

func _reset_combo() -> void:
	if combo_count == 0 and not is_combo_displayed and combo_timer <= 0.0:
		return
	combo_count = 0
	combo_peak = 0
	combo_timer = 0.0
	is_combo_displayed = false
	combo_updated.emit(0, 0.0, false)

func _on_sprite_animation_finished() -> void:
	if sprite == null or _is_respawning:
		return
	if sprite.animation == &"Hurt" or sprite.animation == &"Attack" or sprite.animation == &"Attack2":
		if is_combat_locked and is_typing_active:
			sprite.play(&"Idle")

func _handle_rigid_collisions() -> void:
	for i: int in get_slide_collision_count():
		var collision: KinematicCollision2D = get_slide_collision(i)
		var collider: Object = collision.get_collider()
		if collider is RigidBody2D:
			var rigid_body: RigidBody2D = collider as RigidBody2D
			var push_direction: Vector2 = -collision.get_normal()
			var contact_offset: Vector2 = collision.get_position() - rigid_body.global_position
			rigid_body.apply_force(push_direction * push_force, contact_offset)
