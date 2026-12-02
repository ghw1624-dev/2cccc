extends CanvasLayer
# 게임 오버 화면 (Godot 4.x): 플레이어가 쓰러지면 어두운 화면에 "GAME OVER"와 버튼이 나타납니다. 화면은 코드가 만들어요.
#
# 사용법: 메인 씬에 CanvasLayer 노드를 추가하고 이 스크립트를 붙이세요.
#   - "player" 그룹의 캐릭터(misa.gd)의 died 신호를 자동으로 연결해요.
#   - 쓰러지는 연출이 끝나도록 Show Delay 만큼 기다린 뒤 화면을 띄우고, 게임을 일시정지해요(보스도 멈춤).
#   - [다시 시작]은 지금 씬을 처음부터 다시 불러오고, [캐릭터 선택으로]는 Title Scene Path 의 씬으로 돌아가요.
#     (그 씬이 없으면 두 번째 버튼은 나타나지 않아요)

@export var player_group: StringName = &"player"
@export var show_delay: float = 1.0                         # 쓰러진 뒤 화면이 나오기까지 기다리는 시간(초)
@export var title_text: String = "GAME OVER"
@export var title_color: Color = Color(0.9, 0.15, 0.15)
@export var background_color: Color = Color(0.0, 0.0, 0.0, 0.75)
@export var restart_text: String = "다시 시작"
@export var title_scene_path: String = "res://character_select.tscn"
@export var title_button_text: String = "캐릭터 선택으로"
@export var game_over_sound: AudioStream                    # 게임 오버 화면이 나올 때 효과음 (선택)
@export var game_over_sound_volume_db: float = 0.0

var _player: Node = null
var _root: Control
var _restart_button: Button
var _shown: bool = false


func _ready() -> void:
	layer = 100  # 다른 UI보다 위에
	process_mode = Node.PROCESS_MODE_ALWAYS  # 게임이 일시정지된 동안에도 버튼이 동작하도록
	_build()
	_root.visible = false


func _process(_delta: float) -> void:
	# 플레이어를 찾아서 died 신호 연결 (캐릭터 선택창을 거쳐 나중에 생성되는 경우도 찾음)
	if _shown or is_instance_valid(_player):
		return
	_player = get_tree().get_first_node_in_group(player_group)
	if _player != null and _player.has_signal("died") and not _player.is_connected("died", _on_player_died):
		_player.connect("died", _on_player_died)


func _on_player_died() -> void:
	if _shown:
		return
	_shown = true
	await get_tree().create_timer(show_delay).timeout  # 쓰러지는 애니메이션과 사라지는 연출이 끝난 뒤
	_show()


func _show() -> void:
	_root.visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.6)  # 서서히 나타남
	get_tree().paused = true
	_play_sound()
	_restart_button.grab_focus()  # 엔터 키로도 다시 시작할 수 있게


func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_title_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(title_scene_path)


func _play_sound() -> void:
	if game_over_sound == null:
		return
	var sfx := AudioStreamPlayer.new()
	sfx.stream = game_over_sound
	sfx.volume_db = game_over_sound_volume_db
	add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)


func _build() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 어두운 배경 (뒤쪽 화면 클릭을 막음)
	var bg := ColorRect.new()
	bg.color = background_color
	_root.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", title_color)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 8)
	box.add_child(title)

	_restart_button = Button.new()
	_restart_button.text = restart_text
	_restart_button.custom_minimum_size = Vector2(260, 56)
	_restart_button.pressed.connect(_on_restart_pressed)
	box.add_child(_restart_button)

	if ResourceLoader.exists(title_scene_path):
		var title_button := Button.new()
		title_button.text = title_button_text
		title_button.custom_minimum_size = Vector2(260, 56)
		title_button.pressed.connect(_on_title_pressed)
		box.add_child(title_button)
