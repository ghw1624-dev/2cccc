class_name Jjinppang
extends CharacterBody2D
# 찐빵이 (조력자) - 아이템 "고용증명서"로 나타나는 동료 (Godot 4.x)
#
# 씬 없이도 동작합니다: ItemManager 가 Jjinppang.new() 로 만들면 빵 모양 그림(코드로 그림)과 충돌 모양을 스스로 만들어요.
# 직접 그린 찐빵이를 쓰려면 이런 씬을 만들고 루트에 이 스크립트를 붙인 뒤, 고용증명서(.tres)의 summon_scene 에 연결하세요.
# Jjinppang (CharacterBody2D)  <- 이 스크립트
# ├─ AnimatedSprite2D          <- idle / run / jump / attack / thrust_ready / thrust / block 애니메이션 (없는 것은 건너뜀)
# └─ CollisionShape2D          <- 몸 크기 (없으면 자동 생성)
#
# 체력: 무한 (피해를 받지 않음). 보스가 노리지도 않음 (어느 그룹에서도 "player" 가 아니고, 충돌 레이어도 0)
# 행동:
#   - 평소엔 주인(플레이어) 곁을 따라다님. 너무 멀어지면 주인 옆으로 순간이동
#   - 적이 근처(chase_range)에 있으면 다가가서 기본공격. 기본공격을 (thrust_every - 1)번 하면 그다음은 돌진하며 찌르기
#   - 플레이어가 피해를 입을 때 block_chance 확률로 플레이어 옆으로 순간이동해서 그 피해를 대신 막음 (피해 0). 막은 뒤 block_cooldown 동안은 다시 못 막음
#     (플레이어 스크립트의 take_damage 가 "damage_blocker" 그룹의 try_block_for() 를 부름)
# 피해: 공격 피해 × 조력자 강화 아이템 배율(ItemManager) × 주인의 공격력 배율. 주인의 공격 속성(독, 화상 등)도 같이 걺

enum S { NORMAL, THRUST_WINDUP, THRUST_DASH, BLOCK }

@export var speed: float = 260.0
@export var jump_velocity: float = -420.0
@export var gravity: float = 980.0
@export var friction: float = 1600.0
@export var follow_distance: float = 90.0         # 적이 없을 때 주인에게서 이 거리까지 가까워지면 멈춤
@export var teleport_distance: float = 1500.0     # 주인에게서 이만큼 멀어지면 주인 옆으로 순간이동
@export var chase_range: float = 700.0            # 이 거리 안에 적이 있으면 쫓아가서 공격 (이보다 멀면 주인만 따라다님)
@export var enemy_groups: Array[StringName] = [&"enemy"]  # 쫓아갈 적 그룹
@export var helper_groups: Array[StringName] = [&"ally", &"helper"]  # 조력자 그룹들 (조력자 강화 아이템이 적용됨)
@export var body_size: Vector2 = Vector2(40, 36)  # 기본 모양일 때 몸 크기
@export var body_color: Color = Color(0.98, 0.9, 0.7)  # 기본 빵 색
@export_flags_2d_physics var hit_mask: int = 4294967295  # 찌르기 판정이 검사할 물리 레이어 (기본: 전부)

@export_group("기본공격")
@export var attack_range: float = 70.0            # 적의 몸 가장자리에서 가로로 이 거리 안에 들어오면 공격
@export var attack_vertical_range: float = 110.0  # 적의 몸 가장자리에서 세로로 이 정도 차이까지 공격
@export var attack_damage: float = 8.0
@export var attack_cooldown: float = 0.8          # 공격 간격(초)
@export var attack_hit_delay: float = 0.15        # 공격 동작을 시작하고 이 시간 뒤에 피해가 들어감 (공격 모션에 맞추세요)
@export var attack_fallback_duration: float = 0.35  # attack 애니메이션이 없을 때 공격 동작 시간
@export var attack_effect: PackedScene            # 공격 이펙트 씬 (skill_effect.gd + Hitbox). 연결하면 그 씬이 피해를 줌 (비우면 코드가 바로 피해를 줌)

@export_group("돌진 찌르기")
@export var thrust_every: int = 3                 # 기본공격을 (이 값 - 1)번 한 뒤 다음 공격은 돌진 찌르기 (3 = 평타 2번 → 돌진)
@export var thrust_range: float = 500.0           # 돌진 차례일 때 적이 이 거리(몸 가장자리까지) 안이면 바로 돌진
@export var thrust_windup: float = 0.3            # 돌진 전 준비 시간(초)
@export var thrust_speed: float = 1300.0          # 돌진 출발 속도(px/s). 점점 느려지며 멈춤
@export var thrust_slide_power: float = 1.0       # 0 = 일정한 속도 / 1 = 직선으로 줄어듦 / 클수록 초반에 확 빠름
@export var thrust_distance: float = 450.0        # 돌진하는 최대 거리(px). 적이 더 가까우면 적을 지나쳐서 조금 더 가고 멈춤
@export var thrust_overshoot: float = 60.0        # 적 몸 가장자리를 지나쳐 더 가는 거리(px)
@export var thrust_damage: float = 16.0
@export var thrust_hit_size: Vector2 = Vector2(110, 90)    # 찌르기 판정 크기
@export var thrust_hit_offset: Vector2 = Vector2(60, -35)  # 판정 위치 (오른쪽을 볼 때 기준, 찐빵이 위치에서)

@export_group("애니메이션 위치 조정")
# 그림이 몸 위치와 안 맞아 어색할 때, 동작별로 그림(스프라이트)을 옮겨서 맞추는 값입니다. (오른쪽을 볼 때 기준, 왼쪽을 보면 x 가 자동으로 뒤집힘)
# 값은 px, x+ = 앞쪽, y- = 위쪽. 게임을 실행한 채로 인스펙터에서 바꿔가며 맞추면 편해요.
@export var idle_anim_offset: Vector2 = Vector2.ZERO          # 가만히 / 걷기 / 점프 (기본 동작)
@export var attack_anim_offset: Vector2 = Vector2.ZERO        # attack
@export var thrust_ready_anim_offset: Vector2 = Vector2.ZERO  # thrust_ready (돌진 준비)
@export var thrust_anim_offset: Vector2 = Vector2.ZERO        # thrust (돌진)
@export var block_anim_offset: Vector2 = Vector2.ZERO         # block (대신 막기)
@export var anim_offsets: Dictionary = {}                     # 그 밖의 애니메이션 이름별로 따로 정할 때. 예) {"run": Vector2(0, 4)}  (위 값보다 우선)
@export var attack_effect_offset: Vector2 = Vector2.ZERO      # 공격 이펙트(attack_effect)가 나타나는 위치 조정 (오른쪽을 볼 때 기준)

@export_group("대신 막아주기")
@export_range(0.0, 1.0) var block_chance: float = 0.35  # 플레이어가 피해를 입을 때 대신 막아줄 확률 (1 = 항상)
@export var block_cooldown: float = 3.0           # 한 번 막은 뒤 다시 막을 수 있을 때까지(초)
@export var block_offset_x: float = 50.0          # 막을 때 플레이어 옆에 나타나는 거리 (적이 있는 쪽에)
@export var block_stand_time: float = 0.45        # 막은 뒤 그 자리에서 버티는 시간(초)
@export var block_effect: PackedScene             # 막을 때 플레이어 위치에 생기는 이펙트 (선택, skill_effect.gd)
@export var block_sound: AudioStream

var player: Node2D = null
var slot_offset: float = -60.0
var sprite: AnimatedSprite2D = null
var _sprite_base_pos: Vector2 = Vector2.ZERO  # 씬에서 정한 스프라이트의 원래 위치

var _state: S = S.NORMAL
var _state_left: float = 0.0
var _attack_cd: float = 0.0
var _block_cd: float = 0.0
var _attack_count: int = 0           # 지금까지 한 기본공격 수 (돌진하면 0으로)
var _hit_pending: bool = false
var _hit_timer: float = 0.0
var _attack_time_left: float = 0.0
var _pending_target: Node2D = null
var _facing_right: bool = true
var _dash_dir: float = 1.0
var _dash_total: float = 0.1
var _hit_done: Array = []


# ItemManager 가 만든 직후(add_child 전에) 호출
func setup(p: Node2D, _index: int, offset_x: float) -> void:
	player = p
	slot_offset = offset_x
	collision_layer = 0  # 누구에게도 맞지 않음 (보스의 공격/투사체가 찐빵이를 노리지 않음)
	collision_mask = p.collision_mask  # 땅/벽과는 부딪힘
	p.add_collision_exception_with(self)  # 주인과 서로 밀지 않음
	add_collision_exception_with(p)


func _ready() -> void:
	for g in helper_groups:
		add_to_group(g)
	add_to_group(&"damage_blocker")  # 플레이어가 피해를 입을 때 이 그룹에게 대신 막아줄지 물어봄
	sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if sprite != null:
		_sprite_base_pos = sprite.position
	var has_shape := false
	for ch in get_children():
		if ch is CollisionShape2D:
			has_shape = true
	if not has_shape:
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = body_size
		cs.shape = rect
		cs.position = Vector2(0.0, -body_size.y * 0.5)  # 발이 원점에 오도록
		add_child(cs)
	if sprite == null:
		queue_redraw()


func _draw() -> void:
	if sprite != null:
		return
	# 기본 모습: 찐빵 (둥근 몸 + 눈 + 윗부분 주름)
	var w: float = body_size.x * 0.5
	var h: float = body_size.y
	var c := Vector2(0.0, -h * 0.5)
	draw_circle(c, w, body_color)
	draw_circle(c + Vector2(0, -h * 0.25), w * 0.55, body_color.lightened(0.15))
	draw_arc(c, w, 0.0, TAU, 24, body_color.darkened(0.35), 2.0)
	var look: float = 1.0 if _facing_right else -1.0
	draw_circle(c + Vector2(look * w * 0.3 - 5.0, -2.0), 2.5, Color(0.2, 0.15, 0.1))
	draw_circle(c + Vector2(look * w * 0.3 + 5.0, -2.0), 2.5, Color(0.2, 0.15, 0.1))


func _process(_delta: float) -> void:
	_apply_anim_offset()


# 지금 재생 중인 애니메이션에 맞춰 스프라이트 위치를 옮김 (왼쪽을 보면 x 방향을 뒤집음)
func _apply_anim_offset() -> void:
	if sprite == null:
		return
	var off: Vector2
	var a: StringName = sprite.animation
	if anim_offsets.has(a):
		off = anim_offsets[a]
	elif anim_offsets.has(String(a)):
		off = anim_offsets[String(a)]
	else:
		match a:
			&"attack":
				off = attack_anim_offset
			&"thrust_ready":
				off = thrust_ready_anim_offset
			&"thrust":
				off = thrust_anim_offset
			&"block":
				off = block_anim_offset
			_:
				off = idle_anim_offset
	sprite.position = _sprite_base_pos + Vector2(off.x * (1.0 if _facing_right else -1.0), off.y)


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_block_cd = maxf(_block_cd - delta, 0.0)
	if not is_on_floor():
		velocity.y += gravity * delta

	# 주인이 사라졌으면 가만히 있음
	if not is_instance_valid(player):
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		move_and_slide()
		return
	if global_position.distance_to(player.global_position) > teleport_distance:
		global_position = player.global_position + Vector2(slot_offset, 0.0)
		velocity = Vector2.ZERO

	match _state:
		S.THRUST_WINDUP:
			_thrust_windup_state(delta)
		S.THRUST_DASH:
			_thrust_dash_state(delta)
		S.BLOCK:
			_block_state(delta)
		_:
			_normal_state(delta)
	move_and_slide()


# ---------- 평소: 따라다니기 / 쫓아가서 공격 ----------
func _normal_state(delta: float) -> void:
	# 공격 동작 중에는 제자리 (동작 중간에 피해가 들어감)
	if _attack_time_left > 0.0:
		_attack_time_left -= delta
		if _hit_pending:
			_hit_timer -= delta
			if _hit_timer <= 0.0:
				_hit_pending = false
				_do_hit()
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		return

	var move_dir: float = 0.0
	var target: Node2D = _find_target()
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		var dy: float = target.global_position.y - global_position.y
		_set_facing(dx)
		# 적의 중심이 아니라 몸(충돌 모양) 가장자리까지의 거리로 판단 → 큰 보스도 가까이 가면 공격
		var half: Vector2 = _half_size(target)
		var gap_x: float = maxf(absf(dx) - half.x, 0.0)
		var gap_y: float = maxf(absf(dy) - half.y, 0.0)
		var thrust_due: bool = _attack_count >= maxi(thrust_every, 1) - 1
		if thrust_due:
			# 돌진 차례: 사정거리 안이면 돌진, 아니면 더 다가감
			if gap_x <= thrust_range and gap_y <= attack_vertical_range * 2.0:
				if _attack_cd <= 0.0:
					_start_thrust(target)
					return
			else:
				move_dir = signf(dx)
		elif gap_x <= attack_range and gap_y <= attack_vertical_range:
			if _attack_cd <= 0.0:
				_start_attack(target)
		elif gap_x > attack_range * 0.5:
			move_dir = signf(dx)
	else:
		var dx2: float = player.global_position.x + slot_offset - global_position.x
		if absf(dx2) > follow_distance:
			move_dir = signf(dx2)
			_set_facing(move_dir)

	velocity.x = move_dir * speed
	if move_dir != 0.0 and is_on_wall() and is_on_floor():
		velocity.y = jump_velocity  # 벽에 막히면 점프

	if not is_on_floor():
		_play_anim(&"jump")
	elif move_dir != 0.0:
		_play_anim(&"run")
	else:
		_play_anim(&"idle")


func _start_attack(target: Node2D) -> void:
	_attack_count += 1
	var anim_name: StringName = _play_anim_restart(&"attack")
	_attack_time_left = maxf(_anim_length(anim_name, attack_fallback_duration), attack_hit_delay)
	_attack_cd = attack_cooldown + _attack_time_left
	_hit_pending = true
	_hit_timer = attack_hit_delay
	_pending_target = target


func _do_hit() -> void:
	var dmg: float = _calc_damage(attack_damage)
	var elements: Array = _elements()
	if attack_effect != null:
		var effect := attack_effect.instantiate()
		if "damage" in effect:
			effect.damage = dmg
		if "on_hit_status" in effect:
			effect.on_hit_status = elements
		add_child(effect)
		if effect is Node2D:
			effect.scale.x *= _facing()
			effect.position += Vector2(attack_effect_offset.x * _facing(), attack_effect_offset.y)
		return
	# 이펙트 씬이 없으면 지금도 범위 안이면 바로 피해를 줌
	var t: Node2D = _pending_target
	if not is_instance_valid(t) or t.is_queued_for_deletion():
		return
	var half: Vector2 = _half_size(t)
	var gap_x: float = maxf(absf(t.global_position.x - global_position.x) - half.x, 0.0)
	var gap_y: float = maxf(absf(t.global_position.y - global_position.y) - half.y, 0.0)
	if gap_x > attack_range * 1.5 or gap_y > attack_vertical_range * 1.5:
		return  # 그 사이에 멀어져서 빗나감
	_hurt(t, dmg, elements)


# ---------- 돌진 찌르기 ----------
func _start_thrust(target: Node2D) -> void:
	_state = S.THRUST_WINDUP
	_state_left = thrust_windup
	_pending_target = target
	velocity.x = 0.0
	_set_facing(target.global_position.x - global_position.x)
	_play_anim_restart_or(&"thrust_ready", &"attack")


func _thrust_windup_state(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	_state_left -= delta
	if _state_left > 0.0:
		return
	var dir: float = _facing()
	var dist: float = thrust_distance
	var t: Node2D = _pending_target
	if is_instance_valid(t) and not t.is_queued_for_deletion():
		var dx: float = t.global_position.x - global_position.x
		if absf(dx) > 4.0:
			dir = signf(dx)
		var gap_x: float = maxf(absf(dx) - _half_size(t).x, 0.0)
		dist = clampf(gap_x + thrust_overshoot, 120.0, thrust_distance)  # 적까지 가고 조금 더 지나침
	_set_facing(dir)
	_dash_dir = dir
	# 출발 속도에서 점점 느려져 0이 되는 동안 dist 만큼 이동하도록 시간을 계산
	_dash_total = maxf(dist * (thrust_slide_power + 1.0) / maxf(thrust_speed, 1.0), 0.05)
	_state_left = _dash_total
	_hit_done.clear()
	_state = S.THRUST_DASH
	_play_anim_restart_or(&"thrust", &"attack")


func _thrust_dash_state(delta: float) -> void:
	var ratio: float = clampf(_state_left / _dash_total, 0.0, 1.0)
	velocity.x = _dash_dir * thrust_speed * pow(ratio, thrust_slide_power)
	_thrust_check_hit()
	_state_left -= delta
	if _state_left <= 0.0:
		velocity.x = 0.0
		_state = S.NORMAL
		_attack_count = 0  # 돌진을 했으니 다시 평타부터
		_attack_cd = attack_cooldown


# 돌진하는 동안 앞의 사각형에 닿은 적에게 한 번씩 피해
func _thrust_check_hit() -> void:
	var shape := RectangleShape2D.new()
	shape.size = thrust_hit_size
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position + Vector2(thrust_hit_offset.x * _dash_dir, thrust_hit_offset.y))
	params.collision_mask = hit_mask
	params.exclude = [get_rid()]
	var dmg: float = _calc_damage(thrust_damage)
	var elements: Array = _elements()
	for h in get_world_2d().direct_space_state.intersect_shape(params, 16):
		var b = h.get("collider")
		if b == null or not (b is Node) or _hit_done.has(b) or not _is_enemy(b):
			continue
		_hit_done.append(b)
		_hurt(b, dmg, elements)


# ---------- 대신 막아주기 ----------
# 플레이어의 take_damage 가 부름. 막았으면 true (그러면 플레이어는 이번 피해를 0으로 처리함)
func try_block_for(p: Node2D, _amount: float) -> bool:
	if p != player or _block_cd > 0.0 or randf() > block_chance:
		return false
	_block_cd = block_cooldown
	# 적이 있는 쪽(없으면 바라보던 쪽)에 서서 플레이어를 가림
	var side: float = _facing()
	var t := _find_target()
	if t != null:
		var dx: float = t.global_position.x - p.global_position.x
		if absf(dx) > 4.0:
			side = signf(dx)
	global_position = p.global_position + Vector2(side * block_offset_x, 0.0)  # 순간이동
	velocity = Vector2.ZERO
	_set_facing(side)
	_state = S.BLOCK
	_state_left = block_stand_time
	_hit_pending = false
	_attack_time_left = 0.0
	_play_anim_restart_or(&"block", &"idle")
	if block_effect != null:
		var e := block_effect.instantiate()
		if "damage" in e:
			e.damage = 0.0
		get_parent().add_child(e)
		if e is Node2D:
			e.global_position = p.global_position
	if block_sound != null:
		var sfx := AudioStreamPlayer.new()
		sfx.stream = block_sound
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
	return true


func _block_state(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	_state_left -= delta
	if _state_left <= 0.0:
		_state = S.NORMAL
		_attack_cd = maxf(_attack_cd, 0.3)


# ---------- 피해 (찐빵이는 피해를 받지 않음) ----------
# 보스 공격이 혹시 호출해도 아무 일도 일어나지 않음 (체력 무한)
func take_damage(_amount: float, _kind: StringName = &"normal", _guard_ratio: float = -1.0) -> void:
	pass


func apply_hit_reaction(_reaction: Dictionary) -> void:
	pass


# ---------- 헬퍼 ----------
func _hurt(t: Node, dmg: float, elements: Array) -> void:
	if t.has_method("take_damage"):
		t.take_damage(dmg)
	if t.has_method("apply_status"):
		for s in elements:
			if randf() <= float(s.get("chance", 1.0)):
				t.apply_status(s["id"], s.get("params", {}))


func _is_enemy(n: Node) -> bool:
	for g in enemy_groups:
		if n.is_in_group(g):
			return true
	return false


# 피해 = 기본 피해 × 조력자 강화 아이템 × 주인의 공격력 배율
func _calc_damage(base: float) -> float:
	var dmg: float = base
	var im := get_node_or_null("/root/ItemManager")
	if im != null and im.has_method("get_ally_damage_multiplier"):
		dmg *= im.get_ally_damage_multiplier()
	if is_instance_valid(player) and "item_damage_multiplier" in player:
		dmg *= player.item_damage_multiplier
	return dmg


# 주인의 공격 속성(아이템으로 붙은 화상/독 등)을 같이 씀
func _elements() -> Array:
	if is_instance_valid(player) and "attack_elements" in player:
		return player.attack_elements
	return []


func _set_facing(dir: float) -> void:
	if absf(dir) < 4.0:
		return
	var right: bool = dir > 0.0
	if right == _facing_right:
		return
	_facing_right = right
	if sprite != null:
		sprite.flip_h = not right
	else:
		queue_redraw()


func _facing() -> float:
	return 1.0 if _facing_right else -1.0


# 가까운(chase_range 안) 살아있는 적
func _find_target() -> Node2D:
	var best: Node2D = null
	var best_d: float = chase_range
	for g in enemy_groups:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or n == self or not is_instance_valid(n) or n.is_queued_for_deletion():
				continue
			if "health" in n and n.health <= 0.0:
				continue
			var d: float = global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


# 대상의 충돌 모양 크기의 절반 (못 찾으면 0)
func _half_size(n: Node) -> Vector2:
	for ch in n.get_children():
		if ch is CollisionShape2D and ch.shape != null:
			var sc: Vector2 = (ch as CollisionShape2D).global_scale.abs()
			var sh: Shape2D = ch.shape
			if sh is RectangleShape2D:
				return sh.size * 0.5 * sc
			if sh is CapsuleShape2D:
				return Vector2(sh.radius, sh.height * 0.5) * sc
			if sh is CircleShape2D:
				return Vector2(sh.radius, sh.radius) * sc
	return Vector2.ZERO


func _anim_length(anim: StringName, fallback: float) -> float:
	if sprite == null:
		return fallback
	var frames := sprite.sprite_frames
	if anim != &"" and frames and frames.has_animation(anim):
		var total: float = 0.0
		for i in frames.get_frame_count(anim):
			total += frames.get_frame_duration(anim, i)
		var fps: float = frames.get_animation_speed(anim)
		if fps > 0.0 and total > 0.0:
			return total / fps / maxf(sprite.speed_scale, 0.001)
	return fallback


func _play_anim(anim: StringName) -> void:
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim) and sprite.animation != anim:
		sprite.play(anim)


func _play_anim_restart(anim: StringName) -> StringName:
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim):
		return &""
	sprite.stop()
	sprite.play(anim)
	return anim


# primary 가 없으면 fallback 을 처음부터 재생
func _play_anim_restart_or(primary: StringName, fallback: StringName) -> void:
	if _play_anim_restart(primary) == &"":
		_play_anim_restart(fallback)
