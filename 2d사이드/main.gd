extends Node2D
# 맵 씬 루트에 붙이는 스크립트: 선택한 캐릭터를 생성해서 배치하고, 맵 배경음악을 재생합니다. (Godot 4.x)
#
# 씬 구조:
# Main (Node2D)  <- 이 스크립트
# ├─ PlayerSpawn (Marker2D)   <- 캐릭터가 나타날 위치
# └─ ... (맵, 보스 등)

# 선택창을 거치지 않고 main.tscn을 바로 실행해 테스트할 때 쓸 캐릭터 (비워두면 생성 안 함)
@export var default_character_scene: PackedScene

@export_group("배경음악")
@export var music: AudioStream                       ## 이 맵의 배경음악 (비워두면 재생 안 함)
@export_range(-40.0, 6.0, 0.5) var music_volume_db: float = -6.0
@export var music_bus: StringName = &"Master"        ## 음악 전용 버스가 있으면 이름 지정
@export var music_fade_in: float = 1.0               ## 시작할 때 서서히 커지는 시간(초)
@export var phase2_music: AudioStream                ## 보스 2페이즈에서 바꿀 음악 (비워두면 그대로)
@export var phase2_music_fade: float = 1.5           ## 음악 교체 크로스페이드 시간(초)

@export_group("보스 처치 화면")
@export_file("*.tscn") var lobby_scene: String = ""  ## 버튼을 누르면 돌아갈 로비 씬 (비우면 프로젝트의 메인 씬)
@export var felled_text: String = "BOSS FELLED"
@export var felled_color: Color = Color(0.95, 0.8, 0.35)
@export var felled_font_size: int = 96
@export var felled_delay: float = 1.5                ## 보스가 쓰러지고 이 시간(초) 뒤에 화면이 나타남
@export var button_text: String = "다시 플레이하기"
@export var felled_sound: AudioStream                ## 화면이 나타날 때 재생할 소리 (비워두면 없음)

@onready var spawn_point: Marker2D = $PlayerSpawn

var _music_player: AudioStreamPlayer
var _phase2_started: bool = false
var _bosses_alive: int = 0
var _felled_shown: bool = false


func _ready() -> void:
	_start_music()
	_connect_bosses.call_deferred()

	var scene: PackedScene = GameState.get_character_scene()
	if scene == null:
		scene = default_character_scene
	if scene == null:
		push_warning("생성할 캐릭터가 없어요. 선택창을 거쳐 오거나 default_character_scene을 지정하세요.")
		return

	var player := scene.instantiate()
	add_child(player)
	if player is Node2D:
		player.global_position = spawn_point.global_position


# ---------- 배경음악 ----------
func _start_music() -> void:
	if music == null:
		return
	_music_player = _make_player(music)
	_music_player.volume_db = -60.0 if music_fade_in > 0.0 else music_volume_db
	_music_player.play()
	if music_fade_in > 0.0:
		create_tween().tween_property(_music_player, "volume_db", music_volume_db, music_fade_in)


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = music_bus
	p.volume_db = music_volume_db
	# 반복 재생: 스트림에 loop 속성이 있으면 켜고, 아니면 끝날 때 다시 재생
	if "loop" in stream:
		stream.loop = true
	p.finished.connect(p.play)
	add_child(p)
	return p


func _on_boss_phase_changed(phase: int) -> void:
	if phase < 2 or _phase2_started or phase2_music == null:
		return
	_phase2_started = true
	var old := _music_player
	var fade: float = maxf(phase2_music_fade, 0.01)
	_music_player = _make_player(phase2_music)
	_music_player.volume_db = -60.0
	_music_player.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_music_player, "volume_db", music_volume_db, fade)
	if old != null:
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.chain().tween_callback(old.queue_free)


# ---------- 보스 신호 연결 (2페이즈 음악 / 처치 화면) ----------
func _connect_bosses() -> void:
	await get_tree().process_frame  # 보스들이 씬에 모두 들어온 뒤 연결
	for b in get_tree().get_nodes_in_group("boss"):
		if phase2_music != null and b.has_signal("phase_changed") and not b.phase_changed.is_connected(_on_boss_phase_changed):
			b.phase_changed.connect(_on_boss_phase_changed)
		if b.has_signal("died") and not b.died.is_connected(_on_boss_died):
			b.died.connect(_on_boss_died)
			_bosses_alive += 1


func _on_boss_died() -> void:
	_bosses_alive -= 1
	if _bosses_alive > 0 or _felled_shown:
		return  # 보스가 여럿이면 모두 쓰러졌을 때만
	_felled_shown = true
	await get_tree().create_timer(maxf(felled_delay, 0.0)).timeout
	_show_felled_screen()


# ---------- 보스 처치 화면 ----------
func _show_felled_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # 뒤의 게임이 클릭되지 않게
	layer.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 48)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(box)

	var label := Label.new()
	label.text = felled_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", felled_font_size)
	label.add_theme_color_override("font_color", felled_color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 12)
	box.add_child(label)

	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(260, 64)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 26)
	button.pressed.connect(_on_replay_pressed)
	box.add_child(button)
	button.grab_focus()

	# 서서히 나타남
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, 1.0)

	if felled_sound != null:
		var sfx := AudioStreamPlayer.new()
		sfx.stream = felled_sound
		layer.add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()


func _on_replay_pressed() -> void:
	get_tree().paused = false
	if lobby_scene != "" and ResourceLoader.exists(lobby_scene):
		get_tree().change_scene_to_file(lobby_scene)
		return
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene != "":
		get_tree().change_scene_to_file(main_scene)
	else:
		push_warning("돌아갈 로비 씬이 없어요. 맵 루트의 lobby_scene 을 지정하세요.")
