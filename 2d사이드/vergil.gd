extends CharacterBody2D
# 버질 (Godot 4.x)
# 조작: Space 점프 / 마우스 왼쪽 기본공격 / E 저지먼트 컷 / T 저지먼트 컷 엔드 / Q 대시 / F 방어(패링)
# 기본 시스템(체력, 피격 연출, 방어/패링, 기절, 사망, 아이템, 효과음)은 미사(misa.gd)의 구조를 따릅니다.

enum State { NORMAL, DASH, GUARD, ATTACK, JUDGEMENT, JUDGEMENT_END, DEAD }

# ---------- 이동 ----------
@export var speed: float = 300.0
@export var jump_velocity: float = -400.0
@export var gravity: float = 980.0
@export var friction: float = 1600.0

# ---------- 대시 (Q) ----------
@export var dash_distance: float = 200.0
@export var dash_duration: float = 0.15
@export var dash_cooldown: float = 0.5

# ---------- 체력 ----------
@export var max_health: float = 100.0
signal health_changed(current: float, maximum: float)

# ---------- 기본공격 (마우스 왼쪽) ----------
@export var attack_effect: PackedScene
@export var attack_damage: float = 10.0
@export var attack_fallback_duration: float = 0.4
@export var attack_cooldown: float = 0.2
@export var attack_move_speed_ratio: float = 0.3  # 땅에서 기본공격하는 동안 이동 속도 (1 = 평소와 같음, 0 = 못 움직임)

# ---------- 저지먼트 컷 (E) ----------
@export var judgement_cut_scene: PackedScene      # judgement_cut.tscn 연결
@export var judgement_damage: float = 40.0
@export var judgement_range: float = 800.0        # 이 거리 안의 enemy만 공격. 0이면 거리 제한 없음
@export var judgement_cooldown: float = 6.0
@export var judgement_cast_fallback: float = 0.5  # 시전 애니메이션이 없을 때 서있는 시간
@export var judgement_stagger: float = 0.0        # 적마다 컷이 순서대로 나가는 간격(초). 0이면 동시에

# ---------- 저지먼트 컷 엔드 (T) ----------
@export var judgement_end_scene: PackedScene = preload("res://judgement_cut_end.tscn")  # 기본으로 연결됨 (경로가 다르면 수정)
@export var judgement_end_damage: float = 100.0
@export var judgement_end_cooldown: float = 20.0
@export var judgement_end_fallback: float = 1.0   # s3 애니메이션이 없을 때 서있는 시간
@export var judgement_end_offset: Vector2 = Vector2.ZERO  # 버질 위치 기준 씬 생성 위치 오프셋

# ---------- 방어 / 패링 (F) ----------
@export var guard_move_speed_ratio: float = 0.3   # 방어하는 동안 이동 속도
@export var guard_damage_reduction: float = 0.7   # 방어 중 받는 피해 감소율 (0.7 = 70% 감소)
@export var parry_window: float = 0.2             # 방어를 누른 직후 이 시간(초) 안에 맞으면 패링 성공 (피해 0)
@export var parry_knockback_speed: float = 350.0  # 패링 성공 시 뒤로 밀려나는 속도
@export var parry_effect: PackedScene             # 패링 성공 이펙트 씬 (skill_effect.gd 를 붙인 씬)
@export var parry_sound: AudioStream
@export var parry_sound_volume_db: float = 0.0
signal parried
signal died      # 체력이 0이 되어 쓰러졌을 때 발생 (게임오버 화면 등을 연결할 자리)
signal attacked  # 기본 공격을 할 때마다 발생 (아이템의 "N번 공격마다" 조건용)

# ---------- 효과음 (비워두면 소리 없음) ----------
@export var sfx_master_volume_db: float = 0.0     # 모든 효과음에 더해지는 전체 크기 (줄이려면 음수)
@export var sfx_bus: StringName = &"Master"
@export var dash_sound: AudioStream
@export var dash_sound_volume_db: float = 0.0
@export var attack_sound: AudioStream
@export var attack_sound_volume_db: float = 0.0
@export var guard_sound: AudioStream
@export var guard_sound_volume_db: float = 0.0

# ---------- 피격 (피해를 받을 때) : 효과음 + 번쩍임 + 화면 흔들림 + 게임패드 진동 ----------
@export var damage_number_offset: Vector2 = Vector2(0, -90)  # 피해 숫자가 뜨는 위치 (캐릭터 위치 기준)
@export var stun_animation: StringName = &"hurt"  # 기절해서 못 움직일 때 재생 (없으면 무시)
@export var death_sound: AudioStream
@export var death_sound_volume_db: float = 0.0
@export var death_animation: StringName = &"die"  # 쓰러지는 애니메이션 (없으면 바로 사라지기 시작함)
@export var death_fade_time: float = 0.6          # 서서히 사라지는 데 걸리는 시간(초)
@export var hit_flash_duration: float = 0.12
@export var hit_sound: AudioStream
@export var hit_sound_volume_db: float = 0.0
@export var hit_shake_strength: float = 8.0       # 화면 흔들림 세기(px). 0이면 끔
@export var hit_shake_duration: float = 0.25
@export var hit_vibration_enabled: bool = true
@export var hit_vibration_weak: float = 0.5
@export var hit_vibration_strong: float = 0.8
@export var hit_vibration_duration: float = 0.25

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var state: State = State.NORMAL
var health: float = 0.0
var state_time_left: float = 0.0

var dash_time_left: float = 0.0
var dash_dir: float = 1.0
var dash_cooldown_left: float = 0.0
var attack_cooldown_left: float = 0.0
var judgement_cooldown_left: float = 0.0
var judgement_end_cooldown_left: float = 0.0

var guard_time: float = 0.0              # 방어를 시작한 뒤 지난 시간 (패링 판정용)
var stun_time_left: float = 0.0          # 기절(못 움직임) 남은 시간
var attack_elements: Array = []          # 아이템으로 부여된 공격 속성 목록 (ItemManager가 채움)
var item_damage_multiplier: float = 1.0  # 아이템으로 늘어난 공격력 배율
var item_speed_multiplier: float = 1.0   # 아이템으로 늘어난 이동속도 배율
var _hit_flash: HitFlash = null          # 피격 시 하얗게 번쩍이는 효과


func _ready() -> void:
	_ensure_key("jump", KEY_SPACE)
	_ensure_key("dash", KEY_Q)
	_ensure_key("skill1", KEY_E)
	_ensure_key("ultimate", KEY_T)
	_ensure_key("guard", KEY_F)
	_ensure_mouse("attack", MOUSE_BUTTON_LEFT)
	add_to_group("player")  # 보스가 이 그룹을 감지합니다
	health = max_health
	_apply_item_loadout()  # 시작 때 고른 아이템 효과 적용
	_hit_flash = HitFlash.new()
	add_child(_hit_flash)
	_hit_flash.setup(sprite)
	health_changed.emit(health, max_health)


func _ensure_key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.physical_keycode == key:
			return
	var new_ev := InputEventKey.new()
	new_ev.physical_keycode = key
	InputMap.action_add_event(action, new_ev)


func _ensure_mouse(action: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventMouseButton and ev.button_index == button:
			return
	var new_ev := InputEventMouseButton.new()
	new_ev.button_index = button
	InputMap.action_add_event(action, new_ev)


# ---------- 아이템 (ItemManager가 호출) ----------
func _apply_item_loadout() -> void:
	var im := get_node_or_null("/root/ItemManager")
	if im != null:
		im.apply_loadout_to(self)


# 패시브 능력치: 최대 체력 증가, 공격력/이동속도 % 증가
func apply_item_modifiers(bonus_max_health: float, damage_percent: float, speed_percent: float) -> void:
	max_health += bonus_max_health
	health = max_health
	item_damage_multiplier = 1.0 + damage_percent / 100.0
	item_speed_multiplier = 1.0 + speed_percent / 100.0
	health_changed.emit(health, max_health)


# 공격에 속성 부여: [{"id": &"burn", "params": {...}, "chance": 0.3}, ...]
func set_attack_elements(elements: Array) -> void:
	attack_elements = elements


# 조건 발동 특수공격: 플레이어 위치에 이펙트 씬(skill_effect.gd)을 생성
func spawn_item_special(scene: PackedScene, damage: float) -> void:
	_spawn_effect(scene, _damage(damage), -1.0)


# 체력 회복 (아이템 등에서 호출). 체력바가 같이 갱신되고 초록색 +숫자가 뜸
func heal(amount: float) -> void:
	health = clamp(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)
	_show_damage_number(amount, &"heal")


# ---------- 피해 / 기절 / 사망 ----------
# 피해를 받음 (보스 공격 등에서 호출). 체력이 바뀌면 health_changed 시그널로 체력바가 갱신됨
# guard_ratio: 0 이상이면 방어 중일 때 받는 피해 비율을 이 값으로 정함 (보스의 강화 베기 등). -1이면 guard_damage_reduction 사용
func take_damage(amount: float, kind: StringName = &"normal", guard_ratio: float = -1.0) -> void:
	if state == State.DEAD:
		return
	if state == State.GUARD:
		if guard_time <= parry_window:
			_on_parry()  # 패링 성공: 피해를 완전히 막음
			return
		amount *= guard_ratio if guard_ratio >= 0.0 else (1.0 - guard_damage_reduction)  # 일반 방어: 피해 감소
	health = clamp(health - amount, 0.0, max_health)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_die.call_deferred()  # 체력 0: 이번 피격 연출이 끝난 뒤 사망 처리
	if amount > 0.0:
		_show_damage_number(amount, &"player" if kind == &"normal" else kind)
		_on_hurt()  # 실제로 피해를 받았을 때만 (패링으로 완전히 막은 경우는 제외)


# 보스 공격에 맞았을 때의 반응: launch = 위로 뜨는 속도, stun = 못 움직이는 시간(초). 방어 중이면 막아냄
func apply_hit_reaction(reaction: Dictionary) -> void:
	if state == State.DEAD or state == State.GUARD:
		return
	var launch: float = float(reaction.get("launch", 0.0))
	var stun: float = float(reaction.get("stun", 0.0))
	if launch > 0.0:
		velocity.y = -launch
	if stun > 0.0:
		stun_time_left = maxf(stun_time_left, stun)
		state = State.NORMAL  # 하던 동작(공격, 스킬 등)이 끊김


# 패링 성공: 피해를 막고 뒤로 밀려남
func _on_parry() -> void:
	_play_anim_restart(&"parry")  # parry 애니메이션이 있으면 재생 (없으면 무시)
	velocity.x = -_facing() * parry_knockback_speed
	_spawn_effect(parry_effect, 0.0, -1.0)  # 패링 이펙트 (피해 없는 순수 시각 효과)
	_play_sound(parry_sound, parry_sound_volume_db)
	parried.emit()


# 피해를 받았을 때: 하얗게 번쩍임 + 효과음 + 화면 흔들림 + 게임패드 진동
func _on_hurt() -> void:
	if _hit_flash != null:
		_hit_flash.flash(hit_flash_duration)
	_play_sound(hit_sound, hit_sound_volume_db)
	if hit_shake_strength > 0.0:
		var cam := get_viewport().get_camera_2d()
		if cam != null and cam.has_method("shake"):
			cam.shake(hit_shake_strength, hit_shake_duration)
	if hit_vibration_enabled:
		for device in Input.get_connected_joypads():
			Input.start_joy_vibration(device, hit_vibration_weak, hit_vibration_strong, hit_vibration_duration)


# 피해 숫자 표시 (DamageNumbers 오토로드가 없으면 건너뜀)
func _show_damage_number(amount: float, kind: StringName) -> void:
	var dn := get_node_or_null("/root/DamageNumbers")
	if dn != null:
		dn.spawn(amount, global_position + damage_number_offset, kind)


# 체력이 0이 되면: 효과음 재생 → (die 애니메이션이 있으면 재생) → 서서히 사라지고 제거
func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	velocity.x = 0.0
	remove_from_group("player")  # 보스, 체력바 등이 더 이상 이 캐릭터를 대상으로 삼지 않음
	set_deferred("collision_layer", 0)  # 쓰러진 뒤에는 공격에 맞지 않음 (보스의 감지에서도 빠짐)
	_play_sound_detached(death_sound, death_sound_volume_db)
	died.emit()

	if sprite.sprite_frames.has_animation(death_animation):
		sprite.sprite_frames.set_animation_loop(death_animation, false)  # 한 번만 재생
		sprite.play(death_animation)
		await sprite.animation_finished
	var tween := create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, maxf(death_fade_time, 0.01))
	tween.tween_callback(queue_free)


# ---------- 효과음 ----------
# 연속으로 울려도 끊기지 않도록 매번 새 플레이어를 만들고, 끝나면 정리함
func _play_sound(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var sfx := AudioStreamPlayer.new()
	sfx.stream = stream
	sfx.volume_db = volume_db + sfx_master_volume_db  # 소리별 크기 + 전체 크기
	sfx.bus = sfx_bus
	add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)


# 캐릭터가 사라져도 소리가 끝까지 나오도록, 캐릭터가 아니라 현재 씬에 붙여서 재생
func _play_sound_detached(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var sfx := AudioStreamPlayer.new()
	sfx.stream = stream
	sfx.volume_db = volume_db + sfx_master_volume_db
	sfx.bus = sfx_bus
	scene.add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)


func _physics_process(delta: float) -> void:
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)
	attack_cooldown_left = max(attack_cooldown_left - delta, 0.0)
	judgement_cooldown_left = max(judgement_cooldown_left - delta, 0.0)
	judgement_end_cooldown_left = max(judgement_end_cooldown_left - delta, 0.0)

	# 쓰러진 뒤에는 입력을 받지 않고 제자리에서 중력만 받음
	if state == State.DEAD:
		velocity.x = 0.0
		if not is_on_floor():
			velocity.y += gravity * delta
		move_and_slide()
		return

	# 기절 중: 입력을 받지 않고 중력과 관성만 받음 (보스 꼬리 내려찍기에 맞았을 때 등)
	if stun_time_left > 0.0:
		stun_time_left -= delta
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		if not is_on_floor():
			velocity.y += gravity * delta
		_play_anim(stun_animation)
		move_and_slide()
		return

	match state:
		State.NORMAL:
			_normal_state(delta)
		State.DASH:
			_dash_state(delta)
		State.GUARD:
			_guard_state(delta)
		State.ATTACK:
			_attack_state(delta)
		State.JUDGEMENT:
			_judgement_state(delta)
		State.JUDGEMENT_END:
			_judgement_end_state(delta)

	move_and_slide()


# ---------- 일반 상태 (이동/점프) ----------
func _normal_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	var direction: float = Input.get_axis("move_left", "move_right")
	if direction != 0:
		velocity.x = direction * _current_speed()
		sprite.flip_h = direction < 0
	else:
		velocity.x = move_toward(velocity.x, 0, friction * delta)

	# 대시 (Q) : 공중에서도 가능
	if Input.is_action_just_pressed("dash") and dash_cooldown_left <= 0.0:
		_start_dash(direction)
		return

	# 저지먼트 컷 (E) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("skill1") and judgement_cooldown_left <= 0.0:
		_start_judgement()
		return

	# 저지먼트 컷 엔드 (T) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("ultimate") and judgement_end_cooldown_left <= 0.0:
		_start_judgement_end()
		return

	# 기본공격 (클릭) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("attack") and attack_cooldown_left <= 0.0:
		_start_attack()
		return

	# 방어 (F 누르고 있는 동안) : 땅/공중 모두 가능
	if Input.is_action_pressed("guard"):
		state = State.GUARD
		guard_time = 0.0
		_play_sound(guard_sound, guard_sound_volume_db)
		if is_on_floor():
			velocity.x = 0.0
		_play_anim("guard")
		return

	if not is_on_floor():
		_play_anim("jump")
	elif direction != 0:
		_play_anim("run")
	else:
		_play_anim("idle")


# ---------- 대시 ----------
func _start_dash(input_dir: float) -> void:
	dash_dir = sign(input_dir) if input_dir != 0.0 else _facing()
	sprite.flip_h = dash_dir < 0
	dash_time_left = dash_duration
	state = State.DASH
	_play_anim("dash")
	_play_sound(dash_sound, dash_sound_volume_db)


func _dash_state(delta: float) -> void:
	var start_speed: float = 2.0 * dash_distance / dash_duration
	var ratio: float = clamp(dash_time_left / dash_duration, 0.0, 1.0)
	velocity.x = dash_dir * start_speed * ratio
	velocity.y = 0.0
	dash_time_left -= delta
	if dash_time_left <= 0.0:
		velocity.x = 0.0
		dash_cooldown_left = dash_cooldown
		state = State.NORMAL


# ---------- 방어 / 패링 (땅/공중) ----------
func _guard_state(delta: float) -> void:
	guard_time += delta
	if not is_on_floor():
		velocity.y += gravity * delta
	# 방어 중에도 느리게 이동 가능. 패링으로 밀려난 속도는 서서히 줄어들며 이어짐
	var guard_target: float = Input.get_axis("move_left", "move_right") * _current_speed() * guard_move_speed_ratio
	velocity.x = move_toward(velocity.x, guard_target, friction * delta)
	if not Input.is_action_pressed("guard"):
		state = State.NORMAL


# ---------- 기본공격 ----------
func _start_attack() -> void:
	state = State.ATTACK
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"attack")
	state_time_left = _anim_length(anim_name, attack_fallback_duration)
	_spawn_effect(attack_effect, _damage(attack_damage), -1.0)
	attacked.emit()
	_play_sound(attack_sound, attack_sound_volume_db)


func _attack_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	# 공격 중에도 느리게 이동 가능 (바라보는 방향은 바뀌지 않음)
	velocity.x = Input.get_axis("move_left", "move_right") * _current_speed() * attack_move_speed_ratio
	state_time_left -= delta
	if state_time_left <= 0.0:
		attack_cooldown_left = attack_cooldown
		state = State.NORMAL


# ---------- 저지먼트 컷 (E) ----------
# 시전 모션(애니메이션 "s1", 없으면 그냥 서있음) 동안 가만히 서고,
# 시전과 동시에 enemy 그룹의 적마다 저지먼트 컷 씬을 하나씩 생성
func _start_judgement() -> void:
	state = State.JUDGEMENT
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"s1")
	state_time_left = _anim_length(anim_name, judgement_cast_fallback)
	_cast_judgement_cuts()


func _judgement_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = 0.0
	state_time_left -= delta
	if state_time_left <= 0.0:
		judgement_cooldown_left = judgement_cooldown
		state = State.NORMAL


func _cast_judgement_cuts() -> void:
	if judgement_cut_scene == null:
		return  # 씬이 아직 연결 안 됐으면 시전 모션만 재생
	var index: int = 0
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if judgement_range > 0.0 and global_position.distance_to(enemy.global_position) > judgement_range:
			continue
		if judgement_stagger > 0.0:
			_spawn_cut_delayed(enemy, judgement_stagger * index)
		else:
			_spawn_cut(enemy)
		index += 1


func _spawn_cut_delayed(enemy: Node2D, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if is_instance_valid(enemy):
		_spawn_cut(enemy)


func _spawn_cut(enemy: Node2D) -> void:
	var cut := judgement_cut_scene.instantiate()
	cut.target = enemy
	cut.damage = _damage(judgement_damage)  # 아이템 공격력 증가 반영
	if "on_hit_status" in cut:
		cut.on_hit_status = attack_elements  # 아이템 속성 부여 (씬에 해당 변수가 있을 때만)
	get_parent().add_child(cut)  # 캐릭터가 아니라 메인 씬에 생성 (적을 따라다니므로)


# ---------- 저지먼트 컷 엔드 (T) ----------
# 가만히 서서 s3 애니메이션을 재생하고, 동시에 저지먼트 컷 엔드 씬을 생성
# (씬이 몇 프레임 뒤에 재생될지는 judgement_cut_end.gd 의 delay_frames 로 조절)
func _start_judgement_end() -> void:
	state = State.JUDGEMENT_END
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"s3")
	state_time_left = _anim_length(anim_name, judgement_end_fallback)
	if judgement_end_scene != null:
		var end_fx := judgement_end_scene.instantiate()
		end_fx.damage = _damage(judgement_end_damage)
		if "on_hit_status" in end_fx:
			end_fx.on_hit_status = attack_elements
		get_parent().add_child(end_fx)
		end_fx.global_position = global_position + judgement_end_offset


func _judgement_end_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = 0.0
	state_time_left -= delta
	if state_time_left <= 0.0:
		judgement_end_cooldown_left = judgement_end_cooldown
		state = State.NORMAL


# ---------- 헬퍼 ----------
func _facing() -> float:
	return -1.0 if sprite.flip_h else 1.0


func _current_speed() -> float:
	return speed * item_speed_multiplier


func _damage(base: float) -> float:
	return base * item_damage_multiplier


# 이펙트 씬을 캐릭터 자식으로 생성 (바라보는 방향에 맞춰 좌우 반전). 생성한 노드를 돌려줌
func _spawn_effect(scene: PackedScene, damage: float, effect_lifetime: float) -> Node:
	if scene == null:
		return null  # 이펙트 씬이 아직 없으면 캐릭터 애니메이션만 재생
	var effect := scene.instantiate()
	if "damage" in effect:
		effect.damage = damage
	if effect_lifetime > 0.0 and "lifetime" in effect:
		effect.lifetime = effect_lifetime
	if damage > 0.0 and "on_hit_status" in effect:
		effect.on_hit_status = attack_elements  # 아이템으로 부여된 속성(상태효과)을 맞은 적에게 검
	add_child(effect)
	if effect is Node2D:
		effect.scale.x *= _facing()  # 씬에서 정해 둔 크기는 유지하고 방향만 뒤집음
	return effect


func _anim_length(anim: StringName, fallback: float) -> float:
	var frames := sprite.sprite_frames
	if anim != &"" and frames and frames.has_animation(anim):
		var total: float = 0.0
		for i in frames.get_frame_count(anim):
			total += frames.get_frame_duration(anim, i)
		var fps: float = frames.get_animation_speed(anim)
		if fps > 0.0 and total > 0.0:
			return total / fps / max(sprite.speed_scale, 0.001)
	return fallback


func _pick_anim(primary: StringName, fallback: StringName = &"") -> StringName:
	var frames := sprite.sprite_frames
	if frames == null:
		return &""
	if frames.has_animation(primary):
		return primary
	if fallback != &"" and frames.has_animation(fallback):
		return fallback
	return &""


func _play_anim(anim: StringName) -> void:
	if sprite.sprite_frames.has_animation(anim) and sprite.animation != anim:
		sprite.play(anim)


func _play_anim_restart(primary: StringName, fallback: StringName = &"") -> StringName:
	var anim_name: StringName = _pick_anim(primary, fallback)
	if anim_name != &"":
		sprite.stop()
		sprite.play(anim_name)
	return anim_name
