extends Camera2D
# "player" 그룹의 캐릭터를 따라가는 카메라 (Godot 4.x)
# 멀리 있을수록 빠르게, 가까워질수록 느리게 다가갑니다.
#
# 사용법: 메인 씬에 Camera2D 노드를 추가하고 이 스크립트를 붙이세요.
# (캐릭터의 자식으로 넣지 말고 메인 씬 루트 바로 아래에 두세요.)
#
# 카메라 설정:
#   - 평소 줌은 Camera2D 의 Zoom 속성(인스펙터)에서 정합니다. 줌 연출은 이 값에 배율을 곱하는 방식이라 원래 줌으로 정확히 돌아옵니다.
#   - 평소 위치 보정은 Camera2D 의 Offset 속성(인스펙터)이나 아래 follow_offset 으로 정합니다. 화면 흔들림은 이 Offset 을 기준으로 흔들립니다.
#
# 줌 연출 (다른 스크립트에서 호출):
#   zoom_to(1.3, 0.5)                 → 0.5초 동안 평소의 1.3배로 확대(줌인). 1보다 작으면 축소(줌아웃)
#   zoom_out_and_return(0.9, 0.12, 1.0) → 0.12초 만에 평소의 0.9배로 확 줌아웃한 뒤, 1.0초 동안 서서히 원래 줌으로 복귀
#   zoom_reset(0.5)                   → 0.5초 동안 원래 줌으로 복귀

@export var player_group: StringName = &"player"
@export var follow_speed: float = 4.0     # 클수록 빠르게 따라붙음 (거리에 비례해 속도가 변함)
@export var min_speed: float = 20.0       # 아주 가까울 때 최소 이동 속도(px/s). 0이면 끝에서 한없이 느려짐
@export var snap_on_first_target: bool = true  # 플레이어를 처음 찾았을 때 카메라를 바로 그 위치로 이동
@export var follow_offset: Vector2 = Vector2.ZERO  # 플레이어 기준으로 카메라가 항상 비껴 있는 정도 (예: (0, -60) = 플레이어보다 위를 비춤)

var target: Node2D = null

var _base_zoom: Vector2 = Vector2.ONE    # 인스펙터에서 정한 평소 줌
var _base_offset: Vector2 = Vector2.ZERO # 인스펙터에서 정한 평소 Offset
var _zoom_mul: float = 1.0               # 줌 연출 배율 (1 = 평소)
var _zoom_tween: Tween

var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_time_left: float = 0.0


func _ready() -> void:
	_base_zoom = zoom
	_base_offset = offset


# ---------- 줌 연출 ----------
# duration 초 동안 평소 줌의 ratio 배로 이동 (1.3 = 확대, 0.9 = 축소)
func zoom_to(ratio: float, duration: float) -> void:
	_kill_zoom_tween()
	if duration <= 0.0:
		_set_zoom_mul(ratio)
		return
	_zoom_tween = create_tween()
	_zoom_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_method(_set_zoom_mul, _zoom_mul, ratio, duration)


# out_time 초 만에 평소의 out_ratio 배로 줌아웃한 뒤, return_time 초 동안 서서히 원래 줌(1배)으로 돌아옴
func zoom_out_and_return(out_ratio: float, out_time: float, return_time: float) -> void:
	_kill_zoom_tween()
	_zoom_tween = create_tween()
	_zoom_tween.set_trans(Tween.TRANS_SINE)
	if out_time > 0.0:
		_zoom_tween.tween_method(_set_zoom_mul, _zoom_mul, out_ratio, out_time).set_ease(Tween.EASE_OUT)
	else:
		_set_zoom_mul(out_ratio)
	_zoom_tween.tween_method(_set_zoom_mul, out_ratio, 1.0, maxf(return_time, 0.01)).set_ease(Tween.EASE_IN_OUT)


# duration 초 동안 원래 줌으로 복귀
func zoom_reset(duration: float) -> void:
	zoom_to(1.0, duration)


func _set_zoom_mul(value: float) -> void:
	_zoom_mul = value
	zoom = _base_zoom * value


func _kill_zoom_tween() -> void:
	if _zoom_tween:
		_zoom_tween.kill()
		_zoom_tween = null


# ---------- 화면 흔들기 ----------
# strength(px) 세기로 시작해서 duration(초) 동안 점점 약해지며 흔들림
func shake(strength: float, duration: float) -> void:
	_shake_strength = strength
	_shake_duration = duration
	_shake_time_left = duration


func _update_shake(delta: float) -> void:
	if _shake_time_left > 0.0:
		_shake_time_left = maxf(_shake_time_left - delta, 0.0)
		var ratio: float = _shake_time_left / maxf(_shake_duration, 0.001)
		offset = _base_offset + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_strength * ratio
	elif offset != _base_offset:
		offset = _base_offset


func _process(delta: float) -> void:
	_update_shake(delta)
	# 대상이 없거나 사라졌으면 그룹에서 다시 찾기 (캐릭터가 생성된 뒤에도 자동으로 찾음)
	if not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(player_group) as Node2D
		if target == null:
			return
		if snap_on_first_target:
			global_position = target.global_position + follow_offset
			return

	var to_target: Vector2 = target.global_position + follow_offset - global_position
	var dist: float = to_target.length()
	if dist < 0.01:
		return

	# 거리에 비례한 속도: 멀면 빠르고, 가까우면 느림
	var speed: float = max(dist * follow_speed, min_speed)
	var step: float = min(speed * delta, dist)  # 목표를 지나치지 않게 제한
	global_position += to_target / dist * step
