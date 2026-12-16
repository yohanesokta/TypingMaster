class_name PlayerHUD
extends CanvasLayer

const FONT_TYPE: FontFile = preload("res://assets/fonts/TYPE_FONTS.ttf")
const FONT_DIALOG: FontFile = preload("res://assets/fonts/DIALOG_FONTS.ttf")
const SAMURAI_IDLE_TEX: Texture2D = preload("res://assets/character/Samurai/Idle.png")
const SAMURAI_HURT_TEX: Texture2D = preload("res://assets/character/Samurai/Take Hit.png")
const SAMURAI_DEATH_TEX: Texture2D = preload("res://assets/character/Samurai/Death.png")

@export var player: Player
@export var character_name: String = "samurai"

var health_bar: SlantedHealthBar
var portrait_sprite: AnimatedSprite2D
var portrait_bg: Panel
var combo_container: Control
var combo_number_label: Label
var combo_hits_label: Label
var combo_timer_bar: ComboTimerBar

var _target_health_ratio: float = 1.0
var _displayed_health_ratio: float = 1.0
var _is_player_dead: bool = false

class SlantedHealthBar extends Control:
	var fill_ratio: float = 1.0:
		set(value):
			fill_ratio = clampf(value, 0.0, 1.0)
			queue_redraw()
	var slant: float = 24.0
	var fill_color: Color = Color(0.86, 0.13, 0.15)
	var track_color: Color = Color(0.16, 0.15, 0.19, 0.9)
	var border_color: Color = Color.BLACK
	var border_width: float = 4.5

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= slant or h <= 0.0:
			return
		var outer: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(w - slant, 0.0),
			Vector2(w, h),
			Vector2(0.0, h),
		])
		draw_colored_polygon(outer, track_color)

		if fill_ratio > 0.001:
			var usable_w: float = w - slant
			var top_x: float = usable_w * fill_ratio
			var bot_x: float = minf(w, top_x + slant)
			var fill_poly: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, 0.0),
				Vector2(top_x, 0.0),
				Vector2(bot_x, h),
				Vector2(0.0, h),
			])
			draw_colored_polygon(fill_poly, fill_color)

		var outline: PackedVector2Array = PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(w - slant, 0.0),
			Vector2(w, h),
			Vector2(0.0, h),
			Vector2(0.0, 0.0),
		])
		draw_polyline(outline, border_color, border_width, true)

class ComboTimerBar extends Control:
	var fill_ratio: float = 1.0:
		set(value):
			fill_ratio = clampf(value, 0.0, 1.0)
			queue_redraw()
	var fill_color: Color = Color(0.95, 0.97, 1.0)
	var track_color: Color = Color(0.14, 0.19, 0.34)
	var border_color: Color = Color(0.08, 0.11, 0.2)

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		draw_rect(rect, track_color, true)
		if fill_ratio > 0.001:
			var fill_w: float = maxf(0.0, (size.x - 4.0) * fill_ratio)
			draw_rect(Rect2(2.0, 2.0, fill_w, maxf(0.0, size.y - 4.0)), fill_color, true)
		draw_rect(rect, border_color, false, 2.0)

func _ready() -> void:
	layer = 5
	_build_ui()
	_connect_player()

func _process(delta: float) -> void:
	if not is_equal_approx(_displayed_health_ratio, _target_health_ratio):
		_displayed_health_ratio = lerpf(_displayed_health_ratio, _target_health_ratio, minf(1.0, delta * 12.0))
		if absf(_displayed_health_ratio - _target_health_ratio) < 0.002:
			_displayed_health_ratio = _target_health_ratio
		if health_bar != null:
			health_bar.fill_ratio = _displayed_health_ratio

func _build_ui() -> void:
	var root_control: Control = Control.new()
	root_control.name = "HUDRoot"
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_control)

	# 1. Slanted Health Bar (drawn behind the right side of the circular portrait)
	health_bar = SlantedHealthBar.new()
	health_bar.name = "HealthBar"
	health_bar.position = Vector2(96.0, 48.0)
	health_bar.size = Vector2(276.0, 24.0)
	health_bar.fill_ratio = 1.0
	root_control.add_child(health_bar)

	# 2. Character Name ("samurai") above health bar
	var name_label: Label = Label.new()
	name_label.name = "NameLabel"
	name_label.text = character_name
	name_label.position = Vector2(124.0, 18.0)
	name_label.add_theme_font_override(&"font", FONT_TYPE)
	name_label.add_theme_font_size_override(&"font_size", 22)
	name_label.add_theme_color_override(&"font_color", Color.WHITE)
	name_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override(&"outline_size", 5)
	root_control.add_child(name_label)

	# 3. Circular Portrait Container (clipped circle + animated Samurai sprite + thick black border)
	var portrait_diameter: float = 104.0
	var portrait_pos: Vector2 = Vector2(16.0, 14.0)

	portrait_bg = Panel.new()
	portrait_bg.name = "PortraitClip"
	portrait_bg.position = portrait_pos
	portrait_bg.size = Vector2(portrait_diameter, portrait_diameter)
	portrait_bg.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var bg_style: StyleBoxFlat = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.49, 0.49, 0.49)
	bg_style.set_corner_radius_all(int(portrait_diameter * 0.5))
	portrait_bg.add_theme_stylebox_override(&"panel", bg_style)
	root_control.add_child(portrait_bg)

	portrait_sprite = AnimatedSprite2D.new()
	portrait_sprite.name = "PortraitSprite"
	portrait_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_sprite.sprite_frames = _build_portrait_sprite_frames()
	var portrait_scale: float = 3.1
	portrait_sprite.scale = Vector2(portrait_scale, portrait_scale)
	# Frame is 200x200 (center 100, 100); Ronin hat/eye/scarf center is at (98, 83.5) -> offset (-2.0, -16.5)
	var face_offset: Vector2 = Vector2(-2.0, -16.5)
	var circle_center: Vector2 = Vector2(portrait_diameter * 0.5, portrait_diameter * 0.5)
	portrait_sprite.position = circle_center - face_offset * portrait_scale
	portrait_sprite.animation_finished.connect(_on_portrait_animation_finished)
	portrait_sprite.play(&"Idle")
	portrait_bg.add_child(portrait_sprite)

	var portrait_ring: Panel = Panel.new()
	portrait_ring.name = "PortraitRing"
	portrait_ring.position = portrait_pos
	portrait_ring.size = Vector2(portrait_diameter, portrait_diameter)
	portrait_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_style: StyleBoxFlat = StyleBoxFlat.new()
	ring_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	ring_style.set_corner_radius_all(int(portrait_diameter * 0.5))
	ring_style.set_border_width_all(6)
	ring_style.border_color = Color.BLACK
	portrait_ring.add_theme_stylebox_override(&"panel", ring_style)
	root_control.add_child(portrait_ring)

	# 4. Combo Counter + Time Bar (below portrait, hidden until combo >= 8)
	combo_container = Control.new()
	combo_container.name = "ComboContainer"
	combo_container.position = Vector2(26.0, 126.0)
	combo_container.size = Vector2(220.0, 56.0)
	combo_container.visible = false
	root_control.add_child(combo_container)

	combo_number_label = Label.new()
	combo_number_label.name = "ComboNumberLabel"
	combo_number_label.text = "000"
	combo_number_label.position = Vector2(0.0, 0.0)
	combo_number_label.add_theme_font_override(&"font", FONT_TYPE)
	combo_number_label.add_theme_font_size_override(&"font_size", 30)
	combo_number_label.add_theme_color_override(&"font_color", Color.WHITE)
	combo_number_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	combo_number_label.add_theme_constant_override(&"outline_size", 5)
	combo_container.add_child(combo_number_label)

	combo_hits_label = Label.new()
	combo_hits_label.name = "ComboHitsLabel"
	combo_hits_label.text = "HITS"
	combo_hits_label.position = Vector2(2.0, 34.0)
	combo_hits_label.add_theme_font_override(&"font", FONT_DIALOG)
	combo_hits_label.add_theme_font_size_override(&"font_size", 14)
	combo_hits_label.add_theme_color_override(&"font_color", Color.WHITE)
	combo_hits_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	combo_hits_label.add_theme_constant_override(&"outline_size", 4)
	combo_container.add_child(combo_hits_label)

	combo_timer_bar = ComboTimerBar.new()
	combo_timer_bar.name = "ComboTimerBar"
	combo_timer_bar.position = Vector2(84.0, 13.0)
	combo_timer_bar.size = Vector2(104.0, 12.0)
	combo_timer_bar.fill_ratio = 1.0
	combo_container.add_child(combo_timer_bar)

func _build_portrait_sprite_frames() -> SpriteFrames:
	var sf: SpriteFrames = SpriteFrames.new()
	if sf.has_animation(&"default"):
		sf.remove_animation(&"default")

	sf.add_animation(&"Idle")
	sf.set_animation_loop(&"Idle", true)
	sf.set_animation_speed(&"Idle", 8.0)
	for i: int in range(8):
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = SAMURAI_IDLE_TEX
		atlas.region = Rect2(float(i * 200), 0.0, 200.0, 200.0)
		sf.add_frame(&"Idle", atlas)

	sf.add_animation(&"Hurt")
	sf.set_animation_loop(&"Hurt", false)
	sf.set_animation_speed(&"Hurt", 12.0)
	for i: int in range(4):
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = SAMURAI_HURT_TEX
		atlas.region = Rect2(float(i * 200), 0.0, 200.0, 200.0)
		sf.add_frame(&"Hurt", atlas)

	sf.add_animation(&"Death")
	sf.set_animation_loop(&"Death", false)
	sf.set_animation_speed(&"Death", 8.0)
	for i: int in range(6):
		var atlas: AtlasTexture = AtlasTexture.new()
		atlas.atlas = SAMURAI_DEATH_TEX
		atlas.region = Rect2(float(i * 200), 0.0, 200.0, 200.0)
		sf.add_frame(&"Death", atlas)

	return sf

func _connect_player() -> void:
	if player == null and get_parent() != null:
		player = get_parent().get_node_or_null(^"Player") as Player
	if player == null:
		return

	if not player.health_changed.is_connected(_on_player_health_changed):
		player.health_changed.connect(_on_player_health_changed)
	if not player.player_hurt.is_connected(_on_player_hurt):
		player.player_hurt.connect(_on_player_hurt)
	if not player.player_died.is_connected(_on_player_died):
		player.player_died.connect(_on_player_died)
	if not player.combo_updated.is_connected(_on_player_combo_updated):
		player.combo_updated.connect(_on_player_combo_updated)

	_on_player_health_changed(player.health, player.max_health)
	_displayed_health_ratio = _target_health_ratio
	if health_bar != null:
		health_bar.fill_ratio = _displayed_health_ratio
	_on_player_combo_updated(player.combo_count, 0.0, player.is_combo_displayed)

func _on_player_health_changed(current_health: int, max_health: int) -> void:
	if max_health <= 0:
		_target_health_ratio = 0.0
	else:
		_target_health_ratio = clampf(float(current_health) / float(max_health), 0.0, 1.0)

func _on_player_hurt() -> void:
	if portrait_sprite != null:
		portrait_sprite.play(&"Hurt")
	if portrait_bg != null:
		var tween: Tween = create_tween()
		tween.tween_property(portrait_bg, ^"modulate", Color(1.4, 0.45, 0.45), 0.08)
		tween.tween_property(portrait_bg, ^"modulate", Color.WHITE, 0.18)

func _on_player_died() -> void:
	_is_player_dead = true
	if portrait_sprite != null:
		if portrait_sprite.sprite_frames != null and portrait_sprite.sprite_frames.has_animation(&"Death"):
			portrait_sprite.play(&"Death")
		else:
			portrait_sprite.play(&"Hurt")
	if portrait_bg != null:
		var tween: Tween = create_tween()
		tween.tween_property(portrait_bg, ^"modulate", Color(1.4, 0.35, 0.35), 0.12)
		tween.tween_property(portrait_bg, ^"modulate", Color(0.45, 0.4, 0.45), 0.35)

func _on_portrait_animation_finished() -> void:
	if _is_player_dead:
		return
	if portrait_sprite != null and portrait_sprite.animation == &"Hurt":
		portrait_sprite.play(&"Idle")

func _on_player_combo_updated(combo_count: int, time_ratio: float, is_visible: bool) -> void:
	if combo_container == null:
		return
	combo_container.visible = is_visible and combo_count > 0
	if combo_container.visible:
		combo_number_label.text = "%03d" % combo_count
		combo_timer_bar.fill_ratio = time_ratio
