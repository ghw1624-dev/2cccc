class_name StrangerBomb
extends Area2D
# 이방인의 물 폭탄 (Godot 4.x)
# 던져진 뒤 큰 포물선(중력)을 그리며 빠르게 날아가다가, 땅이나 플레이어에 닿으면 폭발해서 범위 안의 플레이어에게 피해를 줍니다.
# 날아간 자리에는 붓으로 먹을 칠한 듯한 잔상이 남습니다 (표창과 같은 방식).
# 씬 없이도 동작합니다: stranger.gd 의 bomb_scene 이 비어 있으면 코드가 기본 폭탄(물방울)과 폭발(물보라)을 그립니다.
# 직접 그린 폭탄을 쓰려면 Area2D 루트에 이 스크립트를 붙이고 스프라이트를 자식으로 넣은 씬을 만들어 bomb_scene 에 연결하세요.
# 폭발 모습은 stranger.gd 의 explosion_effect (skill_effect.gd 씬, 시각 효과용) 에 넣으면 됩니다. 피해는 이 스크립트가 줍니다.
# 주의: Area2D 에는 gravity 라는 내장 속성이 있어서, 이 폭탄의 중력은 fall_gravity 라는 이름을 씁니다.

signal exploded  # 폭발하는 순간 발생 (보스가 큰 폭탄이 터질 때 배경을 다시 밝히는 데 씀)

@export var damage: float = 18.0
@export var radius: float = 110.0                # 폭발 범위(반지름, px)
@export var victim_margin: float = 40.0          # 폭발 중심에서 (범위 + 이 값) 안에 있는 대상은 피해를 입음 (캐릭터 몸 크기 보정)
@export var velocity: Vector2 = Vector2.ZERO     # 날아가는 속도 (보스가 포물선에 맞게 계산해서 넣어줌)
@export var fall_gravity: float = 2600.0         # 폭탄이 받는 중력 (보스의 bomb_gravity 로 덮어씀)
@export var spin_speed: float = 6.0              # 날아가는 동안 빙글 도는 속도(라디안/초). 0이면 회전 없음
@export var max_lifetime: float = 6.0            # 아무것도 못 맞혀도 이 시간(초) 뒤에는 폭발
@export var hit_radius: float = 12.0             # 닿았는지 판단하는 크기이자 기본 폭탄 그림의 크기 (CollisionShape2D 가 없을 때만 사용)
@export var target_group: StringName = &"player"
@export var hit_reaction: Dictionary = {}        # 맞은 대상에게 줄 반응. 예) {"launch": 150, "stun": 0.25}
@export var explosion_effect: PackedScene        # 폭발 이펙트 씬 (skill_effect.gd, 시각 효과용. 비우면 코드가 폭발 원과 물보라를 그림)
@export var explosion_sound: AudioStream
@export var shake_strength: float = 3.0          # 폭발할 때 화면 흔들림 세기(px). 0이면 끔
@export var shake_duration: float = 0.12
@export var explosion_visual_time: float = 0.3   # 기본 폭발 원이 보이는 시간(초)
@export var color: Color = Color(0.4, 0.7, 1.0)  # 기본 폭탄/폭발 색 (물색)
@export_flags_2d_physics var hit_mask: int = 4294967295  # 닿는지 / 폭발 범위를 검사할 물리 레이어 (기본: 전부)

@export_group("먹 잔상 (붓 효과)")
@export var trail_enabled: bool = true
@export var trail_color: Color = Color(0.05, 0.05, 0.1, 0.9)  # 붓 색 (먹색)
@export var trail_width: float = 18.0          # 가장 굵은 부분의 굵기(px)
@export var trail_max_points: int = 24         # 잔상 길이 (클수록 길어짐)
@export var trail_min_step: float = 8.0        # 이 거리(px)마다 점을 찍음
@export var trail_wobble: float = 0.3          # 붓 굵기가 들쭉날쭉한 정도 (0 = 매끈, 클수록 거칠게)
@export var trail_fade_time: float = 0.5       # 폭발한 뒤 잔상이 번지며 사라지는 시간(초)

var _age: float = 0.0
var _pending_explode: bool = false
var _exploded: bool = false
var _boom_t: float = 0.0
var _free_after: float = 0.3
var _default_visual: bool = true
var _trail: Line2D = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = hit_mask
	monitorable = false
	var has_shape: bool = false
	for c in get_children():
		if c is CollisionShape2D or c is CollisionPolygon2D:
			has_shape = true
		if c is Sprite2D or c is AnimatedSprite2D:
			_default_visual = false
	if not has_shape:
		var cs := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = hit_radius
		cs.shape = circle
		add_child(cs)
	body_entered.connect(_on_body_entered)
	if trail_enabled:
		_create_trail()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _exploded:
		_boom_t += delta
		queue_redraw()
		if _boom_t >= _free_after:
			queue_free()
		return
	if _pending_explode:
		_explode()  # 충돌 신호 안이 아니라 물리 처리 시간에 폭발 범위를 검사함
		return
	velocity.y += fall_gravity * delta
	var from_pos: Vector2 = global_position
	global_position += velocity * delta
	if _check_ground_hit(from_pos, global_position):
		return  # 바닥/벽에 닿았으면 그 자리에서 폭발 예약
	rotation += spin_speed * delta
	if _trail != null:
		_update_trail()
	_age += delta
	if _age >= max_lifetime:
		_pending_explode = true


# 한 프레임에 이동한 선(이전 위치 -> 현재 위치)에 바닥/벽이 있는지 검사함.
# 폭탄이 빨라서 얇은 바닥을 통째로 뚫고 지나가는 것을 막고, 닿은 지점에서 정확히 폭발시킴.
func _check_ground_hit(from_pos: Vector2, to_pos: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	for i in 6:
		var q := PhysicsRayQueryParameters2D.create(from_pos, to_pos, hit_mask, exclude)
		q.collide_with_areas = false
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			return false
		var c = hit.get("collider")
		if c is Node and not c.is_in_group(&"enemy"):
			global_position = hit.get("position", to_pos)
			_pending_explode = true
			return true
		exclude.append(hit.get("rid"))  # 보스 자신 등은 건너뛰고 다시 검사
	return false


func _draw() -> void:
	if not _default_visual:
		return
	if _exploded:
		if explosion_effect != null:
			return
		var t: float = clampf(_boom_t / maxf(explosion_visual_time, 0.01), 0.0, 1.0)
		var r: float = radius * (0.35 + 0.65 * t)
		draw_circle(Vector2.ZERO, r, Color(color.r, color.g, color.b, 0.45 * (1.0 - t)))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(0.9, 0.97, 1.0, 1.0 - t), 3.0)
		return
	# 물방울: 파란 구슬 + 하이라이트
	draw_circle(Vector2.ZERO, hit_radius, Color(color.r * 0.5, color.g * 0.6, color.b * 0.9))
	draw_circle(Vector2.ZERO, hit_radius * 0.82, color)
	draw_circle(Vector2(-hit_radius * 0.3, -hit_radius * 0.3), hit_radius * 0.3, Color(1, 1, 1, 0.8))


func _on_body_entered(body: Node) -> void:
	if _exploded or _pending_explode or body.is_in_group(&"enemy"):
		return  # 보스 자신(과 다른 적)은 무시. 플레이어나 땅/벽 등 다른 물체에 닿으면 폭발
	_pending_explode = true


func _explode() -> void:
	_exploded = true
	exploded.emit()
	_pending_explode = false
	set_deferred("monitoring", false)
	# 폭발 범위 안의 플레이어에게 피해 (한 명에게 한 번)
	var shape := CircleShape2D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = hit_mask
	var victims: Array = []
	# 1) 폭발 범위와 겹친 물체 검사. 범위가 크면 바닥(타일맵) 충돌체가 결과 개수 제한을 다 채워서
	#    플레이어가 빠질 수 있으므로 결과 개수를 넉넉하게 잡음
	for h in get_world_2d().direct_space_state.intersect_shape(params, 512):
		var b = h.get("collider")
		if b != null and b is Node and not victims.has(b) and b.is_in_group(target_group):
			victims.append(b)
	# 2) 안전장치: 대상 그룹의 노드가 폭발 범위 안(몸 크기 여유 포함)에 있으면 판정에 포함
	for n in get_tree().get_nodes_in_group(target_group):
		if n is Node2D and not victims.has(n) and n.global_position.distance_to(global_position) <= radius + victim_margin:
			victims.append(n)
	for b in victims:
		if b.has_method("take_damage"):
			b.take_damage(damage)
		if not hit_reaction.is_empty() and b.has_method("apply_hit_reaction"):
			b.apply_hit_reaction(hit_reaction)
	# 연출
	if explosion_effect != null:
		var e := explosion_effect.instantiate()
		if "damage" in e:
			e.damage = 0.0  # 피해는 위에서 이미 줬음 (이펙트는 보이는 용도)
		get_parent().add_child(e)
		if e is Node2D:
			e.global_position = global_position
	if explosion_sound != null:
		var sfx := AudioStreamPlayer.new()
		sfx.stream = explosion_sound
		get_parent().add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
	if shake_strength > 0.0:
		var cam := get_viewport().get_camera_2d()
		if cam != null and cam.has_method("shake"):
			cam.shake(shake_strength, shake_duration)
	var visual_time: float = 0.0
	if _default_visual:
		rotation = 0.0
		if explosion_effect == null:
			visual_time = explosion_visual_time
			_spawn_splash()
		queue_redraw()
	else:
		for c in get_children():
			if c is CanvasItem and c != _trail:
				c.visible = false  # 사용자가 그린 폭탄은 폭발과 동시에 사라짐
	# 잔상은 번지며 사라질 때까지 남겨둠
	var trail_time: float = 0.0
	if _trail != null:
		trail_time = trail_fade_time
		var tw := create_tween()
		tw.tween_property(_trail, "modulate:a", 0.0, maxf(trail_fade_time, 0.01))
	_free_after = maxf(maxf(visual_time, trail_time), 0.05)
	_boom_t = 0.0


# 기본 폭발 연출: 물방울이 위로 튀어 오름 (explosion_effect 를 연결하면 쓰지 않음)
func _spawn_splash() -> void:
	var p := CPUParticles2D.new()
	p.top_level = true
	p.z_index = 10
	add_child(p)
	p.global_position = global_position
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = clampi(int(radius * 0.25), 12, 60)
	p.lifetime = 0.5
	p.direction = Vector2.UP
	p.spread = 80.0
	p.initial_velocity_min = radius * 1.5
	p.initial_velocity_max = radius * 4.0
	p.gravity = Vector2(0.0, 1400.0)
	p.scale_amount_min = 2.5
	p.scale_amount_max = 5.0
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.85, 0.95, 1.0, 0.95), Color(color.r, color.g, color.b, 0.0)])
	p.color_ramp = g
	p.emitting = true


# 붓 잔상: 끝(오래된 쪽)은 가늘고 연하게, 머리(폭탄 쪽)는 굵고 진하게. 굵기는 불규칙하게 흔들려 붓결처럼 보임
func _create_trail() -> void:
	_trail = Line2D.new()
	_trail.top_level = true                 # 폭탄을 따라오지 않고 지나간 자리에 남음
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
		_trail.set_point_position(n - 1, p)  # 머리는 항상 폭탄 위치
