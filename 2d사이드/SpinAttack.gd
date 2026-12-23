class_name SpinAttack
extends Node2D
# 회전 공격 (Godot 4.x) - 아이템(주기적 회전 공격)이 적 위치에 만들어 내는 빙글빙글 도는 칼날
# 일정 시간 동안 돌면서, 범위 안의 적에게 tick_interval 마다 피해를 줍니다. 끝나면 서서히 사라집니다.
# 씬 없이도 동작합니다 (기본 칼날을 코드로 그림).
# 직접 그린 모양을 쓰려면: Node2D 루트에 이 스크립트를 붙이고 스프라이트/애니메이션을 자식으로 넣은 씬을 만들어
#   아이템(ItemData)의 spin_scene 에 연결하세요. 루트가 돌아가므로 자식 그림도 같이 돕니다.
#   (그림이 있으면 기본 칼날은 그리지 않습니다: draw_default_blades 를 끄거나 자식에 Sprite2D/AnimatedSprite2D 가 있으면 자동으로 꺼짐)

@export var damage: float = 10.0
@export var duration: float = 3.0
@export var radius: float = 130.0                 # 범위(반지름, px)
@export var blade_count: int = 3                  # 기본 칼날 개수
@export var spin_speed_degrees: float = 540.0     # 초당 회전 각도
@export var tick_interval: float = 0.3            # 피해를 주는 간격(초)
@export var hit_reaction: Dictionary = {}
@export var target_group: StringName = &"enemy"
@export_flags_2d_physics var hit_mask: int = 4294967295
@export var color: Color = Color(0.7, 0.9, 1.0, 0.9)
@export var draw_default_blades: bool = true
@export var fade_in_time: float = 0.15
@export var fade_out_time: float = 0.3

var elements: Array = []           # 맞은 적에게 걸 상태효과 (플레이어의 attack_elements)
var follow: Node2D = null          # 따라다닐 대상 (null 이면 생긴 자리에 고정)

var _age: float = 0.0
var _tick_left: float = 0.0


func _ready() -> void:
	z_index = 5
	for c in get_children():
		if c is Sprite2D or c is AnimatedSprite2D:
			draw_default_blades = false
	queue_redraw()


func _physics_process(delta: float) -> void:
	_age += delta
	rotation += deg_to_rad(spin_speed_degrees) * delta
	if follow != null:
		if is_instance_valid(follow) and not follow.is_queued_for_deletion():
			global_position = follow.global_position
		else:
			follow = null  # 대상이 사라지면 그 자리에서 계속 돎
	# 사라지는 중이 아닐 때만 피해
	if _age < duration:
		_tick_left -= delta
		if _tick_left <= 0.0:
			_tick_left = maxf(tick_interval, 0.02)
			_hit_enemies()
	var a: float = 1.0
	if fade_in_time > 0.0:
		a = minf(a, _age / fade_in_time)
	if fade_out_time > 0.0:
		a = minf(a, (duration + fade_out_time - _age) / fade_out_time)
	modulate.a = clampf(a, 0.0, 1.0)
	if _age >= duration + fade_out_time:
		queue_free()


func _hit_enemies() -> void:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = hit_mask
	var seen: Array = []
	for h in get_world_2d().direct_space_state.intersect_shape(params, 512):
		var b = h.get("collider")
		if b != null and b is Node and not seen.has(b) and b.is_in_group(target_group):
			seen.append(b)
	for b in seen:
		if b.has_method("take_damage"):
			b.take_damage(damage)
		if b.has_method("apply_status"):
			for s in elements:
				if randf() <= float(s.get("chance", 1.0)):
					b.apply_status(s["id"], s.get("params", {}))
		if not hit_reaction.is_empty() and b.has_method("apply_hit_reaction"):
			b.apply_hit_reaction(hit_reaction)


func _draw() -> void:
	if not draw_default_blades:
		return
	# 바깥 원 + 중심에서 바깥으로 휘어지는 칼날들
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color.r, color.g, color.b, 0.25), 3.0)
	var n: int = maxi(blade_count, 1)
	for i in n:
		var ang: float = TAU * i / float(n)
		var dir := Vector2.RIGHT.rotated(ang)
		var side := dir.rotated(PI * 0.5)
		var tip: Vector2 = dir * radius + side * radius * 0.12
		var pts := PackedVector2Array([
			dir * radius * 0.12 - side * radius * 0.05,
			dir * radius * 0.55 + side * radius * 0.16,
			tip,
			dir * radius * 0.55 - side * radius * 0.02,
		])
		draw_colored_polygon(pts, color)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2]]), Color(1, 1, 1, color.a), 2.0)
	draw_circle(Vector2.ZERO, radius * 0.1, Color(1, 1, 1, color.a))
