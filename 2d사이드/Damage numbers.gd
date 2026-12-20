extends Node
# 피해 숫자 표시 (Godot 4.x): 맞은 위치 위쪽에 숫자가 떠올랐다가 사라집니다.
#
# 사용법: 프로젝트 설정 > 오토로드 에서 이 스크립트를 "DamageNumbers" 이름으로 등록하세요.
# 그러면 어디서든 DamageNumbers.spawn(피해량, 월드좌표, 종류) 로 쓸 수 있고,
# boss.gd / misa.gd 는 피해를 받을 때 자동으로 호출합니다. (오토로드가 없으면 숫자만 안 나올 뿐 오류는 없어요)
#
# 종류(kind)별 색은 아래 COLORS 에서 바꾸거나 새로 추가하세요.

const COLORS := {
	&"normal": Color(1.0, 1.0, 1.0),    # 일반 피해 (적이 받을 때)
	&"player": Color(1.0, 0.35, 0.35),  # 플레이어가 받은 피해
	&"heal": Color(0.45, 1.0, 0.55),    # 회복
	&"poison": Color(0.388, 1.0, 0.828, 1.0),
	&"storm": Color(0.792, 0.976, 1.0, 1.0),   # 독 와류(폭풍 장판) 피해
	&"burn": Color(1.0, 0.65, 0.25),
	&"shock": Color(1.0, 1.0, 0.45),
	&"freeze": Color(0.65, 0.9, 1.0),
}

@export var font_size: int = 24
@export var rise_distance: float = 50.0  # 위로 떠오르는 거리(px)
@export var duration: float = 0.7        # 나타나서 사라지기까지 시간(초)
@export var spread: float = 14.0         # 좌우로 흩어지는 정도(px) - 숫자가 겹치지 않게


func spawn(amount: float, world_pos: Vector2, kind: StringName = &"normal") -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	var value: int = roundi(amount)
	if value <= 0 and amount > 0.0:
		value = 1  # 소수점 피해도 최소 1로 표시

	var label := Label.new()
	label.text = ("+%d" if kind == &"heal" else "%d") % value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 100  # 다른 그림 위에 보이도록
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", COLORS.get(kind, Color.WHITE))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.size = label.get_combined_minimum_size()
	scene.add_child(label)

	# 가운데 정렬로 시작 위치 지정
	var start := world_pos + Vector2(randf_range(-spread, spread), 0.0)
	label.global_position = start - label.size / 2.0

	# 위로 떠오르면서(빠르게 시작해서 느려짐), 후반부에 투명해지며 사라짐
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y - rise_distance, duration) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, duration * 0.5).set_delay(duration * 0.5)
	tween.chain().tween_callback(label.queue_free)
