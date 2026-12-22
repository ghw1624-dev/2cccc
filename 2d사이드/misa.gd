extends CharacterBody2D
# 미사 (Godot 4.x)
# 조작: Space 점프 / 마우스 왼쪽 기본공격 / E 스킬1 / R 스킬2 / F 궁극기(마우스 조준) / Shift 대시 / 마우스 오른쪽 방어
# 궁극기, 방어, 스킬2, 대시는 공중에서도 사용 가능
# 스택(최대 3): 스킬2 사용 / 패링 성공 / 일정 시간마다 획득
#   스킬1 쿨타임 중 스택 1개 소모 → 쿨타임 없이 재사용, 궁극기 쿨타임 중 스택 3개 소모 → 쿨타임 없이 재사용

enum State {
	NORMAL, DASH, GUARD,
	ATTACK, SKILL1, SKILL2,
	AIR_ATTACK, AIR_SKILL1,
	ULT_READY, ULT_FIRE,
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

# ---------- 기본공격 (마우스 왼쪽) : 땅에서는 가만히 서서 근접공격 ----------
@export var attack_effect: PackedScene
@export var attack_damage: float = 10.0
@export var attack_fallback_duration: float = 0.4
@export var attack_cooldown: float = 0.2

# ---------- 스킬1 (E) : 망치 회전 돌진 + 회오리바람 ----------
@export var skill1_effect: PackedScene
@export var skill1_damage: float = 20.0
@export var skill1_distance: float = 350.0
@export var skill1_fallback_duration: float = 0.7
@export var skill1_cooldown: float = 5.0

# ---------- 스킬2 (R) : 가만히 서서 체력/능력 회복 (공중에서도 사용 가능) ----------
@export var skill2_effect: PackedScene
@export var skill2_heal: float = 30.0
@export var skill2_fallback_duration: float = 1.0
@export var skill2_cooldown: float = 12.0
@export var buff_duration: float = 5.0
@export var buff_speed_multiplier: float = 1.3
@export var buff_damage_multiplier: float = 1.3

# ---------- 공중 공격 : 점프 중 기본공격 → 빠르게 내려오며 공격 ----------
@export var air_attack_effect: PackedScene        # 비워두면 attack_effect를 사용
@export var air_attack_damage: float = 12.0
@export var air_attack_fall_speed: float = 900.0  # 내려오는 속도(px/s)
@export var air_attack_drift: float = 120.0       # 내려오며 앞으로 밀리는 속도

# ---------- 공중 스킬1 : 점프 중 E → 회전 공격하며 앞으로 빠르게 이동, 내려옴 ----------
@export var air_skill1_effect: PackedScene        # 비워두면 skill1_effect를 사용
@export var air_skill1_damage: float = 25.0
@export var air_skill1_speed: float = 700.0       # 앞으로 이동하는 속도
@export var air_skill1_fall_speed: float = 700.0  # 내려오는 속도
@export var air_max_time: float = 1.5             # 착지 못해도 이 시간이 지나면 종료(안전장치)

# ---------- 궁극기 (F) : 마우스 쪽을 보며 뒤로 도약 → 준비모션 → 0.5초 뒤 마우스 방향으로 투사체 발사 + 반동 ----------
@export var ultimate_projectile: PackedScene      # projectile.gd를 붙인 투사체 씬
@export var ultimate_ready_effect: PackedScene    # 준비모션 동안 캐릭터를 따라다니는 파티클 (ultimate_effect.gd) - 선택
@export var ready_effect_fit_time: bool = false   # true면 준비 이펙트 애니메이션이 준비 시간(ult_ready_time)에 딱 끝나도록 재생 속도를 조절
@export var fire_effect_follow_aim: bool = true   # true면 발사 이펙트를 조준 방향으로 회전 (그림은 오른쪽을 향하게 그려주세요)
@export var ultimate_fire_effect: PackedScene     # 발사 순간 터지는 파티클 (ultimate_effect.gd) - 선택
@export var ultimate_damage: float = 50.0
@export var ultimate_cooldown: float = 20.0
@export var ult_back_speed: float = 350.0         # 뒤로 도약하는 속도
@export var ult_back_hop: float = 280.0           # 도약할 때 위로 뜨는 속도
@export var ult_ready_time: float = 0.5           # 준비모션 시간(초). 이 시간 뒤에 발사
@export var ult_recoil_speed: float = 900.0       # 발사 반동으로 날아가는 속도
@export var ult_recoil_lift: float = 150.0        # 반동으로 살짝 뜨는 정도
@export var ult_recoil_decel: float = 1800.0      # 반동 감속량
@export var ult_fire_fallback_duration: float = 0.6
@export var recoil_backward: bool = true          # true: 조준 방향의 반대쪽으로 반동 / false: 조준 방향으로
@export var projectile_offset: Vector2 = Vector2(50, -30)  # 오른쪽을 볼 때 투사체가 나오는 위치
@export var ult_dim_enabled: bool = true          # 궁극기 연출: 뒤로 물러날 때 배경이 어두워지고, 투사체를 쏠 때 밝아짐
@export var ult_dim_time: float = 0.5             # 어두워지는 데 걸리는 시간(초). 준비 시간(ult_ready_time)과 같게 하면 발사 순간에 딱 어두워짐
@export var ult_restore_time: float = 0.3         # 발사할 때 원래대로 밝아지는 시간(초)
@export var ult_zoom_enabled: bool = true         # 궁극기 연출: 뒤로 물러날 때 카메라가 줌인, 발사할 때 줌아웃 후 서서히 원래 줌으로 복귀
@export var ult_zoom_in_ratio: float = 1.25       # 줌인 배율 (평소 줌의 몇 배로 확대할지)
@export var ult_zoom_in_time: float = 0.5         # 줌인에 걸리는 시간(초)
@export var ult_zoom_out_ratio: float = 0.92      # 발사 순간 줌아웃 배율 (1보다 작으면 평소보다 넓게 비춤. 1이면 평소 줌까지만)
@export var ult_zoom_out_time: float = 0.12       # 줌아웃에 걸리는 시간(초). 짧을수록 확 빠져나가는 느낌
@export var ult_zoom_return_time: float = 1.0     # 줌아웃 뒤 서서히 원래 줌으로 돌아오는 시간(초)

# ---------- 효과음 (비워두면 소리 없음). 소리마다 크기(dB)를 따로 조절할 수 있어요 ----------
@export var sfx_master_volume_db: float = 0.0     # 모든 효과음에 더해지는 전체 크기 (줄이려면 음수)
@export var sfx_bus: StringName = &"Master"       # 효과음이 나가는 오디오 버스 (나중에 볼륨 설정 메뉴를 만들 때 사용)
@export var dash_sound: AudioStream               # 대쉬
@export var dash_sound_volume_db: float = 0.0
@export var attack_sound: AudioStream             # 기본공격 (땅)
@export var attack_sound_volume_db: float = 0.0
@export var air_attack_sound: AudioStream         # 공중 기본공격 (비워두면 attack_sound 사용)
@export var air_attack_sound_volume_db: float = 0.0
@export var skill1_sound: AudioStream             # 스킬1 (땅)
@export var skill1_sound_volume_db: float = 0.0
@export var air_skill1_sound: AudioStream         # 공중 스킬1 (비워두면 skill1_sound 사용)
@export var air_skill1_sound_volume_db: float = 0.0
@export var skill2_sound: AudioStream             # 스킬2
@export var skill2_sound_volume_db: float = 0.0
@export var ultimate_ready_sound: AudioStream     # 궁극기 준비 동작
@export var ultimate_ready_sound_volume_db: float = 0.0
@export var ultimate_fire_sound: AudioStream      # 궁극기 발사
@export var ultimate_fire_sound_volume_db: float = 0.0
@export var guard_sound: AudioStream              # 방어 시작
@export var guard_sound_volume_db: float = 0.0

# ---------- 피격 (피해를 받을 때) : 효과음 + 화면 흔들림 + 게임패드 진동 ----------
@export var damage_number_offset: Vector2 = Vector2(0, -90)  # 피해 숫자가 뜨는 위치 (캐릭터 위치 기준)
@export var stun_animation: StringName = &"hurt"  # 기절해서 못 움직일 때 재생 (없으면 무시)
@export var death_sound: AudioStream               # 체력이 0이 될 때 효과음 (wav / ogg / mp3)
@export var death_sound_volume_db: float = 0.0     # 효과음 크기
@export var death_animation: StringName = &"die"   # 쓰러지는 애니메이션 (없으면 바로 사라지기 시작함)
@export var death_fade_time: float = 0.6           # 서서히 사라지는 데 걸리는 시간(초)
@export var hit_flash_duration: float = 0.12        # 피해를 받을 때 하얗게 번쩍이는 시간(초)
@export var hit_sound: AudioStream                 # 피해를 받을 때 효과음 (wav / ogg / mp3)
@export var hit_sound_volume_db: float = 0.0       # 효과음 크기 (0이 기본, 작게 하려면 음수)
@export var hit_shake_strength: float = 8.0        # 화면 흔들림 세기(px). 0이면 끔
@export var hit_shake_duration: float = 0.25       # 화면 흔들림 시간(초)
@export var hit_vibration_enabled: bool = true     # 게임패드 진동 사용
@export var hit_vibration_weak: float = 0.5        # 약한 모터 세기 (0~1)
@export var hit_vibration_strong: float = 0.8      # 강한 모터 세기 (0~1)
@export var hit_vibration_duration: float = 0.25   # 진동 시간(초)

# ---------- 방어 / 패링 (우클릭) ----------
@export var attack_move_speed_ratio: float = 0.3  # 땅에서 기본공격하는 동안 이동 속도 (1 = 평소와 같음, 0 = 못 움직임)
@export var guard_move_speed_ratio: float = 0.3   # 방어하는 동안 이동 속도
@export var guard_damage_reduction: float = 0.7   # 방어 중 받는 피해 감소율 (0.7 = 70% 감소)
@export var parry_window: float = 0.2             # 방어를 누른 직후 이 시간(초) 안에 맞으면 패링 성공 (피해 0, 스택 획득)
@export var parry_knockback_speed: float = 350.0  # 패링 성공 시 뒤로 밀려나는 속도 (밀리는 거리는 이 값과 Friction으로 결정됨)
@export var parry_effect: PackedScene            # 패링 성공 이펙트 씬 (직접 그린 애니메이션, skill_effect.gd 를 붙인 씬)
@export var parry_sound: AudioStream             # 패링 성공 효과음 (wav / ogg / mp3)
@export var parry_sound_volume_db: float = 0.0   # 효과음 크기 (0이 기본, 작게 하려면 음수)
@export var parry_hit_stop_time: float = 0.15  # 패링 성공 시 화면이 멈추는 시간(초). 0이면 끔 (0.1~0.3 추천)
signal parried
signal died  # 체력이 0이 되어 쓰러졌을 때 발생 (게임오버 화면 등을 연결할 자리)
signal attacked  # 기본 공격을 할 때마다 발생 (아이템의 "N번 공격마다" 조건용)
signal dim_background(duration: float)     # 배경을 서서히 어둡게 해 달라는 신호 (stage_dimmer.gd 가 받음). duration = 어두워지는 데 걸리는 시간(초)
signal restore_background(duration: float) # 배경을 원래대로 돌려 달라는 신호. duration = 밝아지는 데 걸리는 시간(초)

# ---------- 스택 : 스킬2 사용 / 패링 성공 / 일정 시간마다 쌓임 (최대 3) ----------
@export var max_stacks: int = 3
@export var stack_gain_interval: float = 40.0     # 이 시간(초)마다 스택 1개 자동 획득
@export var skill2_stack_gain: int = 1            # 스킬2 사용 시 얻는 스택
@export var parry_stack_gain: int = 1             # 패링 성공 시 얻는 스택 (패링 구현 후 on_parry_success() 호출)
@export var skill1_recast_cost: int = 1           # 스킬1 쿨타임 중 스택을 이만큼 소모하면 쿨타임 없이 재사용
@export var ultimate_recast_cost: int = 3         # 궁극기 쿨타임 중 스택을 이만큼 소모하면 쿨타임 없이 재사용
@export var stack_hide_after_anim: bool = true    # true면 스택이 바뀔 때마다 잠깐 보였다가 숨김. false면 스택이 있는 동안 계속 보임
@export var stack_show_time: float = 2.0          # 스택이 바뀐 뒤 표시를 유지하는 시간(초). 0이면 애니메이션이 한 번 끝나면 바로 숨김. 늘든 줄든 바뀔 때마다 다시 이 시간만큼 보임
@export var stack_anim_prefix: StringName = &"stack"  # 스택 애니메이션 이름 앞부분 (stack1, stack2, stack3)
signal stacks_changed(current: int, maximum: int)

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var stack_sprite: AnimatedSprite2D = get_node_or_null("StackEffect") as AnimatedSprite2D  # 스택 표시용 (선택)

var state: State = State.NORMAL
var health: float = 0.0
var state_time_left: float = 0.0
var skill_dir: float = 1.0
var skill1_speed: float = 0.0
var buff_time_left: float = 0.0
var _active_effect: Node = null

var dash_time_left: float = 0.0
var dash_dir: float = 1.0
var dash_cooldown_left: float = 0.0
var _dash_invincible_left: float = 0.0  # 대시 무적이 남은 시간
var attack_cooldown_left: float = 0.0
var skill1_cooldown_left: float = 0.0
var skill2_cooldown_left: float = 0.0
var ultimate_cooldown_left: float = 0.0

var stacks: int = 0
var stack_timer: float = 0.0
var stun_time_left: float = 0.0        # 기절(못 움직임) 남은 시간
var attack_elements: Array = []        # 아이템으로 부여된 공격 속성 목록 (ItemManager가 채움)
var item_damage_multiplier: float = 1.0  # 아이템으로 늘어난 공격력 배율
var _hit_flash: HitFlash = null          # 피격 시 하얗게 번쩍이는 효과
var item_speed_multiplier: float = 1.0   # 아이템으로 늘어난 이동속도 배율
var guard_time: float = 0.0  # 방어를 시작한 뒤 지난 시간 (패링 판정용)
var _skill1_free_cast: bool = false  # 스택으로 쿨타임 없이 쓴 스킬1인지
var _ult_free_cast: bool = false     # 스택으로 쿨타임 없이 쓴 궁극기인지
var _bg_dimmed: bool = false         # 궁극기 연출로 배경을 어둡게 한 상태인지
var _zoomed_in: bool = false         # 궁극기 연출로 카메라를 줌인한 상태인지
var _stack_show_left: float = 0.0    # 스택 표시를 숨기기까지 남은 시간


func _ready() -> void:
	_ensure_key("jump", KEY_SPACE)
	_bind_key("dash", KEY_SHIFT)
	_bind_key("skill1", KEY_E)
	_bind_key("skill2", KEY_R)
	_bind_key("ultimate", KEY_F)
	_bind_mouse("guard", MOUSE_BUTTON_RIGHT)
	_bind_mouse("attack", MOUSE_BUTTON_LEFT)
	add_to_group("player")  # 보스가 이 그룹을 감지합니다
	if stack_sprite:
		stack_sprite.animation_finished.connect(_on_stack_anim_finished)
	_update_stack_visual(false)  # 시작할 때는 스택이 0이라 표시를 숨김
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


# ---------- 스택 ----------
func add_stack(amount: int = 1) -> void:
	_set_stacks(stacks + amount)


# 패링이 구현되면 패링 성공 시점에 이 함수를 호출하세요.
func on_parry_success() -> void:
	add_stack(parry_stack_gain)


func _spend_stacks(amount: int) -> void:
	_set_stacks(stacks - amount)


func _set_stacks(value: int) -> void:
	var new_value: int = clampi(value, 0, max_stacks)
	if new_value == stacks:
		return
	stacks = new_value
	if stacks >= max_stacks:
		stack_timer = 0.0  # 가득 차 있는 동안은 시간을 누적하지 않음
	_update_stack_visual()
	stacks_changed.emit(stacks, max_stacks)


# 스택이 바뀔 때마다(늘 때도, 줄 때도) 스택 수에 맞는 애니메이션(stack1/2/3)을 StackEffect 노드에서 다시 재생해서 보여줌
# 스택이 0이 되면: stack0 애니메이션이 있으면 그걸 보여주고(사라지는 연출), 없으면 바로 숨김
func _update_stack_visual(from_change: bool = true) -> void:
	if stack_sprite == null:
		return
	var anim_name := StringName("%s%d" % [stack_anim_prefix, stacks])
	var has_anim: bool = stack_sprite.sprite_frames != null and stack_sprite.sprite_frames.has_animation(anim_name)
	if stacks <= 0 and not (from_change and has_anim):
		_hide_stack_visual()
		return
	if not has_anim:
		push_warning("스택 애니메이션 '%s'을(를) 찾을 수 없어요. StackEffect의 SpriteFrames 이름을 확인하세요." % anim_name)
		return
	if stack_hide_after_anim and stack_show_time <= 0.0:
		# 애니메이션을 한 번 재생하고 끝나면 숨기기 위해 반복을 꺼서 animation_finished가 발생하게 함
		stack_sprite.sprite_frames.set_animation_loop(anim_name, false)
	stack_sprite.visible = true
	stack_sprite.stop()
	stack_sprite.play(anim_name)  # 같은 스택 수로 다시 바뀌어도 처음부터 다시 재생
	_stack_show_left = stack_show_time if (stack_hide_after_anim and stack_show_time > 0.0) else 0.0


func _hide_stack_visual() -> void:
	_stack_show_left = 0.0
	stack_sprite.stop()
	stack_sprite.visible = false


# 스택 표시를 stack_show_time 동안 보여준 뒤 숨김
func _tick_stack_visual(delta: float) -> void:
	if _stack_show_left <= 0.0:
		return
	_stack_show_left -= delta
	if _stack_show_left <= 0.0 and stack_sprite != null:
		stack_sprite.visible = false


# 스택 애니메이션이 한 번 다 재생되면 숨김 (stack_show_time 이 0일 때만. 바뀔 때마다 _update_stack_visual()이 다시 보여줌)
func _on_stack_anim_finished() -> void:
	if stack_hide_after_anim and stack_show_time <= 0.0:
		stack_sprite.visible = false


func _can_use_skill1() -> bool:
	return skill1_cooldown_left <= 0.0 or stacks >= skill1_recast_cost


func _can_use_ultimate() -> bool:
	return ultimate_cooldown_left <= 0.0 or stacks >= ultimate_recast_cost


# 스킬1 시전 시작: 쿨타임 중이면 스택을 소모해서 쿨타임 없이 재사용
func _begin_skill1_cast() -> void:
	_skill1_free_cast = skill1_cooldown_left > 0.0
	if _skill1_free_cast:
		_spend_stacks(skill1_recast_cost)


# 궁극기 시전 시작: 쿨타임 중이면 스택을 소모해서 쿨타임 없이 재사용
func _begin_ultimate_cast() -> void:
	_ult_free_cast = ultimate_cooldown_left > 0.0
	if _ult_free_cast:
		_spend_stacks(ultimate_recast_cost)


# 배경이 어두워진 상태면 ult_restore_time 안에 원래대로 돌리라는 신호를 보냄 (궁극기가 끊기거나 쓰러졌을 때도 호출)
func _restore_bg() -> void:
	if _bg_dimmed:
		_bg_dimmed = false
		restore_background.emit(ult_restore_time)


# 궁극기 연출 카메라: 줌인 / 발사 순간 줌아웃 후 복귀 / 끊겼을 때 원래 줌으로 복귀
func _ult_zoom_in() -> void:
	var cam := get_viewport().get_camera_2d()
	if ult_zoom_enabled and cam != null and cam.has_method("zoom_to"):
		_zoomed_in = true
		cam.zoom_to(ult_zoom_in_ratio, ult_zoom_in_time)


func _ult_zoom_fire() -> void:
	if not _zoomed_in:
		return
	_zoomed_in = false
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method("zoom_out_and_return"):
		cam.zoom_out_and_return(ult_zoom_out_ratio, ult_zoom_out_time, ult_zoom_return_time)


func _ult_zoom_cancel() -> void:
	if not _zoomed_in:
		return
	_zoomed_in = false
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method("zoom_reset"):
		cam.zoom_reset(ult_zoom_return_time)


# 피해를 받았을 때: 효과음 + 화면 흔들림 + 게임패드 진동
func _on_hurt() -> void:
	if _hit_flash != null:
		_hit_flash.flash(hit_flash_duration)  # 잠깐 하얗게 번쩍임
	_play_sound(hit_sound, hit_sound_volume_db)
	if hit_shake_strength > 0.0:
		var cam := get_viewport().get_camera_2d()
		if cam != null and cam.has_method("shake"):
			cam.shake(hit_shake_strength, hit_shake_duration)
	if hit_vibration_enabled:
		for device in Input.get_connected_joypads():
			Input.start_joy_vibration(device, hit_vibration_weak, hit_vibration_strong, hit_vibration_duration)


# 효과음 재생. 연속으로 울려도 끊기지 않도록 매번 새 플레이어를 만들고, 끝나면 정리함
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


# 패링 효과음 재생. 연속으로 패링해도 소리가 끊기지 않도록 매번 새 플레이어를 만들고, 끝나면 정리함
func _play_parry_sound() -> void:
	if parry_sound == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = parry_sound
	player.volume_db = parry_sound_volume_db
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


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


# ---------- 사망 ----------
# 체력이 0이 되면: 효과음 재생 → (die 애니메이션이 있으면 재생) → 서서히 사라지고 제거
func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	velocity.x = 0.0
	_clear_effect()
	_restore_bg()
	_ult_zoom_cancel()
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


# 보스 공격에 맞았을 때의 반응: launch = 위로 뜨는 속도, stun = 못 움직이는 시간(초). 방어 중이면 막아냄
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
		state = State.NORMAL  # 하던 동작(공격, 스킬 등)이 끊김
		_clear_effect()
		_restore_bg()  # 궁극기 준비 중에 끊겼으면 배경도 복구
		_ult_zoom_cancel()  # 카메라 줌도 복구


# 체력 회복 (아이템 등에서 호출). 체력바가 같이 갱신되고 초록색 +숫자가 뜸
func heal(amount: float) -> void:
	health = clamp(health + amount, 0.0, max_health)
	health_changed.emit(health, max_health)
	_show_damage_number(amount, &"heal")


# 피해 숫자 표시 (DamageNumbers 오토로드가 없으면 건너뜀)
func _show_damage_number(amount: float, kind: StringName) -> void:
	var dn := get_node_or_null("/root/DamageNumbers")
	if dn != null:
		dn.spawn(amount, global_position + damage_number_offset, kind)


# 패링 성공: 피해를 막고 스택을 얻음
func _on_parry() -> void:
	_play_anim_restart(&"parry")  # parry 애니메이션이 있으면 재생 (없으면 무시)
	velocity.x = -_facing() * parry_knockback_speed  # 반동: 바라보는 방향의 반대쪽으로 살짝 밀려남
	_spawn_effect(parry_effect, 0.0, -1.0)  # 패링 이펙트 (피해 없는 순수 시각 효과)
	_play_sound(parry_sound, parry_sound_volume_db)
	on_parry_success()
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


# 피해를 받음 (보스 공격 등에서 호출). 체력이 바뀌면 health_changed 시그널로 체력바가 갱신됨
# guard_ratio: 0 이상이면 방어 중일 때 받는 피해 비율을 이 값으로 정함 (보스의 강화 베기가 0.25 를 보냄). -1이면 guard_damage_reduction 사용
func take_damage(amount: float, kind: StringName = &"normal", guard_ratio: float = -1.0) -> void:
	if state == State.DEAD:
		return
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
		_die.call_deferred()  # 체력 0: 이번 피격 연출(숫자, 효과음, 번쩍임)이 끝난 뒤 사망 처리
	if amount > 0.0:
		_show_damage_number(amount, &"player" if kind == &"normal" else kind)
		_on_hurt()  # 실제로 피해를 받았을 때만 (패링으로 완전히 막은 경우는 제외)


func _physics_process(delta: float) -> void:
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)
	_dash_invincible_left = max(_dash_invincible_left - delta, 0.0)
	attack_cooldown_left = max(attack_cooldown_left - delta, 0.0)
	skill1_cooldown_left = max(skill1_cooldown_left - delta, 0.0)
	skill2_cooldown_left = max(skill2_cooldown_left - delta, 0.0)
	ultimate_cooldown_left = max(ultimate_cooldown_left - delta, 0.0)
	buff_time_left = max(buff_time_left - delta, 0.0)
	_tick_stack_visual(delta)

	# 일정 시간(기본 40초)마다 스택 1개 자동 획득
	if stacks < max_stacks:
		stack_timer += delta
		if stack_timer >= stack_gain_interval:
			stack_timer = 0.0
			add_stack(1)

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
		State.SKILL1:
			_skill1_state(delta)
		State.SKILL2:
			_skill2_state(delta)
		State.AIR_ATTACK:
			_air_attack_state(delta)
		State.AIR_SKILL1:
			_air_skill1_state(delta)
		State.ULT_READY:
			_ult_ready_state(delta)
		State.ULT_FIRE:
			_ult_fire_state(delta)

	move_and_slide()


# ---------- 일반 상태 (이동/점프) ----------
func _normal_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta

	# 점프 (Space)
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# 좌우 이동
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

	# 궁극기 (F) : 땅/공중 모두 가능
	if Input.is_action_just_pressed("ultimate") and _can_use_ultimate():
		_start_ultimate()
		return

	# 스킬2 (R) : 땅/공중 모두 가능
	if Input.is_action_just_pressed("skill2") and skill2_cooldown_left <= 0.0:
		_start_skill2()
		return

	if is_on_floor():
		# 땅: 스킬1(E) / 기본공격(클릭)
		if Input.is_action_just_pressed("skill1") and _can_use_skill1():
			_start_skill1(direction)
			return
		if Input.is_action_just_pressed("attack") and attack_cooldown_left <= 0.0:
			_start_attack()
			return
	else:
		# 공중: 스킬1(E) / 기본공격(클릭)
		if Input.is_action_just_pressed("skill1") and _can_use_skill1():
			_start_air_skill1(direction)
			return
		if Input.is_action_just_pressed("attack") and attack_cooldown_left <= 0.0:
			_start_air_attack()
			return

	# 방어 (우클릭 누르고 있는 동안) : 땅/공중 모두 가능
	if Input.is_action_pressed("guard"):
		state = State.GUARD
		guard_time = 0.0
		_play_sound(guard_sound, guard_sound_volume_db)
		if is_on_floor():
			velocity.x = 0.0
		_play_anim("guard")
		return

	# 애니메이션 선택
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


# ---------- 방어 (땅/공중) ----------
func _guard_state(delta: float) -> void:
	guard_time += delta
	if not is_on_floor():
		velocity.y += gravity * delta
	# 방어 중에도 느리게 이동 가능. 패링으로 밀려난 속도는 서서히 줄어들며 이어짐
	var guard_target: float = Input.get_axis("move_left", "move_right") * _current_speed() * guard_move_speed_ratio
	velocity.x = move_toward(velocity.x, guard_target, friction * delta)
	if not Input.is_action_pressed("guard"):
		state = State.NORMAL


# ---------- 기본공격 (땅) ----------
func _start_attack() -> void:
	_face_mouse()  # 기본공격은 마우스가 있는 쪽(좌/우)을 보고 나감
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


# ---------- 스킬1 (땅): 회전 돌진 + 회오리바람 ----------
func _start_skill1(input_dir: float) -> void:
	skill_dir = sign(input_dir) if input_dir != 0.0 else _facing()
	sprite.flip_h = skill_dir < 0
	_begin_skill1_cast()
	state = State.SKILL1
	var anim_name: StringName = _play_anim_restart(&"skill1")
	state_time_left = _anim_length(anim_name, skill1_fallback_duration)
	skill1_speed = skill1_distance / state_time_left
	_spawn_effect(skill1_effect, _damage(skill1_damage), state_time_left)
	_play_sound(skill1_sound, skill1_sound_volume_db)


func _skill1_state(delta: float) -> void:
	velocity.x = skill_dir * skill1_speed
	velocity.y = 0.0
	state_time_left -= delta
	if state_time_left <= 0.0:
		velocity.x = 0.0
		if not _skill1_free_cast:  # 스택으로 재사용한 경우엔 쿨타임을 새로 돌리지 않음
			skill1_cooldown_left = skill1_cooldown
		state = State.NORMAL


# ---------- 스킬2: 체력/능력 회복 (땅/공중) ----------
func _start_skill2() -> void:
	state = State.SKILL2
	velocity.x = 0.0
	var anim_name: StringName = _play_anim_restart(&"skill2")
	state_time_left = _anim_length(anim_name, skill2_fallback_duration)
	_spawn_effect(skill2_effect, 0.0, -1.0)
	_play_sound(skill2_sound, skill2_sound_volume_db)
	health = min(health + skill2_heal, max_health)
	health_changed.emit(health, max_health)
	buff_time_left = buff_duration
	add_stack(skill2_stack_gain)  # 스킬2 사용 시 스택 획득


func _skill2_state(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = 0.0
	state_time_left -= delta
	if state_time_left <= 0.0:
		skill2_cooldown_left = skill2_cooldown
		state = State.NORMAL


# ---------- 공중 기본공격: 빠르게 내려오며 공격 ----------
func _start_air_attack() -> void:
	_face_mouse()  # 공중 기본공격도 마우스가 있는 쪽을 봄
	state = State.AIR_ATTACK
	state_time_left = air_max_time
	skill_dir = _facing()
	velocity.x = skill_dir * air_attack_drift
	velocity.y = max(velocity.y, air_attack_fall_speed)
	_play_anim_restart(&"air_attack", &"attack")
	if air_attack_sound != null:
		_play_sound(air_attack_sound, air_attack_sound_volume_db)
	else:
		_play_sound(attack_sound, attack_sound_volume_db)
	var scene: PackedScene = air_attack_effect if air_attack_effect != null else attack_effect
	_active_effect = _spawn_effect(scene, _damage(air_attack_damage), -1.0)
	attacked.emit()


func _air_attack_state(delta: float) -> void:
	velocity.x = skill_dir * air_attack_drift
	velocity.y = air_attack_fall_speed
	state_time_left -= delta
	if is_on_floor() or state_time_left <= 0.0:
		_clear_effect()
		velocity.x = 0.0
		attack_cooldown_left = attack_cooldown
		state = State.NORMAL


# ---------- 공중 스킬1: 회전 공격하며 앞으로 빠르게 이동, 내려옴 ----------
func _start_air_skill1(input_dir: float) -> void:
	skill_dir = sign(input_dir) if input_dir != 0.0 else _facing()
	sprite.flip_h = skill_dir < 0
	_begin_skill1_cast()
	state = State.AIR_SKILL1
	state_time_left = air_max_time
	velocity = Vector2(skill_dir * air_skill1_speed, air_skill1_fall_speed)
	_play_anim_restart(&"air_skill1", &"skill1")
	if air_skill1_sound != null:
		_play_sound(air_skill1_sound, air_skill1_sound_volume_db)
	else:
		_play_sound(skill1_sound, skill1_sound_volume_db)
	var scene: PackedScene = air_skill1_effect if air_skill1_effect != null else skill1_effect
	# 착지하면 _clear_effect()로 바로 제거되므로 lifetime은 안전장치 시간으로 지정
	_active_effect = _spawn_effect(scene, _damage(air_skill1_damage), air_max_time)


func _air_skill1_state(delta: float) -> void:
	velocity.x = skill_dir * air_skill1_speed
	velocity.y = air_skill1_fall_speed
	state_time_left -= delta
	if is_on_floor() or state_time_left <= 0.0:
		_clear_effect()
		velocity.x = 0.0
		if not _skill1_free_cast:  # 스택으로 재사용한 경우엔 쿨타임을 새로 돌리지 않음
			skill1_cooldown_left = skill1_cooldown
		state = State.NORMAL


# ---------- 궁극기: 마우스 쪽을 보며 뒤로 도약 → 준비모션 → 마우스 방향으로 발사 + 반동 ----------
func _start_ultimate() -> void:
	_begin_ultimate_cast()
	_face_mouse()  # 마우스 쪽을 바라봄
	state = State.ULT_READY
	state_time_left = ult_ready_time
	velocity.x = -_facing() * ult_back_speed  # 마우스(바라보는 방향)의 반대로 도약
	velocity.y = -ult_back_hop
	_play_anim_restart(&"ultimate_ready")
	_spawn_ult_ready_effect()
	_play_sound(ultimate_ready_sound, ultimate_ready_sound_volume_db)
	if ult_dim_enabled:
		_bg_dimmed = true
		dim_background.emit(ult_dim_time)
	_ult_zoom_in()


func _ult_ready_state(delta: float) -> void:
	_face_mouse()  # 준비하는 동안에도 계속 마우스 쪽을 바라봄
	velocity.y += gravity * delta
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0, friction * delta)
	state_time_left -= delta
	if state_time_left <= 0.0:
		_start_ult_fire()


func _start_ult_fire() -> void:
	state = State.ULT_FIRE
	_restore_bg()  # 발사하는 순간 밝아짐
	_ult_zoom_fire()  # 발사하는 순간 줌아웃 → 서서히 원래 줌으로
	_face_mouse()
	var anim_name: StringName = _play_anim_restart(&"ultimate_fire")
	state_time_left = _anim_length(anim_name, ult_fire_fallback_duration)

	var muzzle: Vector2 = _muzzle_position()
	var aim: Vector2 = _aim_direction(muzzle)  # 발사 위치에서 마우스까지의 방향

	# 반동: 조준 방향의 반대쪽(또는 같은 쪽)으로 날아감
	var recoil_dir: Vector2 = -aim if recoil_backward else aim
	velocity = recoil_dir * ult_recoil_speed
	velocity.y -= ult_recoil_lift

	_fire_projectile(muzzle, aim)
	_spawn_ult_fire_effect(muzzle, aim)
	_play_sound(ultimate_fire_sound, ultimate_fire_sound_volume_db)


func _ult_fire_state(delta: float) -> void:
	velocity.y += gravity * delta
	velocity.x = move_toward(velocity.x, 0, ult_recoil_decel * delta)
	state_time_left -= delta
	if state_time_left <= 0.0:
		if not _ult_free_cast:  # 스택으로 재사용한 경우엔 쿨타임을 새로 돌리지 않음
			ultimate_cooldown_left = ultimate_cooldown
		state = State.NORMAL


# 투사체는 캐릭터의 자식이 아니라 부모(메인 씬)에 생성해서, 캐릭터가 날아가도 따라가지 않게 함
func _fire_projectile(muzzle: Vector2, aim: Vector2) -> void:
	if ultimate_projectile == null:
		return  # 투사체 씬이 아직 없으면 애니메이션과 반동만 실행
	var proj := ultimate_projectile.instantiate()
	if "damage" in proj:
		proj.damage = _damage(ultimate_damage)
	if "direction" in proj:
		proj.direction = aim
	if "on_hit_status" in proj:
		proj.on_hit_status = attack_elements
	get_parent().add_child(proj)
	if proj is Node2D:
		proj.global_position = muzzle


# 준비모션 파티클: 캐릭터를 따라다님 (style 0 = CHARGE)
func _spawn_ult_ready_effect() -> void:
	if ultimate_ready_effect == null:
		return
	var e := ultimate_ready_effect.instantiate()
	if "style" in e:
		e.style = 0
	if "duration" in e:
		e.duration = ult_ready_time
	if ready_effect_fit_time and "fit_duration" in e:
		e.fit_duration = ult_ready_time
	add_child(e)
	if e is Node2D:
		e.scale.x *= _facing()  # 직접 그린 이펙트가 바라보는 방향에 맞게 뒤집힘


# 발사 순간 파티클: 발사 위치에 생성, 캐릭터를 따라가지 않음 (style 1 = BURST)
func _spawn_ult_fire_effect(pos: Vector2, aim: Vector2) -> void:
	if ultimate_fire_effect == null:
		return
	var e := ultimate_fire_effect.instantiate()
	if "style" in e:
		e.style = 1
	get_parent().add_child(e)
	if e is Node2D:
		e.global_position = pos
		if fire_effect_follow_aim:
			e.rotation = aim.angle()
			if aim.x < 0.0:
				e.scale.y *= -1.0  # 왼쪽으로 쏠 때 그림이 뒤집혀 보이지 않게 위아래 반전


# ---------- 헬퍼 ----------
func _facing() -> float:
	return -1.0 if sprite.flip_h else 1.0


# 마우스가 캐릭터의 왼쪽/오른쪽 어느 쪽에 있는지에 따라 바라보는 방향을 정함
func _face_mouse() -> void:
	var dx: float = get_global_mouse_position().x - global_position.x
	if absf(dx) > 4.0:  # 마우스가 캐릭터 바로 위/아래일 때 떨림 방지
		sprite.flip_h = dx < 0.0


# 투사체가 나오는 위치 (바라보는 방향 기준)
func _muzzle_position() -> Vector2:
	return global_position + Vector2(projectile_offset.x * _facing(), projectile_offset.y)


# origin에서 마우스까지의 방향(단위 벡터)
func _aim_direction(origin: Vector2) -> Vector2:
	var d: Vector2 = get_global_mouse_position() - origin
	if d.length() < 1.0:
		return Vector2(_facing(), 0.0)
	return d.normalized()


func _current_speed() -> float:
	return speed * (buff_speed_multiplier if buff_time_left > 0.0 else 1.0) * item_speed_multiplier


func _damage(base: float) -> float:
	return base * (buff_damage_multiplier if buff_time_left > 0.0 else 1.0) * item_damage_multiplier


# 애니메이션 길이(초). 애니메이션이 없으면 fallback 사용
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


func _clear_effect() -> void:
	if is_instance_valid(_active_effect):
		_active_effect.queue_free()
	_active_effect = null


# primary 애니메이션이 없으면 fallback을, 둘 다 없으면 빈 이름을 돌려줌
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


# 같은 애니메이션이어도 처음부터 다시 재생. 실제로 재생한 애니메이션 이름을 돌려줌
func _play_anim_restart(primary: StringName, fallback: StringName = &"") -> StringName:
	var anim_name: StringName = _pick_anim(primary, fallback)
	if anim_name != &"":
		sprite.stop()
		sprite.play(anim_name)
	return anim_name
