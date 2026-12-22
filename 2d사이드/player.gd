extends CharacterBody2D
# godo (Godot 4.x) - 미사와 같은 기본 구조 (체력/패링/기절/사망/아이템/스택/피격 연출)
# 조작: Space 점프 / 마우스 왼쪽 기본공격(베기) / E 스킬1(표창) / R 스킬2(전기 부여) / F 궁극기(분신술) / Shift 대시 / 마우스 오른쪽 방어
#   기본공격, 스킬1, 스킬2, 궁극기, 대시, 방어는 공중에서도 사용 가능

enum State {
	NORMAL, DASH, GUARD,
	ATTACK, SKILL1, SKILL2, ULTIMATE,
	DEAD,
}

# ---------- 이동 ----------
@export var speed: float = 300.0
@export var jump_velocity: float = -400.0
@export var gravity: float = 980.0
@export var friction: float = 1600.0

# ---------- 대시 (Shift) ----------
@export var dash_distance: float = 200.0
@export var dash_duration: float = 0.15
@export var dash_cooldown: float = 0.5
@export var dash_invincible_time: float = 0.2    # 대시를 시작하고 이 시간(초) 동안 피해/기절을 받지 않음 (0이면 끔)

# ---------- 체력 ----------
@export var max_health: float = 100.0
signal health_changed(current: float, maximum: float)

# ---------- 기본공격 (마우스 왼쪽) : 마우스가 있는 쪽(좌/우)으로 베기, 땅/공중 모두 가능 ----------
@export var attack_effect: PackedScene            # 슬래시 이펙트 씬 (skill_effect.gd)
@export var attack_damage: float = 10.0
@export var attack_fallback_duration: float = 0.35
@export var attack_cooldown: float = 0.15
@export var attack_move_speed_ratio: float = 0.3  # 공격하는 동안 이동 속도 (1 = 평소와 같음, 0 = 못 움직임)

# ---------- 스킬1 (E) : 표창 던지기 (마우스 방향) ----------
@export var shuriken_scene: PackedScene           # 표창 씬 (shuriken.gd). 비워두면 코드가 기본 표창(검은 별)을 만듦
@export var shuriken_damage: float = 15.0
@export var shuriken_speed: float = 900.0
@export var shuriken_offset: Vector2 = Vector2(40, -30)  # 오른쪽을 볼 때 표창이 나오는 위치
@export var skill1_throw_delay: float = 0.0       # 동작 시작 후 이 시간(초) 뒤에 표창이 날아감 (던지는 모션에 맞추세요)
@export var skill1_fallback_duration: float = 0.3
@export var skill1_cooldown: float = 3.0
@export var skill1_move_speed_ratio: float = 0.3  # 던지는 동안 이동 속도

# ---------- 스킬2 (R) : 전기 속성 부여 ----------
@export var skill2_effect: PackedScene            # 시전 순간 이펙트 (선택, skill_effect.gd)
@export var electric_aura_effect: PackedScene     # 전기 지속시간 동안 플레이어를 따라다니는 번개 이펙트 (선택)
@export var electric_duration: float = 3.0        # 전기 속성이 붙는 시간(초)
@export var electric_tint: Color = Color(0.55, 0.75, 1.0)  # 전기 상태일 때 캐릭터가 입는 푸른빛
@export var electric_shock_chance: float = 0.3    # 공격이 맞을 때 감전(shock)이 걸릴 확률. 1이면 매번
@export var skill2_fallback_duration: float = 0.5
@export var skill2_cooldown: float = 10.0

# ---------- 궁극기 (F) : 분신술 ----------
@export var clone_scene: PackedScene              # 분신 씬 (shadow_clone.gd). 비워두면 플레이어 모습을 복사해서 자동 생성
@export var clone_count: int = 5
@export var clone_spacing: float = 70.0           # 분신이 처음 서는 간격(px)
@export var clone_health: float = 30.0            # 분신 체력. 피해를 이만큼 받으면 쓰러짐
@export var clone_lifetime: float = 20.0          # 분신이 유지되는 시간(초). 0이면 쓰러질 때까지
@export var clone_attack_ratio: float = 0.6       # 분신 기본공격 피해 = 내 기본공격 피해 × 이 값
@export var clone_shuriken_ratio: float = 0.6     # 분신 표창 피해 = 내 표창 피해 × 이 값
@export var clone_tint: Color = Color(0.75, 0.85, 1.0, 0.85)  # 분신 색 (본체와 구분)
@export var clone_spawn_effect: PackedScene       # 분신이 나타날 때 각 분신 위치에 생기는 연기 이펙트 (선택, skill_effect.gd)
@export var ultimate_effect: PackedScene          # 시전 순간 플레이어에게 붙는 이펙트 (선택)
@export var ultimate_cooldown: float = 40.0
@export var ult_fallback_duration: float = 0.6

# ---------- 효과음 (비워두면 소리 없음). 소리마다 크기(dB)를 따로 조절할 수 있어요 ----------
@export var sfx_master_volume_db: float = 0.0
@export var sfx_bus: StringName = &"Master"
@export var dash_sound: AudioStream
@export var dash_sound_volume_db: float = 0.0
@export var attack_sound: AudioStream
@export var attack_sound_volume_db: float = 0.0
@export var skill1_sound: AudioStream             # 표창 던질 때
@export var skill1_sound_volume_db: float = 0.0
@export var skill2_sound: AudioStream             # 전기 부여
@export var skill2_sound_volume_db: float = 0.0
@export var ultimate_sound: AudioStream           # 분신술
@export var ultimate_sound_volume_db: float = 0.0
@export var guard_sound: AudioStream
@export var guard_sound_volume_db: float = 0.0

# ---------- 피격 (피해를 받을 때) : 효과음 + 화면 흔들림 + 게임패드 진동 ----------
@export var damage_number_offset: Vector2 = Vector2(0, -90)
@export var stun_animation: StringName = &"hurt"
@export var death_sound: AudioStream
@export var death_sound_volume_db: float = 0.0
@export var death_animation: StringName = &"die"
@export var death_fade_time: float = 0.6
@export var hit_flash_duration: float = 0.12
@export var hit_sound: AudioStream
@export var hit_sound_volume_db: float = 0.0
@export var hit_shake_strength: float = 8.0
@export var hit_shake_duration: float = 0.25
@export var hit_vibration_enabled: bool = true
@export var hit_vibration_weak: float = 0.5
@export var hit_vibration_strong: float = 0.8
@export var hit_vibration_duration: float = 0.25

# ---------- 방어 / 패링 (우클릭) ----------
@export var guard_move_speed_ratio: float = 0.3
@export var guard_damage_reduction: float = 0.7
@export var parry_window: float = 0.2
@export var parry_knockback_speed: float = 350.0
@export var parry_effect: PackedScene
@export var parry_sound: AudioStream
@export var parry_sound_volume_db: float = 0.0
@export var parry_hit_stop_time: float = 0.15  # 패링 성공 시 화면이 멈추는 시간(초). 0이면 끔 (0.1~0.3 추천)
signal parried
signal died
signal attacked  # 기본 공격을 할 때마다 발생 (아이템의 "N번 공격마다" 조건용)
signal dim_background(duration: float)     # (이 캐릭터는 쓰지 않지만 배경 어둡게 하는 스크립트 연결용으로 남겨 둠)
signal restore_background(duration: float)

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var state: State = State.NORMAL
var health: float = 0.0
var state_time_left: float = 0.0
var _active_effect: Node = null

var dash_time_left: float = 0.0
var dash_dir: float = 1.0
var dash_cooldown_left: float = 0.0
var _dash_invincible_left: float = 0.0  # 대시 무적이 남은 시간
var attack_cooldown_left: float = 0.0
var skill1_cooldown_left: float = 0.0
var skill2_cooldown_left: float = 0.0
var ultimate_cooldown_left: float = 0.0

var stun_time_left: float = 0.0
var attack_elements: Array = []          # 아이템으로 부여된 공격 속성 (ItemManager가 채움)
var item_damage_multiplier: float = 1.0
var item_speed_multiplier: float = 1.0
var electric_time_left: float = 0.0      # 전기 속성이 남은 시간
var guard_time: float = 0.0
var clones: Array = []                   # 지금 살아있는 분신들
var _hit_flash: HitFlash = null
var _throw_delay_left: float = 0.0
var _throw_pending: bool = false
var _electric_fx: Node = null


func _ready() -> void:
	_ensure_key("jump", KEY_SPACE)
	_bind_key("dash", KEY_SHIFT)
	_bind_key("skill1", KEY_E)
	_bind_key("skill2", KEY_R)
	_bind_key("ultimate", KEY_F)
	_bind_mouse("guard", MOUSE_BUTTON_RIGHT)
	_bind_mouse("attack", MOUSE_BUTTON_LEFT)
	add_to_group("player")  # 보스가 이 그룹을 감지합니다
	health = max_health
	_apply_item_loadout()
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


# 키 설정을 이 키 하나로 바꿈 (예전에 등록된 키/프로젝트 설정의 키는 지움. 같은 키가 두 동작에 겹치지 않게 함)
func _bind_key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)


func _bind_mouse(action: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _ensure_mouse(action: StringName, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventMouseButton and ev.button_index == button:
			return
	var new_ev := InputEventMouseButton.new()
	new_ev.button_index = button
	InputMap.action_add_event(action, new_ev)


# ---------- 피격 연출 ----------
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


func _play_sound(stream: AudioStream, volume_db: float = 0.0) -> void:
	if stream == null:
		return
	var sfx := AudioStreamPlayer.new()
	sfx.stream = stream
	sfx.volume_db = volume_db + sfx_master_volume_db
	sfx.bus = sfx_bus
	add_child(sfx)
	sfx.play()
	sfx.finished.connect(sfx.queue_free)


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


# ---------- 아이템 (ItemManager가 호출) ----------
func _apply_item_loadout() -> void:
	var im := get_node_or_null("/root/ItemManager")
	if im != null:
		im.apply_loadout_to(self)


func apply_item_modifiers(bonus_max_health: float, damage_percent: float, speed_percent: float) -> void:
	max_health += bonus_max_health
	health = max_health
	item_damage_multiplier = 1.0 + damage_percent / 100.0
	item_speed_multiplier = 1.0 + speed_percent / 100.0
	health_changed.emit(health, max_health)


func set_attack_elements(elements: Array) -> void:
	attack_elements = elements


func spawn_item_special(scene: PackedScene, damage: float) -> void:
	_spawn_effect(scene, _damage(damage), -1.0)


# 지금 공격에 붙는 속성 = 아이템 속성 + (전기 상태면) 감전. 분신도 이 값을 가져다 씀
func get_attack_elements() -> Array:
	return build_elements(electric_time_left > 0.0)


# electric 이 true 면 아이템 속성에 감전을 더한 목록. 분신도 자기 전기 상태에 맞춰 이 함수를 씀
func build_elements(electric: bool) -> Array:
	if electric:
		var list: Array = attack_elements.duplicate()
		list.append({"id": &"shock", "params": {}, "chance": electric_shock_chance})
		return list
	return attack_elements


# 분신 피해: 내 피해 × 분신 비율 × 조력자 강화 아이템 배율. electric = 그 분신이 전기 상태인지
func get_clone_attack_damage(electric: bool = false) -> float:
	return _damage_for(attack_damage, electric) * clone_attack_ratio * _ally_multiplier()


func get_clone_shuriken_damage(electric: bool = false) -> float:
	return _damage_for(shuriken_damage, electric) * clone_shuriken_ratio * _ally_multiplier()


func _ally_multiplier() -> float:
	var im := get_node_or_null("/root/ItemManager")
	if im != null and im.has_method("get_ally_damage_multiplier"):
		return im.get_ally_damage_multiplier()
	return 1.0


# ---------- 사망 ----------
func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	velocity.x = 0.0
	_clear_effect()
	_clear_electric()
	_set_electric_tint(false)
	remove_from_group("player")
	set_deferred("collision_layer", 0)
	_play_sound_detached(death_sound, death_sound_volume_db)
	died.emit()

	if sprite.sprite_frames.has_animation(death_animation):
		sprite.sprite_frames.set_animation_loop(death_animation, false)
		sprite.play(death_animation)
		await sprite.animation_finished
	var tween := create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, maxf(death_fade_time, 0.01))
	tween.tween_callback(queue_free)


func apply_hit_reaction(reaction: Dictionary) -> void:
	if state == State.DEAD or state == State.GUARD:
		return
	if _dash_invincible_left > 0.0:
		return  # 대시 무적 중에는 띄우기/기절도 무시
	if Time.get_ticks_msec() < _block_react_until:
		return  # 조력자가 막아준 직후의 띄우기/기절도 무시
	var launch: float = float(reaction.get("launch", 0.0))
	var stun: float = float(reaction.get("stun", 0.0))
	if launch > 0.0:
		velocity.y = -launch
	if stun > 0.0:
		stun_time_left = maxf(stun_time_left, stun)
		state = State.NORMAL  # 하던 동작이 끊김
		_throw_pending = false
		_clear_effect()


func heal(amount: float) -> void:
	health = clamp(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)
	_show_damage_number(amount, &"heal")


func _show_damage_number(amount: float, kind: StringName) -> void:
	var dn := get_node_or_null("/root/DamageNumbers")
	if dn != null:
		dn.spawn(amount, global_position + damage_number_offset, kind)


func _on_parry() -> void:
	_play_anim_restart(&"parry")
	velocity.x = -_facing() * parry_knockback_speed
	_spawn_effect(parry_effect, 0.0, -1.0)
	_play_sound(parry_sound, parry_sound_volume_db)
	if parry_hit_stop_time > 0.0:
		HitStop.freeze(get_tree(), parry_hit_stop_time)  # 패링 성공 타격감: 화면 잠깐 멈춤
	parried.emit()


var _block_react_until: int = 0  # 조력자가 막아준 직후 이 시각(ms)까지는 띄우기/기절 반응을 무시


# 조력자("damage_blocker" 그룹, 찐빵이 등)가 이번 피해를 대신 막아줬는지. true 면 이번 피해는 0
func _helper_block(amount: float) -> bool:
	if amount <= 0.0:
		return false
	for n in get_tree().get_nodes_in_group(&"damage_blocker"):
		if is_instance_valid(n) and n.has_method("try_block_for") and n.try_block_for(self, amount):
			_block_react_until = Time.get_ticks_msec() + 200
			return true
	return false


func take_damage(amount: float, kind: StringName = &"normal", guard_ratio: float = -1.0) -> void:
	if state == State.DEAD:
		return
	if _dash_invincible_left > 0.0 and amount > 0.0:
		return  # 대시 무적 중에는 피해를 받지 않음
	if state != State.GUARD and _helper_block(amount):
		return  # 조력자(찐빵이)가 대신 막아줌: 피해 0
	if state == State.GUARD:
		if guard_time <= parry_window:
			_on_parry()
			return
		amount *= guard_ratio if guard_ratio >= 0.0 else (1.0 - guard_damage_reduction)
	health = clamp(health - amount, 0.0, max_health)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_die.call_deferred()
	if amount > 0.0:
		_show_damage_number(amount, &"player" if kind == &"normal" else kind)
		_on_hurt()


func _physics_process(delta: float) -> void:
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)
	_dash_invincible_left = max(_dash_invincible_left - delta, 0.0)
	attack_cooldown_left = max(attack_cooldown_left - delta, 0.0)
	skill1_cooldown_left = max(skill1_cooldown_left - delta, 0.0)
	skill2_cooldown_left = max(skill2_cooldown_left - delta, 0.0)
	ultimate_cooldown_left = max(ultimate_cooldown_left - delta, 0.0)
	_tick_electric(delta)

	if state == State.DEAD:
		velocity.x = 0.0
		if not is_on_floor():
			velocity.y += gravity * delta
		move_and_slide()
		return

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
		State.SKILL1:
			_skill1_state(delta)
		State.SKILL2:
			_skill2_state(delta)
		State.ULTIMATE:
			_ultimate_state(delta)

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

	if Input.is_action_just_pressed("dash") and dash_cooldown_left <= 0.0:
		_start_dash(direction)
		return

	if Input.is_action_just_pressed("ultimate") and ultimate_cooldown_left <= 0.0:
		_start_ultimate()
		return

	if Input.is_action_just_pressed("skill2") and skill2_cooldown_left <= 0.0:
		_start_skill2()
		return

	if Input.is_action_just_pressed("skill1") and skill1_cooldown_left <= 0.0:
		_start_skill1()
		return

	if Input.is_action_just_pressed("attack") and attack_cooldown_left <= 0.0:
		_start_attack()
		return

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
	if input_dir != 0.0:
		dash_dir = sign(input_dir)
	else:
		dash_dir = _facing()
	sprite.flip_h = dash_dir < 0
	dash_time_left = dash_duration
	state = State.DASH
	_dash_invincible_left = dash_invincible_time  # 대시 무적 시작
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


# ---------- 방어 ----------
func _guard_state(delta: float) -> void:
	guard_time += delta
	if not is_on_floor():
		velocity.y += gravity * delta
	var guard_target: float = Input.get_axis("move_left", "move_right") * _current_speed() * guard_move_speed_ratio
	velocity.x = move_toward(velocity.x, guard_target, friction * delta)
	if not Input.is_action_pressed("guard"):
		state = State.NORMAL


# ---------- 기본공격: 마우스가 있는 쪽으로 베기 (땅/공중) ----------
func _start_attack() -> void:
	_face_mouse()  # 마우스가 있는 쪽(좌/우)을 보고 벤다
	state = State.ATTACK
	var anim_name: StringName = _play_anim_restart(&"attack" if is_on_floor() else &"air_attack", &"attack")
	state_time_left = _anim_length(anim_name, attack_fallback_duration)
	_spawn_effect(attack_effect, _damage(attack_damage), -1.0)
	attacked.emit()
	_play_sound(attack_sound, attack_sound_volume_db)


func _attack_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = Input.get_axis("move_left", "move_right") * _current_speed() * attack_move_speed_ratio
	state_time_left -= delta
	if state_time_left <= 0.0:
		attack_cooldown_left = attack_cooldown
		state = State.NORMAL


# ---------- 스킬1: 표창 던지기 (마우스 방향) ----------
func _start_skill1() -> void:
	_face_mouse()
	state = State.SKILL1
	var anim_name: StringName = _play_anim_restart(&"skill1", &"attack")
	state_time_left = maxf(_anim_length(anim_name, skill1_fallback_duration), skill1_throw_delay)
	_throw_delay_left = skill1_throw_delay
	_throw_pending = true
	if skill1_throw_delay <= 0.0:
		_throw_now()


func _skill1_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = Input.get_axis("move_left", "move_right") * _current_speed() * skill1_move_speed_ratio
	if _throw_pending:
		_throw_delay_left -= delta
		if _throw_delay_left <= 0.0:
			_throw_now()
	state_time_left -= delta
	if state_time_left <= 0.0:
		if _throw_pending:
			_throw_now()
		skill1_cooldown_left = skill1_cooldown
		state = State.NORMAL


# 표창을 실제로 던짐: 나 + 모든 분신이 같이 던짐
func _throw_now() -> void:
	_throw_pending = false
	_face_mouse()
	var muzzle: Vector2 = _muzzle_position()
	var aim: Vector2 = _aim_direction(muzzle)
	var mouse_pos: Vector2 = get_global_mouse_position()
	_spawn_shuriken(muzzle, aim)
	_play_sound(skill1_sound, skill1_sound_volume_db)
	_prune_clones()
	for c in clones:
		c.throw_shuriken(mouse_pos, aim)


func _spawn_shuriken(pos: Vector2, aim: Vector2) -> void:
	var s = shuriken_scene.instantiate() if shuriken_scene != null else Shuriken.new()
	if "damage" in s:
		s.damage = _damage(shuriken_damage)
	if "speed" in s:
		s.speed = shuriken_speed
	if "direction" in s:
		s.direction = aim
	if "on_hit_status" in s:
		s.on_hit_status = get_attack_elements()
	if "electric" in s:
		s.electric = electric_time_left > 0.0  # 전기 상태면 표창 색이 바뀜
	get_parent().add_child(s)
	if s is Node2D:
		s.global_position = pos


# ---------- 스킬2: 전기 속성 부여 ----------
func _start_skill2() -> void:
	state = State.SKILL2
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"skill2")
	state_time_left = _anim_length(anim_name, skill2_fallback_duration)
	_spawn_effect(skill2_effect, 0.0, -1.0)
	_play_sound(skill2_sound, skill2_sound_volume_db)
	electric_time_left = electric_duration
	_start_electric_fx()
	_set_electric_tint(true)
	_prune_clones()
	for c in clones:
		c.apply_electric(electric_duration)  # 분신도 같이 전기 부여


func _skill2_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = 0.0
	state_time_left -= delta
	if state_time_left <= 0.0:
		skill2_cooldown_left = skill2_cooldown
		state = State.NORMAL


func _tick_electric(delta: float) -> void:
	if electric_time_left <= 0.0:
		return
	electric_time_left -= delta
	if electric_time_left <= 0.0:
		electric_time_left = 0.0
		_clear_electric()
		_set_electric_tint(false)


# 번개 이펙트: 전기 지속시간 동안 플레이어를 따라다님 (다시 쓰면 새로 시작)
func _start_electric_fx() -> void:
	_clear_electric()
	if electric_aura_effect == null:
		return
	_electric_fx = electric_aura_effect.instantiate()
	if "damage" in _electric_fx:
		_electric_fx.damage = 0.0
	if "lifetime" in _electric_fx:
		_electric_fx.lifetime = electric_duration
	add_child(_electric_fx)


# 전기 상태일 때 푸른빛. StatusEffects 노드가 있으면 그 기본 색으로, 없으면 스프라이트 색으로 처리
func _set_electric_tint(on: bool) -> void:
	var color: Color = electric_tint if on else Color.WHITE
	var se := get_node_or_null("StatusEffects")
	if se != null and se.has_method("set_base_tint"):
		se.set_base_tint(color)
	else:
		sprite.modulate = color


func _clear_electric() -> void:
	if is_instance_valid(_electric_fx):
		_electric_fx.queue_free()
	_electric_fx = null


# ---------- 궁극기: 분신술 ----------
func _start_ultimate() -> void:
	state = State.ULTIMATE
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"ultimate", &"skill2")
	state_time_left = _anim_length(anim_name, ult_fallback_duration)
	_spawn_effect(ultimate_effect, 0.0, -1.0)
	_play_sound(ultimate_sound, ultimate_sound_volume_db)
	_spawn_clones()


func _ultimate_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = 0.0
	state_time_left -= delta
	if state_time_left <= 0.0:
		ultimate_cooldown_left = ultimate_cooldown
		state = State.NORMAL


func _spawn_clones() -> void:
	# 이전 분신은 정리하고 새로 만듦
	_prune_clones()
	for c in clones:
		if is_instance_valid(c):
			c.queue_free()
	clones.clear()
	for i in clone_count:
		var offset_x: float = (i - (clone_count - 1) * 0.5) * clone_spacing
		var c = clone_scene.instantiate() if clone_scene != null else ShadowClone.new()
		c.setup(self, i, offset_x)
		get_parent().add_child(c)  # 플레이어 다음 순서로 추가되므로 카메라/아이템이 본체를 먼저 찾음
		c.global_position = global_position + Vector2(offset_x, 0.0)
		c.set_facing(_facing())
		if electric_time_left > 0.0:
			c.apply_electric(electric_time_left)  # 전기 상태에서 생긴 분신도 남은 시간만큼 전기
		clones.append(c)
		_spawn_effect_at(clone_spawn_effect, c.global_position)


func _prune_clones() -> void:
	var alive: Array = []
	for c in clones:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			alive.append(c)
	clones = alive


# ---------- 헬퍼 ----------
func _facing() -> float:
	return -1.0 if sprite.flip_h else 1.0


func _face_mouse() -> void:
	var dx: float = get_global_mouse_position().x - global_position.x
	if absf(dx) > 4.0:
		sprite.flip_h = dx < 0.0


func _muzzle_position() -> Vector2:
	return global_position + Vector2(shuriken_offset.x * _facing(), shuriken_offset.y)


func _aim_direction(origin: Vector2) -> Vector2:
	var d: Vector2 = get_global_mouse_position() - origin
	if d.length() < 1.0:
		return Vector2(_facing(), 0.0)
	return d.normalized()


func _current_speed() -> float:
	return speed * item_speed_multiplier


func _damage(base: float) -> float:
	return _damage_for(base, electric_time_left > 0.0)


# 전기 속성 공격(스킬2 중이거나 감전 속성 아이템을 가졌을 때)이면 '전기 강화' 아이템 배율이 곱해짐
func _damage_for(base: float, electric: bool) -> float:
	var mult: float = item_damage_multiplier
	var has_shock: bool = electric
	if not has_shock:
		for e in attack_elements:
			if e.get("id", &"") == &"shock":
				has_shock = true
				break
	if has_shock:
		var im := get_node_or_null("/root/ItemManager")
		if im != null and im.has_method("get_electric_damage_multiplier"):
			mult *= im.get_electric_damage_multiplier()
	return base * mult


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


# 이펙트 씬을 캐릭터 자식으로 생성 (바라보는 방향에 맞춰 좌우 반전). 공격 이펙트에는 전기 포함 속성이 붙음
func _spawn_effect(scene: PackedScene, damage: float, effect_lifetime: float) -> Node:
	if scene == null:
		return null
	var effect := scene.instantiate()
	if "damage" in effect:
		effect.damage = damage
	if effect_lifetime > 0.0 and "lifetime" in effect:
		effect.lifetime = effect_lifetime
	if damage > 0.0 and "on_hit_status" in effect:
		effect.on_hit_status = get_attack_elements()
	add_child(effect)
	if effect is Node2D:
		effect.scale.x *= _facing()
	return effect


# 이펙트를 특정 위치에 생성 (따라다니지 않음, 피해 없음)
func _spawn_effect_at(scene: PackedScene, pos: Vector2) -> void:
	if scene == null:
		return
	var e := scene.instantiate()
	if "damage" in e:
		e.damage = 0.0
	get_parent().add_child(e)
	if e is Node2D:
		e.global_position = pos


func _clear_effect() -> void:
	if is_instance_valid(_active_effect):
		_active_effect.queue_free()
	_active_effect = null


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
