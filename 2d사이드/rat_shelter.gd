extends Node2D
# 쥐떼 쓰나미를 피하는 구조물 (Godot 4.x): 이 구조물 안에 서 있으면 쥐떼의 피해를 받지 않습니다.
#
# 씬 만들기
#   Node2D (이 스크립트)
#   └─ AnimatedSprite2D (선택) : 직접 그린 구조물. "appear" 애니메이션(생겨나는 모습) → 끝나면 "idle" 반복
# 보스의 final_shelter_scene 에 이 씬을 연결하세요.
#
# 피해를 막는 범위는 물리 충돌이 아니라 아래 cover_size / cover_offset 으로 정한 사각형이에요. (기본은 가로 범위만 확인, 세로까지 보려면 check_height)
# show_debug_area 를 켜면 게임 화면에 그 범위가 초록색으로 보이니, 그림에 맞게 조절하세요.
# 쥐떼가 구조물 뒤로 지나가 보이게 하려면 구조물의 z_index 를 쥐떼보다 크게 하세요.

@export var cover_size: Vector2 = Vector2(220.0, 260.0)    # 보호되는 범위의 크기
@export var cover_offset: Vector2 = Vector2(0.0, -130.0)   # 범위 중심의 위치 (이 노드 기준. 바닥이 원점이면 위쪽(-y)으로)
@export var appear_animation: StringName = &"appear"
@export var idle_animation: StringName = &"idle"
@export var fade_time: float = 0.4                         # 사라질 때 서서히 투명해지는 시간(초)
@export var check_height: bool = false                    # false: 가로 범위 안에 서 있기만 하면 보호 (세로는 보지 않음). true: 세로 범위도 확인
@export var show_debug_area: bool = false

@onready var sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")


func _ready() -> void:
	add_to_group("rat_shelter")
	if sprite != null and sprite.sprite_frames != null:
		var frames := sprite.sprite_frames
		if frames.has_animation(appear_animation):
			frames.set_animation_loop(appear_animation, false)
			sprite.play(appear_animation)
			if frames.has_animation(idle_animation):
				sprite.animation_finished.connect(_to_idle, CONNECT_ONE_SHOT)
		elif frames.has_animation(idle_animation):
			sprite.play(idle_animation)
	queue_redraw()


func _to_idle() -> void:
	if sprite != null:
		sprite.play(idle_animation)


# 대상이 구조물 안에 있는지. 대상의 위치(원점)를 구조물 기준 좌표로 바꿔서 보호 범위와 비교하므로,
# 구조물 씬의 크기(scale)나 뒤집힘이 있어도 화면에 그려진 초록 범위와 같은 곳을 검사해요.
# 기본은 가로만 확인해요: 캐릭터와 구조물의 원점 높이가 달라도 범위 안에 서 있으면 보호돼요.
func covers(body: Node2D) -> bool:
	var p: Vector2 = to_local(body.global_position)
	var half: Vector2 = cover_size * 0.5
	if absf(p.x - cover_offset.x) > half.x:
		return false
	if check_height and absf(p.y - cover_offset.y) > half.y:
		return false
	return true


# 쥐떼가 지나간 뒤 보스가 호출: 보호가 끝나고 서서히 사라짐
func disappear() -> void:
	remove_from_group("rat_shelter")
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, maxf(fade_time, 0.01))
	tw.tween_callback(queue_free)


func _draw() -> void:
	if show_debug_area:
		var rect := Rect2(cover_offset - cover_size * 0.5, cover_size)
		draw_rect(rect, Color(0.2, 1.0, 0.3, 0.25), true)
		draw_rect(rect, Color(0.2, 1.0, 0.3, 0.9), false, 2.0)
