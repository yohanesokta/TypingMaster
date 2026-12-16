class_name StrikeZoneMarker
extends Node2D

const FONT_TYPE: FontFile = preload("res://assets/fonts/TYPE_FONTS.ttf")

@export var line_top_y: float = 320.0
@export var line_bottom_y: float = 533.0
@export var dash_length: float = 10.0
@export var dash_gap: float = 8.0

@export var perfect_idle_color: Color = Color(1.0, 0.92, 0.45, 0.65)
@export var perfect_active_color: Color = Color(1.0, 0.92, 0.25, 0.98)
@export var early_color: Color = Color(0.38, 0.82, 1.0, 0.9)
@export var late_color: Color = Color(1.0, 0.56, 0.24, 0.9)
@export var whiff_color: Color = Color(1.0, 0.28, 0.28, 0.95)

var player: Player = null
var active_zone: String = ""
var is_target_ready: bool = false
var _whiff_flash_timer: float = 0.0
var _pulse_time: float = 0.0

func _ready() -> void:
	top_level = true
	z_index = 2
	visible = false
	if player == null and get_parent() is Player:
		player = get_parent() as Player
	if player != null:
		if not player.sword_whiffed.is_connected(_on_sword_whiffed):
			player.sword_whiffed.connect(_on_sword_whiffed)
		if not player.hit_judged.is_connected(_on_hit_judged):
			player.hit_judged.connect(_on_hit_judged)

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		visible = false
		return

	var should_show: bool = player.is_endless_typing and not player._is_respawning and not player._is_sky_dropping
	visible = should_show
	if not visible:
		return

	global_position = Vector2(player.global_position.x, 0.0)
	active_zone = player.get_active_target_zone()
	is_target_ready = not active_zone.is_empty()
	_pulse_time += delta * 6.5
	if _whiff_flash_timer > 0.0:
		_whiff_flash_timer = maxf(0.0, _whiff_flash_timer - delta)
	queue_redraw()

func _on_sword_whiffed() -> void:
	_whiff_flash_timer = 0.18
	queue_redraw()

func _on_hit_judged(judgement: String, enemy: Node2D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var popup_x: float = player.perfect_line_x
	var popup_y: float = line_top_y + 18.0
	if is_instance_valid(enemy):
		popup_x = clampf(enemy.global_position.x - global_position.x, player.late_min_x, player.early_max_x)
		popup_y = clampf(enemy.global_position.y - 54.0, line_top_y - 10.0, line_bottom_y - 70.0)
	_spawn_judgement_popup(judgement, Vector2(popup_x, popup_y))

func _spawn_judgement_popup(judgement: String, local_pos: Vector2) -> void:
	var lbl: Label = Label.new()
	var text_color: Color = perfect_active_color
	var font_sz: int = 22
	if judgement == "PERFECT":
		lbl.text = "PERFECT!"
		text_color = Color(1.0, 0.92, 0.25)
		font_sz = 26
	elif judgement == "EARLY":
		lbl.text = "EARLY"
		text_color = Color(0.42, 0.86, 1.0)
	else:
		lbl.text = "LATE"
		text_color = Color(1.0, 0.6, 0.26)

	lbl.add_theme_font_override(&"font", FONT_TYPE)
	lbl.add_theme_font_size_override(&"font_size", font_sz)
	lbl.add_theme_color_override(&"font_color", text_color)
	lbl.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.08, 0.95))
	lbl.add_theme_constant_override(&"outline_size", 5)

	var text_size: Vector2 = FONT_TYPE.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz)
	lbl.position = local_pos - Vector2(text_size.x * 0.5, text_size.y * 0.5)
	lbl.size = text_size
	lbl.pivot_offset = text_size * 0.5
	lbl.scale = Vector2(0.75, 0.75)
	add_child(lbl)

	var tween: Tween = lbl.create_tween()
	tween.tween_property(lbl, ^"scale", Vector2(1.15, 1.15), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, ^"position:y", lbl.position.y - 28.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, ^"scale", Vector2.ONE, 0.08)
	tween.tween_property(lbl, ^"modulate:a", 0.0, 0.25)
	tween.tween_callback(lbl.queue_free)

func _draw() -> void:
	if player == null:
		return

	var late_start: float = player.late_min_x
	var perfect_center: float = player.perfect_line_x
	var perfect_left: float = perfect_center - player.perfect_half_width
	var perfect_right: float = perfect_center + player.perfect_half_width
	var early_end: float = player.early_max_x
	var zone_h: float = line_bottom_y - line_top_y

	# 1. LATE zone (between Samurai and PERFECT zone)
	var late_alpha: float = 0.48 if active_zone == "LATE" else 0.20
	draw_rect(
		Rect2(late_start, line_bottom_y - 6.0, maxf(0.0, perfect_left - late_start), 6.0),
		Color(late_color.r, late_color.g, late_color.b, late_alpha),
		true
	)
	if active_zone == "LATE":
		draw_rect(
			Rect2(late_start, line_top_y, maxf(0.0, perfect_left - late_start), zone_h),
			Color(late_color.r, late_color.g, late_color.b, 0.09),
			true
		)

	# 2. EARLY zone (ahead of PERFECT zone to the right)
	var early_alpha: float = 0.48 if active_zone == "EARLY" else 0.20
	draw_rect(
		Rect2(perfect_right, line_bottom_y - 6.0, maxf(0.0, early_end - perfect_right), 6.0),
		Color(early_color.r, early_color.g, early_color.b, early_alpha),
		true
	)
	if active_zone == "EARLY":
		draw_rect(
			Rect2(perfect_right, line_top_y, maxf(0.0, early_end - perfect_right), zone_h),
			Color(early_color.r, early_color.g, early_color.b, 0.09),
			true
		)
	# Subtle outer tick at the edge of EARLY zone
	draw_line(
		Vector2(early_end, line_bottom_y - 14.0),
		Vector2(early_end, line_bottom_y),
		Color(early_color.r, early_color.g, early_color.b, 0.45),
		2.0,
		true
	)

	# 3. PERFECT zone band + dashed center line (the main line = PERFECT only!)
	var perf_band_alpha: float = 0.20 if active_zone == "PERFECT" else 0.07
	draw_rect(
		Rect2(perfect_left, line_top_y, perfect_right - perfect_left, zone_h),
		Color(perfect_active_color.r, perfect_active_color.g, perfect_active_color.b, perf_band_alpha),
		true
	)
	draw_rect(
		Rect2(perfect_left, line_bottom_y - 7.0, perfect_right - perfect_left, 7.0),
		Color(perfect_active_color.r, perfect_active_color.g, perfect_active_color.b, 0.85 if active_zone == "PERFECT" else 0.45),
		true
	)

	var line_color: Color = perfect_idle_color
	var line_width: float = 2.5
	if _whiff_flash_timer > 0.0:
		line_color = whiff_color
		line_width = 3.5
	elif active_zone == "PERFECT":
		var pulse: float = 0.85 + 0.15 * sin(_pulse_time)
		line_color = Color(perfect_active_color.r, perfect_active_color.g, perfect_active_color.b, perfect_active_color.a * pulse)
		line_width = 3.5

	# Vertical dashed PERFECT line
	var y: float = line_top_y
	while y < line_bottom_y:
		var seg_end: float = minf(y + dash_length, line_bottom_y)
		draw_line(Vector2(perfect_center, y), Vector2(perfect_center, seg_end), line_color, line_width, true)
		y += dash_length + dash_gap

	# Crisp top & bottom chevrons marking the PERFECT line
	var tri_size: float = 6.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(perfect_center - tri_size, line_top_y - tri_size),
		Vector2(perfect_center + tri_size, line_top_y - tri_size),
		Vector2(perfect_center, line_top_y + 2.0),
	]), line_color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(perfect_center - tri_size, line_bottom_y),
		Vector2(perfect_center + tri_size, line_bottom_y),
		Vector2(perfect_center, line_bottom_y - tri_size - 2.0),
	]), line_color)
