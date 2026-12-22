class_name BackgroundLayer
extends Node2D
# 원근감 배경 한 겹 (Godot 4.x) - 카메라(플레이어)가 좌우로 움직이면 배경이 반대 방향으로 흘러가 보이게 함
#
# 사용법
#   1) 메인(맵) 씬에 Node2D 를 추가하고 이 스크립트를 붙입니다. (예: FarBackground, MidBackground)
#   2) 그 아래에 배경 그림(Sprite2D 등)을 자식으로 넣습니다.
#   3) Z Index 를 마이너스(예: 먼 배경 -20, 가까운 배경 -10)로 해서 캐릭터 뒤에 오게 하세요. 바닥/캐릭터보다 앞에 두면 가려져요.
#   4) 배경마다 move_ratio 를 다르게 정합니다.
#
# move_ratio = 플레이어가 움직인 거리 대비 이 배경이 화면에서 '반대 방향으로' 움직이는 비율
#   1.0 = 바닥과 똑같이 움직임 (원근감 없음) / 0.5 = 바닥의 절반 속도 / 0.0 = 화면에 붙어서 안 움직임
#   현실의 원근감은 '멀수록 더 느리게' 보여요 (예: 먼 산 0.1, 중간 숲 0.3, 가까운 나무 0.6).
#   반대로 멀수록 빠르게 하고 싶다면 먼 배경에 더 큰 값을 주면 됩니다. 배경마다 값을 마음대로 정하세요.
# 플레이어 자체가 아니라 '카메라'가 움직인 만큼 반응하므로, 카메라가 플레이어를 따라가는 한 플레이어의 좌우 이동에 맞춰 흘러갑니다.

@export var move_ratio: float = 0.3                 # 좌우: 위 설명 참고
@export var vertical_ratio: float = 0.0             # 상하: 0이면 세로로는 화면에 붙어 따라다님(카메라가 위아래로 움직여도 배경이 안 잘림), 1이면 바닥처럼 세로로도 움직임
@export var repeat_width: float = 0.0               # 0보다 크면 배경이 좌우로 끝없이 이어짐. 그림 한 장의 가로 길이(px)를 적으세요 (그림 폭이 화면 폭보다 커야 함)

var _start_pos: Vector2 = Vector2.ZERO
var _cam_start: Vector2 = Vector2.ZERO
var _inited: bool = false


func _ready() -> void:
	process_priority = 100  # 카메라가 움직인 뒤에 배경을 맞춤 (떨림 방지)
	_start_pos = global_position
	if repeat_width > 0.0:
		_make_copies()


# 자식 그림을 좌우로 한 장씩 복사해서, 이어 붙인 것처럼 끝없이 보이게 함
func _make_copies() -> void:
	var originals: Array = []
	for c in get_children():
		if c is Node2D:
			originals.append(c)
	for c in originals:
		for k in [-1, 1]:
			var copy: Node2D = c.duplicate()
			copy.position.x += repeat_width * k
			add_child(copy)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var c: Vector2 = cam.get_screen_center_position()
	if not _inited:
		_cam_start = c  # 처음 카메라 위치에서는 에디터에 놓은 자리 그대로
		_inited = true
	var moved: Vector2 = c - _cam_start
	var pos: Vector2 = _start_pos + Vector2(moved.x * (1.0 - move_ratio), moved.y * (1.0 - vertical_ratio))
	if repeat_width > 0.0:
		# 화면 중심과의 거리를 한 장 길이 안으로 접어서, 항상 복사본들이 화면을 덮게 함
		var off: float = pos.x - c.x
		pos.x = c.x + fposmod(off + repeat_width * 0.5, repeat_width) - repeat_width * 0.5
	global_position = pos
