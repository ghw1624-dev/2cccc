class_name ShadowClone
extends CharacterBody2D
# 분신 (동료몹) - 궁극기 "분신술"로 생성됨 (Godot 4.x)
#
# 씬 없이도 동작합니다: 플레이어의 스프라이트/충돌 모양을 그대로 복사해서 스스로 만듭니다.
# 직접 만든 분신 씬을 쓰고 싶다면 루트에 이 스크립트를 붙이고, AnimatedSprite2D + CollisionShape2D 를 넣으세요.
#
# 행동: 평소엔 주인(플레이어) 근처를 따라다니고, 적이 보이면 다가가서 기본공격(슬래시)
#       플레이어가 스킬1을 쓰면 throw_shuriken() 이 불려서 같이 표창을 던짐
#       체력(기본 30)이 0이 되면 쓰러짐
#       플레이어가 스킬2를 쓰면 apply_electric() 이 불려서 같이 전기 속성이 붙음 (푸른빛 + 감전 공격)

signal died

@export var speed: float = 260.0
@export var jump_velocity: float = -400.0
@export var gravity: float = 980.0
@export var friction: float = 1600.0
@export var sight_range: float = 1400.0           # 이 거리 안의 적을 쫓음
@export var attack_range: float = 90.0            # 적의 몸 가장자리에서 가로로 이 거리 안에 들어오면 기본공격
@export var attack_vertical_range: float = 120.0  # 적의 몸 가장자리에서 세로로 이 정도 차이까지 공격
@export var attack_cooldown: float = 0.8          # 기본공격 간격(초)
@export var attack_fallback_duration: float = 0.4 # attack 애니메이션이 없을 때 공격 동작 시간
@export var follow_distance: float = 80.0         # 적이 없을 때 주인에게서 이 거리까지 가까워지면 멈춤
@export var enemy_groups: Array[StringName] = [&"enemy"]  # 쫓아갈 적 그룹
@export var hittable_group: StringName = &"player"  # 이 그룹에 넣어서 보스 공격에 맞게 함 (보스가 분신도 노림). 보스가 분신을 못 때리게 하려면 "ally" 로 바꾸세요
@export var throw_aim_at_mouse_point: bool = true # true: 각자 위치에서 마우스 '지점'을 향해 던짐 / false: 플레이어와 같은 방향으로 던짐
@export var shuriken_offset: Vector2 = Vector2(40, -30)  # 오른쪽을 볼 때 표창이 나오는 위치
@export var random_jump_enabled: bool = true     # 무작위 타이밍에 점프
@export var jump_interval_min: float = 1.5        # 다음 점프까지 최소 대기(초)
@export var jump_interval_max: float = 4.0        # 다음 점프까지 최대 대기(초)
@export var jump_strength_min: float = 0.75       # 점프 세기 배율 (1 = jump_velocity 그대로). 높이가 들쭉날쭉해짐
@export var helper_groups: Array[StringName] = [&"ally", &"helper"]  # 조력자 그룹들 (표창 등이 아군으로 인식)
@export var electric_tint: Color = Color(0.55, 0.75, 1.0)  # 전기 상태일 때 분신이 입는 푸른빛 (분신 색에 곱해짐)
@export var die_animation: StringName = &"die"
@export var die_fade_time: float = 0.35

# 플레이어가 setup()으로 채워줌
var player: Node2D = null
var attack_effect: PackedScene
var shuriken_scene: PackedScene
var max_health: float = 30.0  # 플레이어의 clone_health 로 덮어씀
var health: float = 30.0
var electric_time_left: float = 0.0
var lifetime: float = 0.0   # 0 = 쓰러질 때까지 유지
var tint: Color = Color(0.75, 0.85, 1.0, 0.85)
var slot_offset: float = 0.0  # 주인 옆에 서는 위치(분신끼리 겹치지 않게)

var sprite: AnimatedSprite2D = null
var _dead: bool = false
var _attack_cd: float = 0.0
var _attack_time_left: float = 0.0
var _action_anim_left: float = 0.0  # 던지기 등 동작 애니메이션 재생 중에는 달리기/대기로 덮어쓰지 않음
var _life_left: float = 0.0
var _jump_timer: float = 0.0
var _hit_flash: HitFlash = null
var _fallback_damage: float = 10.0
var _fallback_shuriken_damage: float = 10.0


# 플레이어가 생성 직후(add_child 전에) 호출
func setup(p: Node2D, index: int, offset_x: float) -> void:
	player = p
	slot_offset = offset_x
	attack_effect = p.attack_effect
	shuriken_scene = p.shuriken_scene
	lifetime = p.clone_lifetime
	max_health = p.clone_health
	health = max_health
	tint = p.clone_tint
	collision_layer = p.collision_layer  # 플레이어와 같은 레이어 → 보스 공격에 맞음
	collision_mask = p.collision_mask
	_fallback_damage = p.get_clone_attack_damage()
	_fallback_shuriken_damage = p.get_clone_shuriken_damage()


func _ready() -> void:
	add_to_group(hittable_group)
	for g in helper_groups:
		add_to_group(g)
	_life_left = lifetime
	_jump_timer = randf_range(0.0, jump_interval_max)  # 분신들이 한꺼번에 뛰지 않게 처음 시간을 제각각으로
	sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if sprite == null:
		_build_from_player()
	if sprite != null:
		sprite.modulate = tint
		_hit_flash = HitFlash.new()
		add_child(_hit_flash)
		_hit_flash.setup(sprite)


# 씬에 노드가 없으면 플레이어의 스프라이트와 충돌 모양을 복사해서 만듦
func _build_from_player() -> void:
	if not is_instance_valid(player):
		return
	var src_sprite := player.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if src_sprite != null:
		sprite = AnimatedSprite2D.new()
		sprite.sprite_frames = src_sprite.sprite_frames
		sprite.position = src_sprite.position
		sprite.scale = src_sprite.scale
		sprite.offset = src_sprite.offset
		sprite.centered = src_sprite.centered
		sprite.texture_filter = src_sprite.texture_filter
		sprite.flip_h = src_sprite.flip_h
		add_child(sprite)
	var has_shape := false
	for ch in get_children():
		if ch is CollisionShape2D:
			has_shape = true
	if not has_shape:
		for ch in player.get_children():
			if ch is CollisionShape2D:
				var cs := CollisionShape2D.new()
				cs.shape = ch.shape
				cs.position = ch.position
				cs.scale = ch.scale
				add_child(cs)
				break


func set_facing(dir: float) -> void:
	if sprite != null and dir != 0.0:
		sprite.flip_h = dir < 0.0


func _facing() -> float:
	return -1.0 if (sprite != null and sprite.flip_h) else 1.0


func _physics_process(delta: float) -> void:
	if _dead:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		if not is_on_floor():
			velocity.y += gravity * delta
		move_and_slide()
		return

	_tick_electric(delta)
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_action_anim_left = maxf(_action_anim_left - delta, 0.0)
	if lifetime > 0.0:
		_life_left -= delta
		if _life_left <= 0.0:
			_vanish()
			return

	if not is_on_floor():
		velocity.y += gravity * delta

	if _attack_time_left > 0.0:
		# 공격 동작 중에는 제자리
		_attack_time_left -= delta
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		move_and_slide()
		return

	var move_dir: float = 0.0
	var target: Node2D = _find_target()
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		var dy: float = target.global_position.y - global_position.y
		if absf(dx) > 4.0:
			set_facing(dx)
		# 적의 중심이 아니라 몸(충돌 모양) 가장자리까지의 거리로 판단 → 큰 보스도 가까이 가면 공격
		var half: Vector2 = _half_size(target)
		var gap_x: float = maxf(absf(dx) - half.x, 0.0)
		var gap_y: float = maxf(absf(dy) - half.y, 0.0)
		if gap_x <= attack_range and gap_y <= attack_vertical_range:
			if _attack_cd <= 0.0:
				_start_attack()
		elif gap_x > attack_range * 0.5:
			move_dir = signf(dx)
	elif is_instance_valid(player):
		var goal_x: float = player.global_position.x + slot_offset
		var dx2: float = goal_x - global_position.x
		if absf(dx2) > follow_distance:
			move_dir = signf(dx2)
			set_facing(move_dir)

	velocity.x = move_dir * speed
	# 벽에 막히면 점프
	if move_dir != 0.0 and is_on_wall() and is_on_floor():
		velocity.y = jump_velocity
	# 무작위 타이밍 점프 (땅에 있을 때만, 공격 동작 중에는 안 뜀 — 이 줄에 도달했다는 건 공격 중이 아님)
	if random_jump_enabled:
		_jump_timer -= delta
		if _jump_timer <= 0.0:
			_jump_timer = randf_range(jump_interval_min, jump_interval_max)
			if is_on_floor():
				velocity.y = jump_velocity * randf_range(jump_strength_min, 1.0)

	if _action_anim_left <= 0.0 and _attack_time_left <= 0.0:
		if not is_on_floor():
			_play_anim(&"jump")
		elif move_dir != 0.0:
			_play_anim(&"run")
		else:
			_play_anim(&"idle")
	move_and_slide()


# 가장 가까운 살아있는 적
func _find_target() -> Node2D:
	var best: Node2D = null
	var best_d: float = sight_range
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


func _start_attack() -> void:
	var anim_name: StringName = _play_anim_restart(&"attack")
	_attack_time_left = _anim_length(anim_name, attack_fallback_duration)
	_attack_cd = attack_cooldown + _attack_time_left
	if attack_effect == null:
		return
	var effect := attack_effect.instantiate()
	var dmg: float = _fallback_damage
	if is_instance_valid(player):
		dmg = player.get_clone_attack_damage(electric_time_left > 0.0)
	if "damage" in effect:
		effect.damage = dmg
	if "on_hit_status" in effect:
		effect.on_hit_status = _elements()
	add_child(effect)
	if effect is Node2D:
		effect.scale.x *= _facing()


# 플레이어가 스킬1(표창)을 쓸 때 불림. target_point = 마우스 위치, aim_dir = 플레이어가 던진 방향
func throw_shuriken(target_point: Vector2, aim_dir: Vector2) -> void:
	if _dead:
		return
	var face_x: float = target_point.x - global_position.x if throw_aim_at_mouse_point else aim_dir.x
	if absf(face_x) > 4.0:
		set_facing(face_x)
	var muzzle: Vector2 = global_position + Vector2(shuriken_offset.x * _facing(), shuriken_offset.y)
	var aim: Vector2 = aim_dir
	if throw_aim_at_mouse_point:
		var d: Vector2 = target_point - muzzle
		if d.length() > 1.0:
			aim = d.normalized()
	var anim_name: StringName = _play_anim_restart(&"skill1", &"attack")
	_action_anim_left = _anim_length(anim_name, 0.3)

	var s = shuriken_scene.instantiate() if shuriken_scene != null else Shuriken.new()
	var dmg: float = _fallback_shuriken_damage
	if is_instance_valid(player):
		dmg = player.get_clone_shuriken_damage(electric_time_left > 0.0)
	if "damage" in s:
		s.damage = dmg
	if "direction" in s:
		s.direction = aim
	if "on_hit_status" in s:
		s.on_hit_status = _elements()
	if "electric" in s:
		s.electric = electric_time_left > 0.0
	get_parent().add_child(s)
	if s is Node2D:
		s.global_position = muzzle


# ---------- 전기 (스킬2) ----------
# 플레이어가 스킬2를 쓰면 호출됨. 지속시간 동안 푸른빛 + 공격에 감전 속성
func apply_electric(duration: float) -> void:
	electric_time_left = duration
	_refresh_tint()


func _tick_electric(delta: float) -> void:
	if electric_time_left <= 0.0:
		return
	electric_time_left -= delta
	if electric_time_left <= 0.0:
		electric_time_left = 0.0
		_refresh_tint()


func _refresh_tint() -> void:
	if sprite != null and not _dead:
		sprite.modulate = tint * electric_tint if electric_time_left > 0.0 else tint


# 이 분신 공격에 붙는 속성 (아이템 속성 + 내가 전기 상태면 감전)
func _elements() -> Array:
	if is_instance_valid(player):
		return player.build_elements(electric_time_left > 0.0)
	return []


# ---------- 피해 / 사망 ----------
# 피해를 받으면 체력이 줄고, 0이 되면 쓰러짐 (보스 공격이 호출하는 함수들과 같은 모양)
func take_damage(amount: float, _kind: StringName = &"normal", _guard_ratio: float = -1.0) -> void:
	if _dead or amount <= 0.0:
		return
	health -= amount
	var dn := get_node_or_null("/root/DamageNumbers")
	if dn != null:
		dn.spawn(amount, global_position + Vector2(0, -70), &"player")
	if _hit_flash != null:
		_hit_flash.flash(0.12)
	if health <= 0.0:
		_die()


# 위로 뜨는 반응만 받음 (기절은 무시). 피해는 take_damage 에서 따로 들어옴
func apply_hit_reaction(reaction: Dictionary) -> void:
	if _dead:
		return
	var launch: float = float(reaction.get("launch", 0.0))
	if launch > 0.0:
		velocity.y = -launch


func _die() -> void:
	if _dead:
		return
	_dead = true
	_leave_groups()
	set_deferred("collision_layer", 0)
	died.emit()
	_fade_out(die_animation)


# 시간이 다 되어 사라짐
func _vanish() -> void:
	if _dead:
		return
	_dead = true
	_leave_groups()
	set_deferred("collision_layer", 0)
	died.emit()
	_fade_out(&"")


func _leave_groups() -> void:
	remove_from_group(hittable_group)  # 보스가 더 이상 노리지 않음
	for g in helper_groups:
		remove_from_group(g)


func _fade_out(anim: StringName) -> void:
	if sprite != null and anim != &"" and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim):
		sprite.sprite_frames.set_animation_loop(anim, false)
		sprite.play(anim)
		await sprite.animation_finished
	if sprite == null:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(sprite, "modulate:a", 0.0, maxf(die_fade_time, 0.01))
	tw.tween_callback(queue_free)


# ---------- 헬퍼 ----------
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


func _play_anim_restart(primary: StringName, fallback: StringName = &"") -> StringName:
	if sprite == null or sprite.sprite_frames == null:
		return &""
	var anim_name: StringName = &""
	if sprite.sprite_frames.has_animation(primary):
		anim_name = primary
	elif fallback != &"" and sprite.sprite_frames.has_animation(fallback):
		anim_name = fallback
	if anim_name != &"":
		sprite.stop()
		sprite.play(anim_name)
	return anim_name
