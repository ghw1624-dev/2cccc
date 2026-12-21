class_name StrangerBullet
extends Area2D
# 이방인의 우산 총알 (Godot 4.x)
# 씬 없이도 동작합니다: stranger.gd 의 bullet_scene 이 비어 있으면 코드가 이 스크립트로 기본 총알(물줄기)을 만듭니다.
# 직접 그린 총알을 쓰고 싶으면 Area2D 루트에 이 스크립트를 붙이고 스프라이트를 자식으로 넣은 씬을 만들어 bullet_scene 에 연결하세요.
# (CollisionShape2D 를 직접 넣었으면 그 모양을 쓰고, 없으면 hit_radius 크기의 원을 자동으로 만듭니다. 그림은 오른쪽을 향하게 그려주세요)

@export var damage: float = 8.0
@export var speed: float = 900.0
@export var direction: Vector2 = Vector2.RIGHT   # 날아가는 방향 (보스가 정해서 넣어줌)
@export var lifetime: float = 2.5                # 이 시간(초)이 지나면 사라짐
@export var target_group: StringName = &"player" # 이 그룹에게만 피해를 줌
@export var hit_radius: float = 10.0             # 기본 판정 크기 (CollisionShape2D 가 없을 때만 사용)
@export var stop_on_world: bool = true           # true: 땅/벽 같은 다른 물체에 닿으면 사라짐
@export var hit_reaction: Dictionary = {}        # 맞은 대상에게 줄 반응. 예) {"launch": 100, "stun": 0.2} (비우면 없음)
@export var color: Color = Color(0.5, 0.8, 1.0)  # 기본 총알 색 (물색)
@export var length: float = 26.0                 # 기본 총알 길이
@export_flags_2d_physics var hit_mask: int = 4294967295  # 닿는지 검사할 물리 레이어 (기본: 전부)

var _age: float = 0.0
var _done: bool = false
var _default_visual: bool = true


func _ready() -> void:
	collision_layer = 0
	collision_mask = hit_mask
	monitorable = false
	if direction.length() < 0.001:
		direction = Vector2.RIGHT
	direction = direction.normalized()
	rotation = direction.angle()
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
	queue_redraw()


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()


func _draw() -> void:
	if not _default_visual:
		return
	# 물줄기: 뒤로 갈수록 가늘고 연한 선 + 머리의 물방울
	draw_line(Vector2(-length, 0.0), Vector2.ZERO, Color(color.r, color.g, color.b, 0.35), 4.0)
	draw_line(Vector2(-length * 0.6, 0.0), Vector2.ZERO, color, 6.0)
	draw_circle(Vector2.ZERO, 6.0, color)
	draw_circle(Vector2(-1.5, -1.5), 2.5, Color(1, 1, 1, 0.85))


func _on_body_entered(body: Node) -> void:
	if _done or body.is_in_group(&"enemy"):
		return  # 보스 자신(과 다른 적)은 무시
	if body.is_in_group(target_group):
		_done = true
		if body.has_method("take_damage"):
			body.take_damage(damage)
		if not hit_reaction.is_empty() and body.has_method("apply_hit_reaction"):
			body.apply_hit_reaction(hit_reaction)
		queue_free()
	elif stop_on_world:
		_done = true
		queue_free()
