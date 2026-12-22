extends CharacterBody2D
# 버질 (Godot 4.x)
# 조작: Space 점프 / 마우스 왼쪽 기본공격 / E 저지먼트 컷 / R 래피드 슬래시 / F 저지먼트 컷 엔드 / Shift 대시 / 마우스 오른쪽 방어(패링)
# 기본 시스템(체력, 피격 연출, 방어/패링, 기절, 사망, 아이템, 효과음)은 미사(misa.gd)의 구조를 따릅니다.

enum State { NORMAL, DASH, GUARD, ATTACK, JUDGEMENT, JUDGEMENT_END, RAPID_SLASH, DEAD }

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

# ---------- 기본공격 (마우스 왼쪽) : 4연타 콤보 ----------
# 클릭할 때마다 1타 → 2타 → 3타 → 4타 순서로 나가고, 4타(마지막)가 끝나면 1타로 돌아갑니다.
# 마지막 타가 아니면 다음 타가 이어질 때까지 combo_reset_time 안에 다시 클릭해야 하고, 늦으면 1타부터 다시 시작해요.
# 아래 배열들은 모두 1타, 2타, 3타, 4타 순서입니다. attack_damages 의 개수가 콤보의 타 수예요 (5개로 늘리면 5연타).
@export var attack_effect: PackedScene               # attack_effects 에서 비어 있는 타가 대신 쓰는 기본 슬래시 이펙트
@export var attack1_effect: PackedScene              # 1타 이펙트 씬 (저지먼트 컷처럼 따로 나뉜 씬). 비우면 아래 attack_effects[0] → attack_effect 순서로 대신 사용
@export var attack2_effect: PackedScene              # 2타 이펙트 씬
@export var attack3_effect: PackedScene              # 3타 이펙트 씬
@export var attack4_effect: PackedScene              # 4타 이펙트 씬
@export var attack_effect_offsets: Array[Vector2] = [Vector2(60, 0), Vector2(60, 0), Vector2(60, 0), Vector2(80, 0)]  # 타별 이펙트가 나타나는 위치: x = 캐릭터 앞으로 떨어진 거리(px, 왼쪽을 볼 땐 자동 반전), y = 위(-)/아래(+)
@export var attack_effect_follow: bool = false       # false: 나타난 자리에 고정 (저지먼트 컷처럼 메인 씬에 생성) / true: 캐릭터를 따라다님
@export var attack_effects: Array[PackedScene] = []  # 타별 슬래시 이펙트 (skill_effect.gd 씬). 인스펙터에서 크기를 4로 늘려 넣으세요
@export var attack_damages: Array[float] = [10.0, 10.0, 12.0, 20.0]  # 타별 피해 (마지막 타를 크게)
@export var attack_animations: Array[StringName] = [&"attack1", &"attack2", &"attack3", &"attack4"]  # 타별 애니메이션 (없으면 "attack" 으로 대신)
@export var attack_lunge_speeds: Array[float] = [120.0, 120.0, 150.0, 260.0]  # 타마다 바라보는 방향으로 앞으로 나아가는 속도
@export var attack_lunge_decel: float = 1800.0       # 앞으로 나아간 속도가 줄어드는 정도 (클수록 금방 멈춤)
@export var attack_fallback_duration: float = 0.4    # 애니메이션이 없을 때 한 타에 걸리는 시간
@export var attack_cooldown: float = 0.05            # 1~3타가 끝난 뒤 다음 클릭을 받기까지의 짧은 대기
@export var combo_end_cooldown: float = 0.6          # 마지막 타가 끝난 뒤의 후딜 (이 시간 동안 다시 공격 못 함)
@export var combo_reset_time: float = 1.0            # 한 타가 끝난 뒤 이 시간(초) 안에 다시 클릭해야 콤보가 이어짐. 넘기면 1타부터
@export var combo_reset_on_other_actions: bool = true  # 대시, 방어, 스킬을 쓰면 콤보를 1타로 되돌림
@export var attack_move_speed_ratio: float = 0.3  # 땅에서 기본공격하는 동안 이동 속도 (1 = 평소와 같음, 0 = 못 움직임)

# ---------- 저지먼트 컷 (E) ----------
@export var judgement_cut_scene: PackedScene      # judgement_cut.tscn 연결
@export var judgement_damage: float = 40.0
@export var judgement_range: float = 800.0        # 이 거리 안의 enemy만 공격. 0이면 거리 제한 없음
@export var judgement_cooldown: float = 6.0
@export var judgement_cast_fallback: float = 0.5  # 시전 애니메이션이 없을 때 서있는 시간
@export var judgement_stagger: float = 0.0        # 적마다 컷이 순서대로 나가는 간격(초). 0이면 동시에
@export var judgement_sound: AudioStream          # 저지먼트 컷 효과음 (E를 누르는 순간 한 번 재생)
@export var judgement_sound_volume_db: float = 0.0

# ---------- 저지먼트 컷 엔드 (F) ----------
@export var judgement_end_scene: PackedScene = preload("res://judgement_cut_end.tscn")  # 기본으로 연결됨 (경로가 다르면 수정)
@export var judgement_end_damage: float = 100.0
@export var judgement_end_cooldown: float = 20.0
@export var judgement_end_fallback: float = 1.0   # s3 애니메이션이 없을 때 서있는 시간
@export var judgement_end_offset: Vector2 = Vector2.ZERO  # 버질 위치 기준 씬 생성 위치 오프셋
@export var judgement_end_sound: AudioStream      # 저지먼트 컷 엔드 효과음 (F를 누르는 순간 재생)
@export var judgement_end_sound_volume_db: float = 0.0

# ---------- 래피드 슬래시 (R) ----------
# 시전 애니메이션(rapid_slash_animation)을 재생하면서 이펙트 씬(skill_effect.gd)을 생성합니다.
# 이펙트 하나가 여러 번 베는 애니메이션이면 spawn_count = 1 로 두고, 이펙트를 여러 번 나눠 소환하고 싶으면 spawn_count 를 늘리세요.
@export var rapid_slash_scene: PackedScene        # 래피드 슬래시 이펙트 씬 (루트에 skill_effect.gd)
@export var rapid_slash_animation: StringName = &"rapid_slash"  # 시전 애니메이션 이름 (없으면 서있기만 함)
@export var rapid_slash_damage: float = 8.0       # 이펙트 한 번(소환 한 번)의 피해. 베는 프레임마다 맞는 건 skill_effect 의 hit 설정을 따름
@export var rapid_slash_cooldown: float = 10.0
@export var rapid_slash_cast_fallback: float = 0.8  # 시전 애니메이션이 없을 때 서있는 시간
@export var rapid_slash_effect_offset: Vector2 = Vector2(60, 0)  # 이펙트가 나타나는 위치: x = 앞으로 떨어진 거리(px, 왼쪽을 볼 땐 자동 반전), y = 위(-)/아래(+)
@export var rapid_slash_effect_follow: bool = true   # true: 돌진하는 캐릭터를 따라다님 / false: 나타난 자리에 고정
@export var rapid_slash_spawn_count: int = 1      # 이펙트를 소환하는 횟수
@export var rapid_slash_spawn_delay: float = 0.0  # 시전 시작 후 첫 소환까지의 시간(초). 시전 모션에 맞추세요
@export var rapid_slash_spawn_interval: float = 0.1  # 소환 사이 간격(초) (spawn_count 가 2 이상일 때)
@export var rapid_slash_target_enemy: bool = false  # true: 범위 안에서 가장 가까운 적 위치에 소환 (오프셋은 그 적 기준) / false: 캐릭터 앞에 소환
@export var rapid_slash_range: float = 600.0      # target_enemy 일 때 적을 찾는 거리. 0이면 제한 없음
@export var rapid_slash_dash_distance: float = 400.0  # 시전하는 동안 앞으로 돌진하는 총 거리(px). 0이면 제자리에서 시전만 함
@export var rapid_slash_dash_delay: float = 0.0   # 시전 시작 후 돌진이 시작되기까지의 시간(초). 준비 동작이 있으면 그만큼 늦추세요
@export var rapid_slash_dash_duration: float = 0.0  # 돌진하는 시간(초). 0이면 애니메이션이 끝날 때까지 (딜레이 제외)
@export var rapid_slash_dash_decelerate: bool = true  # true: 처음엔 빠르고 점점 느려짐 (대시처럼) / false: 일정한 속도로 돌진
@export var rapid_slash_ignore_gravity: bool = true   # 돌진하는 동안 중력을 받지 않고 수평으로 날아감
@export var rapid_slash_invincible: bool = true       # 시전하는 동안 피해를 받지 않음
@export var rapid_slash_stop_gap: float = 80.0    # target_enemy 가 켜져 있을 때, 적과 이 거리(px)를 남기고 멈춤 (돌진 거리가 더 짧으면 그 거리까지만)
@export var rapid_slash_hit_reaction: Dictionary = {}  # 맞은 적에게 줄 반응. 예) {"launch": 150, "stun": 0.3} (비우면 없음. 적이 apply_hit_reaction 을 가져야 함)
@export var rapid_slash_sound: AudioStream
@export var rapid_slash_sound_volume_db: float = 0.0

# ---------- 방어 / 패링 (우클릭) ----------
@export var guard_move_speed_ratio: float = 0.3   # 방어하는 동안 이동 속도
@export var guard_damage_reduction: float = 0.7   # 방어 중 받는 피해 감소율 (0.7 = 70% 감소)
@export var parry_window: float = 0.2             # 방어를 누른 직후 이 시간(초) 안에 맞으면 패링 성공 (피해 0)
@export var parry_knockback_speed: float = 350.0  # 패링 성공 시 뒤로 밀려나는 속도
@export var parry_effect: PackedScene             # 패링 성공 이펙트 씬 (skill_effect.gd 를 붙인 씬)
@export var parry_sound: AudioStream
@export var parry_sound_volume_db: float = 0.0
@export var parry_hit_stop_time: float = 0.15  # 패링 성공 시 화면이 멈추는 시간(초). 0이면 끔 (0.1~0.3 추천)
signal parried
signal died      # 체력이 0이 되어 쓰러졌을 때 발생 (게임오버 화면 등을 연결할 자리)
signal attacked  # 기본 공격을 할 때마다 발생 (아이템의 "N번 공격마다" 조건용)
signal attack1_used  # 콤보 1타가 나갈 때 (타마다 서로 다른 신호. 연출, 소리, 카메라 등을 연결할 자리)
signal attack2_used  # 콤보 2타
signal attack3_used  # 콤보 3타
signal attack4_used  # 콤보 4타

# ---------- 효과음 (비워두면 소리 없음) ----------
@export var sfx_master_volume_db: float = 0.0     # 모든 효과음에 더해지는 전체 크기 (줄이려면 음수)
@export var sfx_bus: StringName = &"Master"
@export var dash_sound: AudioStream
@export var dash_sound_volume_db: float = 0.0
@export var attack_sound: AudioStream
@export var attack_sound_volume_db: float = 0.0
# 타별 기본공격 효과음. 비워둔 타는 위의 attack_sound 를 대신 재생
@export var attack1_sound: AudioStream
@export var attack1_sound_volume_db: float = 0.0
@export var attack2_sound: AudioStream
@export var attack2_sound_volume_db: float = 0.0
@export var attack3_sound: AudioStream
@export var attack3_sound_volume_db: float = 0.0
@export var attack4_sound: AudioStream
@export var attack4_sound_volume_db: float = 0.0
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
var _dash_invincible_left: float = 0.0  # 대시 무적이 남은 시간
var attack_cooldown_left: float = 0.0
var judgement_cooldown_left: float = 0.0
var judgement_end_cooldown_left: float = 0.0
var rapid_slash_cooldown_left: float = 0.0
var _rs_elapsed: float = 0.0
var _rs_spawned: int = 0
var _rs_dir: float = 1.0           # 돌진 방향
var _rs_dist: float = 0.0          # 이번에 돌진할 총 거리
var _rs_dash_len: float = 0.1      # 돌진하는 시간

var combo_index: int = 0                 # 다음에 나갈 평타 번호 (0 = 1타)
var _combo_time_left: float = 0.0        # 콤보가 이어질 수 있는 남은 시간
var _attack_queued: bool = false         # 공격 중에 눌러 둔 다음 타 입력
var guard_time: float = 0.0              # 방어를 시작한 뒤 지난 시간 (패링 판정용)
var stun_time_left: float = 0.0          # 기절(못 움직임) 남은 시간
var attack_elements: Array = []          # 아이템으로 부여된 공격 속성 목록 (ItemManager가 채움)
var item_damage_multiplier: float = 1.0  # 아이템으로 늘어난 공격력 배율
var item_speed_multiplier: float = 1.0   # 아이템으로 늘어난 이동속도 배율
var _hit_flash: HitFlash = null          # 피격 시 하얗게 번쩍이는 효과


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


# ---------- 피해 / 기절 / 사망 ----------
# 피해를 받음 (보스 공격 등에서 호출). 체력이 바뀌면 health_changed 시그널로 체력바가 갱신됨
# guard_ratio: 0 이상이면 방어 중일 때 받는 피해 비율을 이 값으로 정함 (보스의 강화 베기 등). -1이면 guard_damage_reduction 사용
func take_damage(amount: float, kind: StringName = &"normal", guard_ratio: float = -1.0) -> void:
	if state == State.DEAD:
		return
	if state == State.RAPID_SLASH and rapid_slash_invincible:
		return  # 래피드 슬래시 시전 중 무적
	if _dash_invincible_left > 0.0 and amount > 0.0:
		return  # 대시 무적 중에는 피해를 받지 않음
	if state != State.GUARD and _helper_block(amount):
		return  # 조력자(찐빵이)가 대신 막아줌: 피해 0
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
	if _dash_invincible_left > 0.0:
		return  # 대시 무적 중에는 띄우기/기절도 무시
	if Time.get_ticks_msec() < _block_react_until:
		return  # 조력자가 막아준 직후의 띄우기/기절도 무시
	if state == State.RAPID_SLASH and rapid_slash_invincible:
		return  # 무적 중에는 띄우기/기절도 무시
	var launch: float = float(reaction.get("launch", 0.0))
	var stun: float = float(reaction.get("stun", 0.0))
	if launch > 0.0:
		velocity.y = -launch
	if stun > 0.0:
		stun_time_left = maxf(stun_time_left, stun)
		state = State.NORMAL  # 하던 동작(공격, 스킬 등)이 끊김
		_reset_combo()  # 맞아서 끊기면 콤보도 처음부터


# 패링 성공: 피해를 막고 뒤로 밀려남
func _on_parry() -> void:
	_play_anim_restart(&"parry")  # parry 애니메이션이 있으면 재생 (없으면 무시)
	velocity.x = -_facing() * parry_knockback_speed
	_spawn_effect(parry_effect, 0.0, -1.0)  # 패링 이펙트 (피해 없는 순수 시각 효과)
	_play_sound(parry_sound, parry_sound_volume_db)
	if parry_hit_stop_time > 0.0:
		HitStop.freeze(get_tree(), parry_hit_stop_time)  # 패링 성공 타격감: 화면 잠깐 멈춤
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
	_dash_invincible_left = max(_dash_invincible_left - delta, 0.0)
	attack_cooldown_left = max(attack_cooldown_left - delta, 0.0)
	judgement_cooldown_left = max(judgement_cooldown_left - delta, 0.0)
	judgement_end_cooldown_left = max(judgement_end_cooldown_left - delta, 0.0)
	rapid_slash_cooldown_left = max(rapid_slash_cooldown_left - delta, 0.0)

	# 콤보 리셋: 한 타가 끝난 뒤 combo_reset_time 안에 다음 클릭이 없으면 1타로 되돌림
	if _combo_time_left > 0.0 and state != State.ATTACK:
		_combo_time_left -= delta
		if _combo_time_left <= 0.0:
			combo_index = 0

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
		State.RAPID_SLASH:
			_rapid_slash_state(delta)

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

	# 대시 (Shift) : 공중에서도 가능
	if Input.is_action_just_pressed("dash") and dash_cooldown_left <= 0.0:
		_start_dash(direction)
		return

	# 저지먼트 컷 (E) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("skill1") and judgement_cooldown_left <= 0.0:
		_start_judgement()
		return

	# 저지먼트 컷 엔드 (F) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("ultimate") and judgement_end_cooldown_left <= 0.0:
		_start_judgement_end()
		return

	# 래피드 슬래시 (R) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("skill2") and rapid_slash_cooldown_left <= 0.0:
		_start_rapid_slash()
		return

	# 기본공격 (클릭) : 땅 위에서
	if is_on_floor() and Input.is_action_just_pressed("attack") and attack_cooldown_left <= 0.0:
		_start_attack()
		return

	# 방어 (우클릭 누르고 있는 동안) : 땅/공중 모두 가능
	if Input.is_action_pressed("guard"):
		state = State.GUARD
		guard_time = 0.0
		_reset_combo_on_action()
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
	_dash_invincible_left = dash_invincible_time  # 대시 무적 시작
	_reset_combo_on_action()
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


# ---------- 기본공격 (콤보) ----------
func _start_attack() -> void:
	state = State.ATTACK
	_attack_queued = false
	var i: int = combo_index
	_face_mouse()  # 이어치는 도중에도 마우스가 있는 쪽(좌/우)으로 돌아서서 공격함
	var anim_name: StringName = _play_anim_restart(_combo_value(attack_animations, i, &"attack"), &"attack")
	state_time_left = _anim_length(anim_name, attack_fallback_duration)
	velocity.x = _facing() * float(_combo_value(attack_lunge_speeds, i, 0.0))  # 타마다 앞으로 살짝 나아감
	var scene: PackedScene = _attack_scene_for(i)
	_spawn_attack_effect(scene, _damage(float(_combo_value(attack_damages, i, 10.0))), _combo_value(attack_effect_offsets, i, Vector2(60, 0)))
	attacked.emit()
	match i:  # 타마다 서로 다른 신호
		0: attack1_used.emit()
		1: attack2_used.emit()
		2: attack3_used.emit()
		3: attack4_used.emit()
	_play_attack_sound(i)


func _attack_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	# 앞으로 나아간 속도가 줄어들다가, 공격 중에도 느리게 이동 가능 (바라보는 방향은 바뀌지 않음)
	var move_target: float = Input.get_axis("move_left", "move_right") * _current_speed() * attack_move_speed_ratio
	velocity.x = move_toward(velocity.x, move_target, attack_lunge_decel * delta)
	# 공격 중에 눌러 둔 클릭은 한 타가 끝나는 순간 바로 다음 타로 이어짐
	if Input.is_action_just_pressed("attack"):
		_attack_queued = true
	state_time_left -= delta
	if state_time_left <= 0.0:
		_finish_attack_hit()


# 한 타가 끝났을 때: 마지막 타면 후딜 후 1타로, 아니면 다음 타 준비 (눌러 둔 클릭이 있으면 바로 이어서 공격)
func _finish_attack_hit() -> void:
	state = State.NORMAL
	if combo_index >= _combo_length() - 1:
		combo_index = 0
		_combo_time_left = 0.0
		attack_cooldown_left = combo_end_cooldown
		_attack_queued = false
		return
	combo_index += 1
	_combo_time_left = combo_reset_time
	attack_cooldown_left = attack_cooldown
	if _attack_queued and is_on_floor():
		attack_cooldown_left = 0.0
		_start_attack()
	_attack_queued = false


# i번째 타(0부터)의 이펙트 씬: attackN_effect → attack_effects[i] → attack_effect 순서로 비어 있지 않은 것
func _attack_scene_for(i: int) -> PackedScene:
	var own: PackedScene = null
	match i:
		0: own = attack1_effect
		1: own = attack2_effect
		2: own = attack3_effect
		3: own = attack4_effect
	if own != null:
		return own
	if i < attack_effects.size() and attack_effects[i] != null:
		return attack_effects[i]
	return attack_effect


# i번째 타(0부터)의 효과음: attackN_sound 가 비어 있으면 attack_sound 를 재생
func _play_attack_sound(i: int) -> void:
	var stream: AudioStream = null
	var volume_db: float = 0.0
	match i:
		0:
			stream = attack1_sound
			volume_db = attack1_sound_volume_db
		1:
			stream = attack2_sound
			volume_db = attack2_sound_volume_db
		2:
			stream = attack3_sound
			volume_db = attack3_sound_volume_db
		3:
			stream = attack4_sound
			volume_db = attack4_sound_volume_db
	if stream == null:
		stream = attack_sound
		volume_db = attack_sound_volume_db
	_play_sound(stream, volume_db)


# 평타 이펙트: 저지먼트 컷처럼 별도 씬을 캐릭터 앞(offset)에 생성. attack_effect_follow 가 false 면 메인 씬에 고정
func _spawn_attack_effect(scene: PackedScene, damage: float, offset: Vector2) -> void:
	if scene == null:
		return  # 이펙트 씬이 아직 없으면 캐릭터 애니메이션만 재생
	var effect := scene.instantiate()
	if "damage" in effect:
		effect.damage = damage
	if "on_hit_status" in effect:
		effect.on_hit_status = attack_elements  # 아이템 속성 부여
	var local_offset := Vector2(offset.x * _facing(), offset.y)
	if attack_effect_follow:
		add_child(effect)
		if effect is Node2D:
			effect.position = local_offset
	else:
		get_parent().add_child(effect)
		if effect is Node2D:
			effect.global_position = global_position + local_offset
	if effect is Node2D:
		effect.scale.x *= _facing()  # 왼쪽을 볼 땐 좌우 반전


func _combo_length() -> int:
	return maxi(attack_damages.size(), 1)


# 타 번호에 맞는 배열 값 (배열이 모자라면 마지막 값, 비었으면 기본값)
func _combo_value(arr: Array, i: int, default_value: Variant) -> Variant:
	if arr.is_empty():
		return default_value
	return arr[mini(i, arr.size() - 1)]


func _reset_combo() -> void:
	combo_index = 0
	_combo_time_left = 0.0
	_attack_queued = false


func _reset_combo_on_action() -> void:
	if combo_reset_on_other_actions:
		_reset_combo()


# ---------- 저지먼트 컷 (E) ----------
# 시전 모션(애니메이션 "s1", 없으면 그냥 서있음) 동안 가만히 서고,
# 시전과 동시에 enemy 그룹의 적마다 저지먼트 컷 씬을 하나씩 생성
func _start_judgement() -> void:
	state = State.JUDGEMENT
	_reset_combo_on_action()
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"s1")
	state_time_left = _anim_length(anim_name, judgement_cast_fallback)
	_play_sound(judgement_sound, judgement_sound_volume_db)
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


# ---------- 저지먼트 컷 엔드 (F) ----------
# 가만히 서서 s3 애니메이션을 재생하고, 동시에 저지먼트 컷 엔드 씬을 생성
# (씬이 몇 프레임 뒤에 재생될지는 judgement_cut_end.gd 의 delay_frames 로 조절)
func _start_judgement_end() -> void:
	state = State.JUDGEMENT_END
	_reset_combo_on_action()
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"s3")
	state_time_left = _anim_length(anim_name, judgement_end_fallback)
	_play_sound(judgement_end_sound, judgement_end_sound_volume_db)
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


# ---------- 래피드 슬래시 (R) ----------
# 가만히 서서 시전 애니메이션을 재생하고, 설정한 횟수/간격으로 이펙트 씬을 소환
func _start_rapid_slash() -> void:
	state = State.RAPID_SLASH
	_reset_combo_on_action()
	_rs_elapsed = 0.0
	_rs_spawned = 0
	# 돌진 방향: 방향키를 누르고 있으면 그쪽, 아니면 바라보는 방향 (적 추적이 켜져 있으면 가까운 적 쪽)
	var in_dir: float = Input.get_axis("move_left", "move_right")
	_rs_dir = signf(in_dir) if in_dir != 0.0 else _facing()
	_rs_dist = rapid_slash_dash_distance
	var target: Node2D = _rapid_slash_find_target() if rapid_slash_target_enemy else null
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		if absf(dx) > 4.0:
			_rs_dir = signf(dx)  # 적 쪽으로
			_rs_dist = minf(rapid_slash_dash_distance, maxf(absf(dx) - rapid_slash_stop_gap, 0.0))
	sprite.flip_h = _rs_dir < 0.0
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(rapid_slash_animation)
	var last_spawn_time: float = rapid_slash_spawn_delay + maxi(rapid_slash_spawn_count - 1, 0) * rapid_slash_spawn_interval
	state_time_left = maxf(_anim_length(anim_name, rapid_slash_cast_fallback), last_spawn_time)
	_rs_dash_len = rapid_slash_dash_duration if rapid_slash_dash_duration > 0.0 else maxf(state_time_left - rapid_slash_dash_delay, 0.05)
	_play_sound(rapid_slash_sound, rapid_slash_sound_volume_db)


func _rapid_slash_state(delta: float) -> void:
	_rs_elapsed += delta
	# 돌진: dash_delay 이후 dash_len 동안 앞으로 이동 (총 이동 거리 = _rs_dist)
	var dash_t: float = _rs_elapsed - rapid_slash_dash_delay
	if _rs_dist > 0.0 and dash_t >= 0.0 and dash_t < _rs_dash_len:
		var speed_now: float
		if rapid_slash_dash_decelerate:
			speed_now = 2.0 * _rs_dist / _rs_dash_len * (1.0 - dash_t / _rs_dash_len)  # 선형으로 줄어들어 총 거리 = _rs_dist
		else:
			speed_now = _rs_dist / _rs_dash_len
		velocity.x = _rs_dir * speed_now
		if rapid_slash_ignore_gravity:
			velocity.y = 0.0
		elif not is_on_floor():
			velocity.y += gravity * delta
	else:
		velocity.x = 0.0
		if not is_on_floor():
			velocity.y += gravity * delta
	while _rs_spawned < rapid_slash_spawn_count and _rs_elapsed >= rapid_slash_spawn_delay + _rs_spawned * rapid_slash_spawn_interval:
		_rs_spawned += 1
		_spawn_rapid_slash_effect()
	state_time_left -= delta
	if state_time_left <= 0.0:
		rapid_slash_cooldown_left = rapid_slash_cooldown
		state = State.NORMAL


func _rapid_slash_find_target() -> Node2D:
	var best: Node2D = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node2D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var d: float = global_position.distance_to(enemy.global_position)
		if rapid_slash_range > 0.0 and d > rapid_slash_range:
			continue
		if d < best_d:
			best_d = d
			best = enemy
	return best


func _spawn_rapid_slash_effect() -> void:
	if rapid_slash_scene == null:
		return  # 씬이 아직 없으면 시전 모션만 재생
	var effect := rapid_slash_scene.instantiate()
	if "damage" in effect:
		effect.damage = _damage(rapid_slash_damage)  # 아이템 공격력 증가 반영
	if "on_hit_status" in effect:
		effect.on_hit_status = attack_elements  # 아이템 속성 부여
	if not rapid_slash_hit_reaction.is_empty() and "on_hit_reaction" in effect:
		effect.on_hit_reaction = rapid_slash_hit_reaction
	var local_offset := Vector2(rapid_slash_effect_offset.x * _facing(), rapid_slash_effect_offset.y)
	var anchor: Vector2 = global_position
	if rapid_slash_target_enemy:
		var target: Node2D = _rapid_slash_find_target()
		if target != null:
			anchor = target.global_position
	if rapid_slash_effect_follow and not rapid_slash_target_enemy:
		add_child(effect)
		if effect is Node2D:
			effect.position = local_offset
	else:
		get_parent().add_child(effect)
		if effect is Node2D:
			effect.global_position = anchor + local_offset
	if effect is Node2D:
		effect.scale.x *= _facing()  # 왼쪽을 볼 땐 좌우 반전


# ---------- 헬퍼 ----------
# 마우스가 캐릭터의 왼쪽/오른쪽 어느 쪽에 있는지에 따라 바라보는 방향을 정함
func _face_mouse() -> void:
	var dx: float = get_global_mouse_position().x - global_position.x
	if absf(dx) > 4.0:  # 마우스가 캐릭터 바로 위/아래일 때 떨림 방지
		sprite.flip_h = dx < 0.0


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
