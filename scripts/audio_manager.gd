class_name AudioManager
extends Node

signal slash_sfx_played(stream: AudioStream)
signal slime_death_sfx_played(stream: AudioStream)

const DEFAULT_BGM_STREAM: AudioStream = preload("res://assets/sound/bgm/backgroundmusicmaster-pixel-adventure-382649.mp3")
const DEFAULT_SLASH_STREAMS: Array[AudioStream] = [
	preload("res://assets/sound/sfx/slash/yodguard-sword_slashing-2-382396.mp3"),
	preload("res://assets/sound/sfx/slash/yodguard-sword_slashing-4-382399.mp3"),
	preload("res://assets/sound/sfx/slash/yodguard-sword_slashing-5-382397.mp3"),
	preload("res://assets/sound/sfx/slash/yodguard-sword_slashing-6-382395.mp3"),
]
const DEFAULT_SLIME_DEATH_STREAM: AudioStream = preload("res://assets/sound/sfx/slime_death/universfield-slime-impact-352473.mp3")

@export var player_sprite: AnimatedSprite2D
@export var attack_animation_name: StringName = &"Attack"

@export_group("BGM")
@export var bgm_stream: AudioStream
@export var bgm_volume_db: float = -10.0
@export var bgm_autoplay: bool = true

@export_group("SFX")
@export var slash_sfx_streams: Array[AudioStream] = []
@export var slime_death_sfx_stream: AudioStream
@export var sfx_volume_db: float = -2.0
@export var slime_death_volume_db: float = -2.0
@export var sfx_pitch_variation: float = 0.04
@export var sfx_pool_size: int = 4

var bgm_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var _last_slash_index: int = -1
var _next_sfx_player_index: int = 0

func _ready() -> void:
	if bgm_stream == null:
		bgm_stream = DEFAULT_BGM_STREAM
	if slash_sfx_streams.is_empty():
		slash_sfx_streams.assign(DEFAULT_SLASH_STREAMS)
	if slime_death_sfx_stream == null:
		slime_death_sfx_stream = DEFAULT_SLIME_DEATH_STREAM

	_setup_bgm_player()
	_setup_sfx_pool()
	_connect_player_sprite()
	_connect_existing_slimes()

	if not get_tree().node_added.is_connected(_on_scene_node_added):
		get_tree().node_added.connect(_on_scene_node_added)

	if bgm_autoplay:
		play_bgm()

func _exit_tree() -> void:
	if get_tree() != null and get_tree().node_added.is_connected(_on_scene_node_added):
		get_tree().node_added.disconnect(_on_scene_node_added)
	if bgm_player != null:
		bgm_player.stop()
		bgm_player.stream = null
	for player: AudioStreamPlayer in sfx_players:
		if player != null:
			player.stop()
			player.stream = null

func play_bgm() -> void:
	if bgm_player == null or bgm_stream == null:
		return
	if bgm_stream is AudioStreamMP3:
		(bgm_stream as AudioStreamMP3).loop = true
	bgm_player.stream = bgm_stream
	bgm_player.volume_db = bgm_volume_db
	if not bgm_player.playing:
		bgm_player.play()

func stop_bgm() -> void:
	if bgm_player != null and bgm_player.playing:
		bgm_player.stop()

func play_slash_sfx() -> void:
	var stream: AudioStream = _pick_random_slash_stream()
	if stream == null or sfx_players.is_empty():
		return
	_play_sfx_stream(stream, sfx_volume_db)
	slash_sfx_played.emit(stream)

func play_slime_death_sfx() -> void:
	if slime_death_sfx_stream == null or sfx_players.is_empty():
		return
	_play_sfx_stream(slime_death_sfx_stream, slime_death_volume_db)
	slime_death_sfx_played.emit(slime_death_sfx_stream)

func _play_sfx_stream(stream: AudioStream, volume_db: float) -> void:
	var player: AudioStreamPlayer = _get_available_sfx_player()
	player.stream = stream
	player.volume_db = volume_db
	if sfx_pitch_variation > 0.0:
		player.pitch_scale = randf_range(1.0 - sfx_pitch_variation, 1.0 + sfx_pitch_variation)
	else:
		player.pitch_scale = 1.0
	player.play()

func _setup_bgm_player() -> void:
	bgm_player = AudioStreamPlayer.new()
	bgm_player.name = "BGMPlayer"
	bgm_player.volume_db = bgm_volume_db
	bgm_player.finished.connect(_on_bgm_finished)
	add_child(bgm_player)

func _setup_sfx_pool() -> void:
	var count: int = maxi(1, sfx_pool_size)
	for i: int in range(count):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SFXPlayer_%d" % i
		player.volume_db = sfx_volume_db
		add_child(player)
		sfx_players.append(player)

func _connect_player_sprite() -> void:
	if player_sprite == null and get_parent() != null:
		player_sprite = get_parent().get_node_or_null(^"Player/PlayerSprites") as AnimatedSprite2D
	if player_sprite != null and not player_sprite.animation_changed.is_connected(_on_player_animation_changed):
		player_sprite.animation_changed.connect(_on_player_animation_changed)

func _connect_existing_slimes() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"slime"):
		_connect_slime_node(node)

func _on_scene_node_added(node: Node) -> void:
	_connect_slime_node(node)

func _connect_slime_node(node: Node) -> void:
	if node is Slime:
		var slime: Slime = node as Slime
		if not slime.defeated.is_connected(_on_slime_defeated):
			slime.defeated.connect(_on_slime_defeated)

func _on_slime_defeated() -> void:
	play_slime_death_sfx()

func _on_player_animation_changed() -> void:
	if player_sprite == null:
		return
	if player_sprite.animation == attack_animation_name or player_sprite.animation == &"Attack2":
		play_slash_sfx()

func _on_bgm_finished() -> void:
	if bgm_autoplay and bgm_player != null and bgm_player.stream != null:
		bgm_player.play()

func _pick_random_slash_stream() -> AudioStream:
	var valid_streams: Array[AudioStream] = []
	for s: AudioStream in slash_sfx_streams:
		if s != null:
			valid_streams.append(s)
	if valid_streams.is_empty():
		return null
	if valid_streams.size() == 1:
		return valid_streams[0]
	var idx: int = randi() % valid_streams.size()
	while idx == _last_slash_index:
		idx = randi() % valid_streams.size()
	_last_slash_index = idx
	return valid_streams[idx]

func _get_available_sfx_player() -> AudioStreamPlayer:
	for player: AudioStreamPlayer in sfx_players:
		if not player.playing:
			return player
	var fallback: AudioStreamPlayer = sfx_players[_next_sfx_player_index]
	_next_sfx_player_index = (_next_sfx_player_index + 1) % sfx_players.size()
	return fallback
