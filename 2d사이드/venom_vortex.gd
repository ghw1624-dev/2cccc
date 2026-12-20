extends Node2D
# 독 와류 장판 (Godot 4.x): 극독성 와류 아이템이 독을 건 적의 위치에 만드는 폭풍 장판입니다.
# 9초 동안 유지되며, 1단계(처음 6초)는 0.5초마다, 2단계(남은 3초)는 0.3초마다 범위 안의 적에게 독 피해를 줍니다.
# 2단계 동안 폭풍이 점점 커지고, 커진 만큼 피해 범위도 같이 커져요.
# 폭풍은 가장 가까운 적 쪽으로 천천히 움직여요.
#
# 씬 구조:
# VenomVortex (Node2D)          <- 이 스크립트. 원점 = 폭풍의 중심 (바닥에 닿는 곳에 두면 편해요)
# ├─ AnimatedSprite2D           <- 직접 그린 폭풍 (선택). 애니메이션 stage1 / stage2 (반복 재생). 하나만 있어도 돼요
# └─ Hitbox (Area2D)            <- 피해 범위 (hit_radius 를 쓰면 없어도 돼요). CollisionShape2D 로 1단계 시작 크기에 맞게 그리세요.
#                                  collision_mask 에 적(보스)의 충돌 레이어를 꼭 포함! 크기는 루트 노드와 함께 커져요
# ItemData 의 vortex_scene 에 이 씬을 연결하면, 독 스택이 늘 때 자동으로 생겨요.

@export var duration: float = 9.0                # 장판이 유지되는 전체 시간(초)
@export var stage1_time: float = 6.0             # 1단계가 지속되는 시간(초). 이 뒤부터 2단계
@export var stage1_interval: float = 0.5         # 1단계 공격 간격(초)
@export var stage2_interval: float = 0.3         # 2단계 공격 간격(초)
@export var stage1_damage: float = 2.0           # 1단계 한 번에 들어가는 독 피해
@export var stage2_damage: float = 3.0           # 2단계 한 번에 들어가는 독 피해
@export var stage2_growth: float = 2.0           # 2단계가 끝날 때의 크기 배율 (1단계 크기 기준). 2단계 동안 점점 커짐. 1이면 안 커짐
@export var stage1_animation: StringName = &"stage1"
@export var stage2_animation: StringName = &"stage2"   # 없으면 1단계 애니메이션을 계속 재생
@export var damage_kind: StringName = &"storm"         # 피해 종류. 숫자 색은 DamageNumbers 의 COLORS 에서 정해요 (storm = 보라색)
@export var counts_as_poison: bool = true        # true 면 이 피해도 '독 피해'로 취급: 독성 압정의 추가 피해가 붙고, 돌연변이 거머리의 회복 대상이 됨
@export var target_group: StringName = &"enemy"
@export var hit_radius: float = 0.0              # 0 이면 Hitbox 로 판정. 0보다 크면 이 반지름(1단계 크기 기준, px)의 원 안에 있는 적을 판정 (충돌 레이어 설정이 필요 없음)
@export var spawn_offset: Vector2 = Vector2.ZERO # 적 위치 기준으로 장판 중심을 옮길 거리 (적의 원점이 몸 중심이라면 y 를 양수로 해서 바닥에 맞추세요)
@export var chase_enabled: bool = true           # 가장 가까운 적 쪽으로 천천히 움직임
@export var chase_speed: float = 60.0            # 움직이는 속도(px/초). 느릴수록 '천천히'
@export var chase_vertical: bool = false         # true 면 세로로도 따라감. false 면 가로로만 움직임(바닥 장판)
@export var chase_stop_distance: float = 10.0    # 적과 이 거리 안이면 멈춤
@export var fade_time: float = 0.4               # 끝날 때 서서히 사라지는 시간(초)

var target: Node2D = null                        # 독이 걸린 적 (아이템 매니저가 채움)

var _t: float = 0.0
var _tick_left: float = 0.0
var _base_scale: Vector2 = Vector2.ONE
var _stage: int = 0
var _ending: bool = false

@onready var hitbox: Area2D = get_node_or_null("Hitbox") as Area2D
@onready var sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D")


func _ready() -> void:
	_base_scale = scale
	_tick_left = stage1_interval
	_set_stage(1)
	if hitbox == null and hit_radius <= 0.0:
		push_warning("독 와류 씬에 'Hitbox'(Area2D)가 없고 hit_radius 도 0이라 피해가 들어가지 않아요.")
	# 안전장치: 어떤 이유로 _physics_process 가 막혀도 시간이 지나면 반드시 사라짐
	get_tree().create_timer(duration + fade_time + 0.5).timeout.connect(_force_free)


func _physics_process(delta: float) -> void:
	if _ending:
		return
	_t += delta
	if _t >= duration:
		_end()
		return

	if chase_enabled:
		_chase(delta)

	var in_stage2: bool = _t >= stage1_time
	if in_stage2 and _stage != 2:
		_set_stage(2)
	if in_stage2:
		# 2단계 동안 점점 커짐
		var k: float = clampf((_t - stage1_time) / maxf(duration - stage1_time, 0.001), 0.0, 1.0)
		scale = _base_scale * lerpf(1.0, stage2_growth, k)

	_tick_left -= delta
	if _tick_left <= 0.0:
		_tick_left += maxf(stage2_interval if in_stage2 else stage1_interval, 0.02)
		_hit(stage2_damage if in_stage2 else stage1_damage)


# 가장 가까운 적 쪽으로 천천히 이동
func _chase(delta: float) -> void:
	var nearest := _nearest_enemy()
	if nearest == null:
		return
	var goal: Vector2 = nearest.global_position + spawn_offset
	if chase_vertical:
		if global_position.distance_to(goal) > chase_stop_distance:
			global_position = global_position.move_toward(goal, chase_speed * delta)
	elif absf(goal.x - global_position.x) > chase_stop_distance:
		global_position.x = move_toward(global_position.x, goal.x, chase_speed * delta)


func _nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d: float = INF
	for n in get_tree().get_nodes_in_group(target_group):
		var e := n as Node2D
		if e == null or not is_instance_valid(e) or not e.is_inside_tree():
			continue
		if e is CollisionObject2D and (e as CollisionObject2D).collision_layer == 0:
			continue  # 죽어서 충돌이 꺼진 적은 제외
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _set_stage(stage: int) -> void:
	_stage = stage
	if sprite == null or sprite.sprite_frames == null:
		return
	var a: StringName = stage1_animation if stage == 1 else stage2_animation
	if not sprite.sprite_frames.has_animation(a):
		a = stage1_animation
	if sprite.sprite_frames.has_animation(a) and (sprite.animation != a or not sprite.is_playing()):
		sprite.play(a)


# 범위 안의 적 모두에게 피해
func _hit(base_damage: float) -> void:
	var im := get_node_or_null("/root/ItemManager")
	for body in _bodies_in_range():
		if not body.is_in_group(target_group) or not body.has_method("take_damage"):
			continue
		var dmg: float = base_damage
		if counts_as_poison and im != null and im.has_method("get_poison_bonus_damage"):
			dmg += im.get_poison_bonus_damage()  # 독성 압정
		var before: Variant = body.get("health")
		body.take_damage(dmg, damage_kind)
		if counts_as_poison and im != null and before != null and body.get("health") != null:
			var dealt: float = float(before) - float(body.get("health"))  # 무적 등으로 실제로 안 들어간 피해는 제외
			if dealt > 0.0 and im.has_method("on_enemy_poison_damage"):
				im.on_enemy_poison_damage(dealt)  # 돌연변이 거머리


# 판정 범위 안의 대상들: hit_radius 가 있으면 원으로, 없으면 Hitbox 로
func _bodies_in_range() -> Array:
	var result: Array = []
	if hit_radius > 0.0:
		var r: float = hit_radius * maxf(absf(scale.x), absf(scale.y))
		for n in get_tree().get_nodes_in_group(target_group):
			var e := n as Node2D
			if e != null and is_instance_valid(e) and global_position.distance_to(e.global_position) <= r:
				result.append(e)
	elif hitbox != null:
		result.assign(hitbox.get_overlapping_bodies())
	return result


func _end() -> void:
	_ending = true
	if hitbox != null:
		hitbox.set_deferred("monitoring", false)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, maxf(fade_time, 0.01))
	tw.tween_callback(queue_free)


func _force_free() -> void:
	if is_instance_valid(self):
		queue_free()
