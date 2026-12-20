class_name Shuriken
extends Area2D
# 표창 (Godot 4.x) - 마우스 방향으로 날아가며 붓으로 그린 듯한 먹 잔상을 남김
#
# 씬 없이 Shuriken.new() 로도 동작합니다 (그림이 없으면 검은 별 모양을 코드로 그림).
# 직접 그린 그림을 쓰려면 씬 구조를 이렇게 만드세요:
# Shuriken (Area2D)         <- 이 스크립트
# ├─ Sprite2D 또는 AnimatedSprite2D   <- 표창 그림 (빙글빙글 돌아감)
# └─ CollisionShape2D                  <- 판정 (없으면 hit_radius 크기의 원을 자동 생성)

@export var speed: float = 900.0
@export var damage: float = 10.0               # 캐릭터가 던질 때 덮어씀
@export var lifetime: float = 1.5              # 이 시간이 지나면 사라짐
@export var spin_speed: float = 25.0           # 회전 속도 (라디안/초)
@export var target_group: StringName = &"enemy"
@export var ignore_groups: Array[StringName] = [&"player", &"ally", &"helper"]  # 이 그룹은 무시 (던진 캐릭터/분신에 안 맞게)
@export var destroy_on_hit: bool = true        # 대상에 맞으면 사라짐 (false면 관통)
@export var destroy_on_world: bool = true      # 벽/바닥에 닿으면 사라짐
@export var hit_radius: float = 14.0           # 판정 CollisionShape2D가 없을 때 자동 생성되는 원의 반지름
@export var hit_mask: int = 4294967295         # 판정 CollisionShape2D가 없을 때 쓰는 충돌 마스크 (기본: 모든 레이어)

@export_group("먹 잔상 (붓 효과)")
@export var trail_enabled: bool = true
@export var trail_color: Color = Color(0.05, 0.05, 0.1, 0.9)  # 붓 색 (먹색)
@export var trail_width: float = 16.0          # 가장 굵은 부분의 굵기(px)
@export var trail_max_points: int = 28         # 잔상 길이 (클수록 길어짐)
@export var trail_min_step: float = 6.0        # 이 거리(px)마다 점을 찍음
@export var trail_wobble: float = 0.3          # 붓 굵기가 들쭉날쭉한 정도 (0 = 매끈, 클수록 거칠게)
@export var trail_fade_time: float = 0.35      # 표창이 사라진 뒤 잔상이 번지며 사라지는 시간(초)

@export_group("전기 상태 (스킬2) 색 변화")
@export var electric_trail_color: Color = Color(0.35, 0.75, 1.0, 0.95)  # 전기 상태일 때 잔상 색
@export var electric_body_color: Color = Color(0.45, 0.8, 1.0)          # 전기 상태일 때 표창 색 (그림은 이 색이 곱해지고, 기본 별은 이 색으로 칠함)

var direction: Vector2 = Vector2.RIGHT         # 캐릭터가 던질 때 덮어씀
var electric: bool = false                     # 캐릭터가 전기 상태에서 던졌으면 true → 색이 푸르게 바뀜
var on_hit_status: Array = []                  # 맞은 대상에게 걸 상태효과 (전기 속성 등, 캐릭터가 채워줌)

var _dead: bool = false
var _visual: Node2D = null
var _trail: Line2D = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	direction = direction.normalized() if direction.length() > 0.01 else Vector2.RIGHT
	if electric:
		trail_color = electric_trail_color

	# 그림 노드 찾기 (없으면 _draw 로 기본 별 모양)
	for ch in get_children():
		if ch is Sprite2D or ch is AnimatedSprite2D:
			_visual = ch
			break
	if _visual is AnimatedSprite2D and (_visual as AnimatedSprite2D).sprite_frames != null:
		(_visual as AnimatedSprite2D).play()
	if _visual == null:
		queue_redraw()
	elif electric:
		_visual.modulate = electric_body_color

	# 판정이 없으면 원형 판정을 자동 생성
	var has_shape := false
	for ch in get_children():
		if ch is CollisionShape2D:
			has_shape = true
			break
	if not has_shape:
		var cs := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = hit_radius
		cs.shape = circle
		add_child(cs)
		collision_layer = 0
		collision_mask = hit_mask

	if trail_enabled:
		_create_trail()
	get_tree().create_timer(lifetime).timeout.connect(_finish)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	global_position += direction * speed * delta
	if _visual != null:
		_visual.rotation += spin_speed * delta
	else:
		rotation += spin_speed * delta
	if _trail != null:
		_update_trail()


func _draw() -> void:
	if _visual != null:
		return
	# 기본 표창: 꼭짓점 4개짜리 검은 별
	var pts := PackedVector2Array()
	var outer: float = hit_radius
	var inner: float = hit_radius * 0.35
	for i in 8:
		var a: float = i * PI / 4.0
		var r: float = outer if i % 2 == 0 else inner
		pts.append(Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, electric_body_color if electric else Color(0.08, 0.08, 0.12))
	draw_circle(Vector2.ZERO, hit_radius * 0.18, Color(0.7, 0.7, 0.75))


func _on_body_entered(body: Node2D) -> void:
	if _dead:
		return
	for g in ignore_groups:
		if body.is_in_group(g):
			return
	if body.is_in_group(target_group):
		if body.has_method("take_damage"):
			body.take_damage(damage)
		if body.has_method("apply_status"):
			for s in on_hit_status:  # 전기 속성 등
				if randf() <= float(s.get("chance", 1.0)):
					body.apply_status(s["id"], s.get("params", {}))
		if destroy_on_hit:
			_finish()
	elif destroy_on_world:
		_finish()


# 붓 잔상: 끝(오래된 쪽)은 가늘고 연하게, 머리(표창 쪽)는 굵고 진하게. 굵기는 불규칙하게 흔들려 붓결처럼 보임
func _create_trail() -> void:
	_trail = Line2D.new()
	_trail.top_level = true                 # 표창을 따라오지 않고 지나간 자리에 남음
	_trail.show_behind_parent = true
	_trail.width = trail_width
	_trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	_trail.joint_mode = Line2D.LINE_JOINT_ROUND

	var curve := Curve.new()
	curve.clear_points()
	curve.add_point(Vector2(0.0, 0.0))
	var steps: int = 5
	for i in range(1, steps + 1):
		var t: float = i / float(steps + 1)
		var base: float = lerpf(0.15, 1.0, t)
		var v: float = clampf(base * (1.0 + randf_range(-trail_wobble, trail_wobble)), 0.05, 1.0)
		curve.add_point(Vector2(t, v))
	curve.add_point(Vector2(1.0, 1.0))
	_trail.width_curve = curve

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(trail_color.r, trail_color.g, trail_color.b, 0.0), trail_color])
	_trail.gradient = grad

	add_child(_trail)
	_trail.global_position = Vector2.ZERO   # 점을 전역 좌표로 찍기 위해 원점에 둠


func _update_trail() -> void:
	var p: Vector2 = global_position
	var n: int = _trail.get_point_count()
	if n == 0 or _trail.get_point_position(n - 1).distance_to(p) >= trail_min_step:
		_trail.add_point(p)
		if _trail.get_point_count() > trail_max_points:
			_trail.remove_point(0)
	else:
		_trail.set_point_position(n - 1, p)  # 머리는 항상 표창 위치


func _finish() -> void:
	if _dead:
		return
	_dead = true
	set_deferred("monitoring", false)
	hide()
	_cleanup.call_deferred()


# 잔상은 표창과 함께 지워지지 않게 떼어 내서 서서히 번지며 사라지게 함
func _cleanup() -> void:
	if _trail != null and is_instance_valid(_trail):
		var holder: Node = get_parent()
		if holder == null:
			holder = get_tree().current_scene
		_trail.reparent(holder)
		var tw := _trail.create_tween()
		tw.tween_property(_trail, "modulate:a", 0.0, maxf(trail_fade_time, 0.01))
		tw.tween_callback(_trail.queue_free)
	queue_free()
