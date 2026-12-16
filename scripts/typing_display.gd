class_name TypingDisplay
extends CanvasLayer

signal sentence_shattered(words: PackedStringArray)

const FONT_TYPE: FontFile = preload("res://assets/fonts/TYPE_FONTS.ttf")
const ACTIVE_FONT_SIZE: int = 34
const MIN_ACTIVE_FONT_SIZE: int = 20
const PREVIEW_FONT_SIZE: int = 18

var root_control: Control
var preview_label: Label
var active_holder: Control
var active_label: RichTextLabel
var shatter_layer: Control

var current_sentence: String = ""
var typed_index: int = 0
var next_sentence: String = ""

var _current_font_size: int = ACTIVE_FONT_SIZE
var _falling_words: Array[Dictionary] = []
var _base_active_pos: Vector2 = Vector2.ZERO
var _error_tween: Tween = null

func _ready() -> void:
	layer = 6
	_build_ui()

func _process(delta: float) -> void:
	if _falling_words.is_empty():
		return
	var i: int = _falling_words.size() - 1
	while i >= 0:
		var item: Dictionary = _falling_words[i]
		var lbl: Label = item["label"] as Label
		if not is_instance_valid(lbl):
			_falling_words.remove_at(i)
			i -= 1
			continue
		var vel: Vector2 = item["vel"] as Vector2
		var rot_vel: float = float(item["rot_vel"])
		var age: float = float(item["age"]) + delta
		var lifetime: float = float(item["lifetime"])

		vel.y += 1150.0 * delta
		lbl.position += vel * delta
		lbl.rotation += rot_vel * delta
		if age > lifetime * 0.45:
			var fade_t: float = clampf((age - lifetime * 0.45) / (lifetime * 0.55), 0.0, 1.0)
			lbl.modulate.a = 1.0 - fade_t

		item["vel"] = vel
		item["age"] = age
		if age >= lifetime or lbl.position.y > 760.0:
			lbl.queue_free()
			_falling_words.remove_at(i)
		i -= 1

func _build_ui() -> void:
	root_control = Control.new()
	root_control.name = "TypingRoot"
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.resized.connect(_position_preview_relative_to_active)
	add_child(root_control)

	shatter_layer = Control.new()
	shatter_layer.name = "ShatterLayer"
	shatter_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	shatter_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_control.add_child(shatter_layer)

	# Active sentence holder (responsive across screen, clear of top-left HUD)
	active_holder = Control.new()
	active_holder.name = "ActiveHolder"
	active_holder.anchor_left = 0.0
	active_holder.anchor_right = 1.0
	active_holder.anchor_top = 0.0
	active_holder.anchor_bottom = 0.0
	active_holder.offset_left = 200.0
	active_holder.offset_right = -48.0
	active_holder.offset_top = 160.0
	active_holder.offset_bottom = 226.0
	active_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	active_holder.resized.connect(_position_preview_relative_to_active)
	root_control.add_child(active_holder)

	# Upcoming preview sentence (right-aligned & tilted directly above the right half of the active line)
	preview_label = Label.new()
	preview_label.name = "PreviewSentenceLabel"
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	preview_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	preview_label.rotation_degrees = 4.0
	preview_label.add_theme_font_override(&"font", FONT_TYPE)
	preview_label.add_theme_font_size_override(&"font_size", PREVIEW_FONT_SIZE)
	preview_label.add_theme_color_override(&"font_color", Color(0.88, 0.91, 0.96, 0.42))
	preview_label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.06, 0.1, 0.35))
	preview_label.add_theme_constant_override(&"outline_size", 3)
	preview_label.visible = false
	root_control.add_child(preview_label)

	active_label = RichTextLabel.new()
	active_label.name = "ActiveSentenceLabel"
	active_label.bbcode_enabled = true
	active_label.scroll_active = false
	active_label.fit_content = false
	active_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	active_label.clip_contents = false
	active_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	active_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	active_label.add_theme_font_override(&"normal_font", FONT_TYPE)
	active_label.add_theme_font_override(&"bold_font", FONT_TYPE)
	active_label.add_theme_font_size_override(&"normal_font_size", ACTIVE_FONT_SIZE)
	active_label.add_theme_font_size_override(&"bold_font_size", ACTIVE_FONT_SIZE)
	active_label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.09, 0.92))
	active_label.add_theme_constant_override(&"outline_size", 5)
	active_holder.add_child(active_label)

	_base_active_pos = active_label.position
	hide_display()

func show_sentence(sentence: String, upcoming: String = "", index: int = 0) -> void:
	current_sentence = sentence
	next_sentence = upcoming
	typed_index = clampi(index, 0, sentence.length())
	active_holder.visible = true
	active_label.modulate = Color.WHITE
	active_label.position = _base_active_pos
	_fit_font_size(sentence)
	preview_label.text = upcoming
	preview_label.visible = not upcoming.is_empty()
	_position_preview_relative_to_active()
	_refresh_active_bbcode()

func update_progress(index: int) -> void:
	typed_index = clampi(index, 0, current_sentence.length())
	_refresh_active_bbcode()

func complete_and_shatter(next_active: String = "", next_upcoming: String = "") -> void:
	var finished_sentence: String = current_sentence
	var finished_font_size: int = _current_font_size
	if not finished_sentence.is_empty():
		_spawn_shattered_words(finished_sentence, finished_font_size)

	if next_active.is_empty():
		hide_display()
	else:
		show_sentence(next_active, next_upcoming, 0)
		active_label.modulate.a = 0.0
		active_label.position = _base_active_pos + Vector2(0.0, -16.0)
		var promote_tween: Tween = create_tween()
		promote_tween.tween_property(active_label, ^"modulate:a", 1.0, 0.16)
		promote_tween.parallel().tween_property(active_label, ^"position", _base_active_pos, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func play_error() -> void:
	if active_label == null or not active_holder.visible:
		return
	if _error_tween != null and _error_tween.is_valid():
		_error_tween.kill()
	active_label.position = _base_active_pos
	_error_tween = create_tween()
	_error_tween.tween_property(active_label, ^"modulate", Color(1.0, 0.35, 0.35), 0.05)
	_error_tween.parallel().tween_property(active_label, ^"position:x", _base_active_pos.x - 8.0, 0.04)
	_error_tween.tween_property(active_label, ^"position:x", _base_active_pos.x + 8.0, 0.04)
	_error_tween.tween_property(active_label, ^"position:x", _base_active_pos.x - 5.0, 0.04)
	_error_tween.tween_property(active_label, ^"position:x", _base_active_pos.x, 0.04)
	_error_tween.parallel().tween_property(active_label, ^"modulate", Color.WHITE, 0.1)

func hide_display() -> void:
	current_sentence = ""
	next_sentence = ""
	typed_index = 0
	if active_holder != null:
		active_holder.visible = false
	if preview_label != null:
		preview_label.visible = false

func _position_preview_relative_to_active() -> void:
	if preview_label == null or active_holder == null or next_sentence.is_empty():
		return
	var holder_w: float = active_holder.size.x
	if holder_w <= 10.0:
		holder_w = maxf(400.0, get_viewport().get_visible_rect().size.x - 248.0)

	var active_w: float = FONT_TYPE.get_string_size(current_sentence, HORIZONTAL_ALIGNMENT_LEFT, -1, _current_font_size).x
	var active_left_x: float = active_holder.position.x + (holder_w - active_w) * 0.5
	var active_right_x: float = active_left_x + active_w
	var active_top_y: float = active_holder.position.y

	var preview_text_size: Vector2 = FONT_TYPE.get_string_size(next_sentence, HORIZONTAL_ALIGNMENT_LEFT, -1, PREVIEW_FONT_SIZE)
	var box_size: Vector2 = Vector2(preview_text_size.x + 8.0, preview_text_size.y + 8.0)
	preview_label.size = box_size
	preview_label.pivot_offset = box_size * 0.5

	var rot_rad: float = deg_to_rad(absf(preview_label.rotation_degrees))
	var right_tip_drop: float = (box_size.x * 0.5) * sin(rot_rad)
	var target_x: float = maxf(active_holder.position.x, active_right_x - box_size.x)
	var target_y: float = active_top_y - box_size.y - 10.0 - right_tip_drop
	preview_label.position = Vector2(target_x, target_y)

func _fit_font_size(sentence: String) -> void:
	var available_width: float = active_holder.size.x - 32.0
	if available_width <= 100.0:
		available_width = maxf(400.0, get_viewport().get_visible_rect().size.x - 280.0)

	var chosen_size: int = ACTIVE_FONT_SIZE
	while chosen_size > MIN_ACTIVE_FONT_SIZE:
		var measured_w: float = FONT_TYPE.get_string_size(sentence, HORIZONTAL_ALIGNMENT_LEFT, -1, chosen_size).x
		if measured_w <= available_width:
			break
		chosen_size -= 2

	_current_font_size = chosen_size
	if active_label != null:
		active_label.add_theme_font_size_override(&"normal_font_size", _current_font_size)
		active_label.add_theme_font_size_override(&"bold_font_size", _current_font_size)

func _refresh_active_bbcode() -> void:
	if active_label == null:
		return
	var typed_part: String = _escape_bbcode(current_sentence.substr(0, typed_index))
	var current_char: String = ""
	var rest_part: String = ""
	if typed_index < current_sentence.length():
		current_char = _escape_bbcode(current_sentence.substr(typed_index, 1))
		rest_part = _escape_bbcode(current_sentence.substr(typed_index + 1))

	var bbcode: String = "[center]"
	if not typed_part.is_empty():
		bbcode += "[color=#FFFFFF]" + typed_part + "[/color]"
	if not current_char.is_empty():
		if current_char == " ":
			bbcode += "[color=#FFE680][u] [/u][/color]"
		else:
			bbcode += "[color=#FFE680][u]" + current_char + "[/u][/color]"
	if not rest_part.is_empty():
		bbcode += "[color=#C2CBD97A]" + rest_part + "[/color]"
	bbcode += "[/center]"
	active_label.text = bbcode

func _spawn_shattered_words(sentence: String, font_size: int) -> void:
	var words: PackedStringArray = sentence.split(" ", false)
	if words.is_empty():
		return

	var total_size: Vector2 = FONT_TYPE.get_string_size(sentence, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var holder_rect: Rect2 = active_holder.get_global_rect()
	var start_x: float = holder_rect.position.x + (holder_rect.size.x - total_size.x) * 0.5
	var start_y: float = holder_rect.position.y + 4.0

	var search_from: int = 0
	for word_idx: int in range(words.size()):
		var w: String = words[word_idx]
		var char_pos: int = sentence.find(w, search_from)
		if char_pos < 0:
			char_pos = search_from
		search_from = char_pos + w.length()

		var prefix: String = sentence.substr(0, char_pos)
		var x_offset: float = FONT_TYPE.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var word_size: Vector2 = FONT_TYPE.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)

		var lbl: Label = Label.new()
		lbl.text = w
		lbl.add_theme_font_override(&"font", FONT_TYPE)
		lbl.add_theme_font_size_override(&"font_size", font_size)
		lbl.add_theme_color_override(&"font_color", Color.WHITE)
		lbl.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.09, 0.92))
		lbl.add_theme_constant_override(&"outline_size", 5)
		lbl.position = Vector2(start_x + x_offset, start_y)
		lbl.size = word_size
		lbl.pivot_offset = word_size * 0.5
		shatter_layer.add_child(lbl)

		var spread_dir: float = float(word_idx) - (float(words.size() - 1) * 0.5)
		var vx: float = spread_dir * 45.0 + randf_range(-55.0, 55.0)
		var vy: float = randf_range(-160.0, -55.0)
		_falling_words.append({
			"label": lbl,
			"vel": Vector2(vx, vy),
			"rot_vel": randf_range(-2.4, 2.4),
			"age": 0.0,
			"lifetime": 1.35,
		})

	sentence_shattered.emit(words)

func _escape_bbcode(raw: String) -> String:
	return raw.replace("[", "[lb]").replace("]", "[rb]")
