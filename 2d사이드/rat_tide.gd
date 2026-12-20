extends Node2D
# 쥐떼 쓰나미 (Godot 4.x): 화면 한쪽에서 반대쪽까지 지나가며, 닿아 있는 동안 연속으로 피해를 줍니다.
# 구조물(rat_shelter.gd) 안에 있는 대상은 피해를 받지 않습니다.
#
# 씬 만들기
#   Node2D (이 스크립트)
#   ├─ AnimatedSprite2D   : 직접 그린 쥐떼 애니메이션. "오른쪽으로 달려가는" 모습으로 그리세요 (왼쪽으로 갈 때는 자동으로 뒤집힘)
#   └─ Hitbox (Area2D)    : 화면 높이를 덮을 만큼 크게 CollisionShape2D 를 그리세요. collision_mask 에 플레이어 레이어를 꼭 포함!
# 보스의 final_wave_scene 에 이 씬을 연결하면 됩니다. (방향, 속도, 피해는 보스가 정해 줘요)

@export var damage: float = 8.0               # 한 번에 들어가는 피해 (보스가 덮어씀)
@export var tick_interval: float = 0.15       # 닿아 있는 동안 피해 간격(초) (보스가 덮어씀)
@export var speed: float = 900.0              # 이동 속도 px/초 (보스가 덮어씀)
@export var animation: StringName = &"default"  # 재생할 애니메이션 (없으면 현재 애니메이션)
@export var target_group: StringName = &"player"

var direction: float = 1.0                    # 1 = 오른쪽, -1 = 왼쪽 (보스가 정함)
var end_x: float = 0.0                        # 여기까지 가면 사라짐 (보스가 정함)
var guard_damage_ratio: float = -1.0          # 방어 중 받는 피해 비율 (-1 = 일반 방어 규칙)

var _tick_left: float = 0.0

@onready var hitbox: Area2D = $Hitbox
@onready var sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")


func _ready() -> void:
	scale.x = absf(scale.x) * (1.0 if direction >= 0.0 else -1.0)
	if sprite != null:
		if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(animation):
			sprite.play(animation)
		else:
			sprite.play()


func _physics_process(delta: float) -> void:
	global_position.x += direction * speed * delta
	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left += maxf(tick_interval, 0.02)
		_hurt_targets()
	if (global_position.x - end_x) * direction >= 0.0:
		queue_free()


func _hurt_targets() -> void:
	for body in hitbox.get_overlapping_bodies():
		if not body.is_in_group(target_group) or not body.has_method("take_damage"):
			continue
		if _is_sheltered(body):
			continue
		if guard_damage_ratio >= 0.0:
			body.take_damage(damage, &"normal", guard_damage_ratio)
		else:
			body.take_damage(damage)


func _is_sheltered(body: Node2D) -> bool:
	for s in get_tree().get_nodes_in_group("rat_shelter"):
		if s.has_method("covers") and s.covers(body):
			return true
	return false
