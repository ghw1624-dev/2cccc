extends Node2D
# 배경 어둡게 하기 연출 (Godot 4.x)
# 보스/플레이어의 dim_background 신호를 받으면 서서히 어두워지고, restore_background 신호를 받으면 짧게(기본 0.3초) 원래대로 돌아옵니다.
#
# 사용법:
#   1) 메인 씬에 Node2D를 하나 추가하고(이름 예: StageDimmer) 이 스크립트를 붙입니다.
#   2) 배경 노드들의 Z Index 를 이 노드의 Z Index(기본 -5)보다 작게(예: -10) 설정하세요.
#      → 배경만 어두워지고, 땅/캐릭터/보스(Z Index 0)는 밝은 채로 남습니다.
#   3) 캐릭터까지 전부 어둡게 하고 싶으면 Z Index 를 높게(예: 100) 바꾸면 됩니다.
#   "boss" 그룹과 "player" 그룹의 노드를 자동으로 찾아 연결됩니다 (나중에 생겨도 연결됨).
#   신호를 보내는 쪽(boss.gd, misa.gd)이 어두워지는/밝아지는 시간을 정해서 보냅니다.
#
# 직접 부르려면: dim(2.0)  /  restore(0.3)

@export var dim_color: Color = Color(0, 0, 0, 0.65)   # 어두워졌을 때의 색 (알파가 어두운 정도)
@export var default_restore_time: float = 0.3         # restore() 기본 시간(초)

var _rect: ColorRect
var _tween: Tween
var _timer: float = 0.0


func _ready() -> void:
	z_index = -1
	_rect = ColorRect.new()
	_rect.color = Color(dim_color.r, dim_color.g, dim_color.b, 0.0)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_try_connect_boss()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5  # 새로 생긴 보스/플레이어를 0.5초마다 찾아서 연결
		_try_connect_boss()
	_follow_camera()


# duration 초에 걸쳐 서서히 어두워짐
func dim(duration: float = 1.0) -> void:
	_fade_to(dim_color.a, duration)


# duration 초 안에 원래대로 돌아옴
func restore(duration: float = -1.0) -> void:
	_fade_to(0.0, default_restore_time if duration < 0.0 else duration)


func _fade_to(alpha: float, duration: float) -> void:
	if _tween:
		_tween.kill()
	if duration <= 0.0:
		_rect.color.a = alpha
		return
	_tween = create_tween()
	_tween.tween_property(_rect, "color:a", alpha, duration)


# 화면 전체를 덮도록 카메라 위치를 따라다님
func _follow_camera() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var zoom: Vector2 = cam.zoom
	var size: Vector2 = get_viewport_rect().size / zoom * 1.4
	_rect.size = size
	_rect.global_position = cam.get_screen_center_position() - size * 0.5


func _try_connect_boss() -> void:
	for group in [&"boss", &"player"]:
		for n in get_tree().get_nodes_in_group(group):
			if n.has_signal("dim_background") and not n.dim_background.is_connected(dim):
				n.dim_background.connect(dim)
			if n.has_signal("restore_background") and not n.restore_background.is_connected(restore):
				n.restore_background.connect(restore)
