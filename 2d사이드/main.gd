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

@onready var spawn_point: Marker2D = $PlayerSpawn

var _music_player: AudioStreamPlayer
var _phase2_started: bool = false


func _ready() -> void:
	_start_music()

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

	if phase2_music != null:
		# 보스들이 씬에 들어온 뒤(한 프레임 뒤) 연결
		await get_tree().process_frame
		for b in get_tree().get_nodes_in_group("boss"):
			if b.has_signal("phase_changed") and not b.phase_changed.is_connected(_on_boss_phase_changed):
				b.phase_changed.connect(_on_boss_phase_changed)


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
