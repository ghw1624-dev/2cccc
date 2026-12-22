extends CharacterBody2D
# 빗길 속 이방인 (스테이지 2 보스, Godot 4.x, AnimatedSprite2D 기준)
# boss.gd 의 기본 구조(감지, 이동, 체력, 피격 연출, 상태효과, 2페이즈, 사망)를 따릅니다.
# "player" 그룹을 감지하면 플레이어 쪽으로 다가가고, 공격 범위(attack_range) 안에 들어오면 패턴을 시작합니다.
#
# 공격 패턴 (3가지가 한 번씩 섞여 나오고, 같은 공격이 연달아 나오지 않음)
#   1) 우산 찌르기 : 하얀 외곽선으로 예고 → 플레이어 쪽으로 우산을 앞세우고 빠르게 돌진 (맞으면 피해)
#   2) 우산 사격   : 우산으로 플레이어를 조준(조준선 표시, 발사 직전 고정) → 총알 연속 발사
#   3) 우산 낙하   : 웅크렸다가 위로 점프 → 꼭대기에서 우산을 펼침(이때 폭탄들이 플레이어 위치 쪽으로 제각각 다른 포물선을 그리며 날아감)
#                    → 우산으로 천천히 내려옴. 폭탄은 땅이나 플레이어에 닿으면 폭발
#   4) 큰 물 폭탄 (2페이즈 전용) : 점프해서 더 높이 올라가 우산을 펴고 힘을 모음(하얀 외곽선) → 큰 물 폭탄을 플레이어 위치로 한 발 던짐 → 큰 폭발
#   [2페이즈: 체력 60% 이하] 피해/속도 증가, 찌르기 2연속, 총알/폭탄 개수 증가, 대기시간 단축, 큰 물 폭탄 패턴 추가
#   총알과 폭탄은 모두 '물'을 던지는 것이라 기본 모양이 물색이고, 폭탄이 날아간 자리에는 먹 잔상(붓 효과)이 남음
# 총알/폭탄은 stranger_bullet.gd / stranger_bomb.gd 가 처리하고, 씬을 연결하지 않아도 기본 모양으로 동작합니다.
#
# 감지 방식: 감지 범위(DetectionArea)에 한 번 들어온 플레이어는, 범위 밖에 lose_target_time(기본 20초) 동안 계속 있어야 놓칩니다.
#
# 상태효과(독, 화상, 감전, 빙결, 약화, 어둠 등)는 StatusEffects 노드(status_effect_manager.gd)가 관리합니다.
#
# 씬 구조 (이름을 맞춰주세요):
# Stranger (CharacterBody2D)  <- 이 스크립트
# ├─ CollisionShape2D
# ├─ AnimatedSprite2D     <- idle / run / die (선택: phase2) 애니메이션이 있는 노드
# ├─ StatusEffects (Node) <- status_effect_manager.gd (상태효과를 받으려면 필요)
# └─ DetectionArea (Area2D)
#    └─ CollisionShape2D  <- 감지 범위(원형 추천)
#
# 주의: DetectionArea의 body_entered / body_exited 시그널은 에디터(노드 탭)에서 이 스크립트의
#       _on_detection_area_body_entered / _on_detection_area_body_exited 에 연결해 주세요. (_ready()에서 다시 connect 하지 않습니다)
#       충돌 마스크에는 플레이어 레이어가 포함돼야 해요.

enum State { IDLE, ATTACK, DEAD, TRANSITION }
enum AttackKind { THRUST, SHOOT, UMBRELLA, BIG_BOMB }
enum AttackPhase { T_WINDUP, T_DASH, S_AIM, S_FIRE, U_CROUCH, U_RISE, U_OPEN, U_FLOAT, RECOVER }

@export var idle_animation: StringName = &"idle"
@export var run_animation: StringName = &"run"                  # 이동할 때 재생
@export var player_group: StringName = &"player"                # 감지할 그룹 이름

# ---------- 이동 ----------
@export var move_speed: float = 140.0     # 이동 속도(px/s)
@export var gravity: float = 980.0
@export var sprite_faces_right: bool = true  # 스프라이트 원본 그림이 오른쪽을 보고 있으면 true, 왼쪽이면 false
@export var lose_target_time: float = 20.0   # 한 번 감지한 플레이어가 감지 범위 밖에 이 시간(초) 동안 계속 있으면 감지가 풀림 (그 전까지는 범위 밖이어도 계속 쫓아감)

# ---------- 체력 ----------
@export var boss_name: String = "빗길 속 이방인"  # 체력바에 표시되는 이름
@export var max_health: float = 600.0
@export var die_animation: StringName = &"die"  # 죽을 때 재생 (없으면 바로 사라짐)
@export var hit_flash_duration: float = 0.12   # 피해를 받을 때 하얗게 번쩍이는 시간(초)
@export var hit_shake_strength: float = 4.0    # 보스를 공격해서 맞출 때 화면 흔들림 세기(px). 0이면 끔
@export var hit_shake_duration: float = 0.12   # 화면 흔들림 시간(초)
@export var hit_vibration_enabled: bool = true # 보스를 맞출 때 게임패드를 약하게 진동
@export var damage_number_offset: Vector2 = Vector2(0, -100)  # 피해 숫자가 뜨는 위치 (보스 위치 기준)
signal health_changed(current: float, maximum: float)
signal died
signal engaged  # 플레이어를 처음 감지했을 때 한 번 발생 (보스 체력바가 이때 나타남)

# ---------- 공격 공통 (공격을 만들 때 사용) ----------
@export var attack_range: float = 500.0         # 가로 거리가 이 안이면 멈추고 공격을 시작하는 거리 (사격/폭탄이 있어서 넉넉하게)
@export var attack_vertical_tolerance: float = 80.0  # (이 보스는 사용하지 않음: 위아래로 떨어져 있어도 공격함)
@export var first_attack_delay: float = 1.0       # 플레이어를 처음 감지한 뒤 첫 공격까지의 대기시간(초)
@export var attack_cooldown: float = 1.0        # 공격 하나가 끝난 뒤 다음 공격을 시작하기까지 대기시간(초)

# ---------- 2페이즈 (체력이 일정 비율 이하가 되면 진입) ----------
@export var phase2_enabled: bool = true
@export_range(0.0, 1.0) var phase2_threshold: float = 0.6    # 체력이 이 비율 이하가 되면 2페이즈 (0.6 = 60%)
@export var phase2_animation: StringName = &"phase2"         # 변신 애니메이션 (없으면 phase2_fallback_time 동안 대기). 한 번만 재생됨
@export var phase2_fallback_time: float = 1.5                # 변신 애니메이션이 없을 때 연출 시간(초)
@export var phase2_tint: Color = Color(0.55, 0.6, 0.85)      # 2페이즈 외형 색 (기본: 어두운 푸른빛). 흰색(1,1,1)이면 색 변화 없음
@export var phase2_shake_strength: float = 12.0              # 변신할 때 화면 흔들림 세기(px)
@export var phase2_damage_multiplier: float = 1.5            # 2페이즈 피해 배율 (_phase_damage() 로 공격 피해에 곱하세요)
@export var phase2_speed_multiplier: float = 1.5             # 2페이즈 이동 속도 배율
@export var phase2_attack_cooldown: float = 0.25             # 2페이즈에서 공격이 끝난 뒤 다음 공격까지의 대기시간(초). 1페이즈는 attack_cooldown (큰 물 폭탄 뒤에는 attack_cooldown 을 씀)
@export var phase2_delay_multiplier: float = 0.5             # 2페이즈에서 큰 물 폭탄을 뺀 공격들의 예고/대기/후딜 시간에 곱함 (0.5 = 절반으로 짧아짐, 1 = 1페이즈와 같음)
@export var phase2_sound: AudioStream                        # 변신할 때 효과음
signal dim_background(duration: float)     # 배경을 서서히 어둡게 해 달라는 신호 (stage_dimmer.gd 가 받음). 큰 물 폭탄에 쓰임
signal restore_background(duration: float) # 배경을 원래대로 돌려 달라는 신호
signal phase_changed(new_phase: int)                         # 2페이즈에 진입했을 때 발생 (음악 변경 등에 연결)

# ---------- 공격 예고 (하얀 외곽선) ----------
# 공격을 만들 때 _set_telegraph(true/false) 로 켜고 끄세요. 색(modulate)은 건드리지 않아서 상태효과 색과 겹치지 않음
@export var telegraph_enabled: bool = true
@export var telegraph_color: Color = Color(1.0, 1.0, 1.0)    # 외곽선 색
@export var telegraph_thickness: float = 3.0     # 외곽선 두께(픽셀). 스프라이트 둘레에 투명한 여백이 있어야 잘리지 않음

# ---------- 효과음 (비워 두면 소리 없음) ----------
@export var sfx_master_volume_db: float = 0.0    # 모든 효과음에 더해지는 전체 크기 (줄이려면 음수)
@export var sfx_bus: StringName = &"Master"      # 효과음이 나가는 오디오 버스
@export var telegraph_sound: AudioStream         # 외곽선이 나타날 때 (공격 예고음)

# ---------- 공통 (공격 3개가 같이 씀) ----------
@export var aim_target_offset: Vector2 = Vector2(0, -40)   # 조준/폭탄 목표 = 플레이어 위치 + 이 값 (플레이어의 몸통 높이에 맞추세요. 발 기준 원점이면 위로 -)
@export_flags_2d_physics var hit_mask: int = 4294967295    # 피해를 주는 판정이 검사할 물리 레이어 (기본: 전부. 플레이어가 속한 레이어가 포함돼야 함)

# ---------- 1) 우산 찌르기 ----------
@export var thrust_ready_animation: StringName = &"thrust_ready"  # 돌진 전 준비 동작 (없으면 idle)
@export var thrust_animation: StringName = &"thrust"              # 돌진하며 찌르는 동작 (없으면 run)
@export var thrust_windup_time: float = 0.7         # 예고(하얀 외곽선) 시간(초)
@export var thrust_chain_windup: float = 0.4        # 2연속 돌진일 때 두 번째부터의 예고 시간(초)
@export var thrust_distance: float = 450.0          # 돌진하는 거리(px). 플레이어 위치와 상관없이 항상 이 거리
@export var thrust_speed: float = 1500.0            # 돌진 출발 속도(px/s). 점점 느려지며 멈춤
@export var thrust_slide_power: float = 1.0         # 0 = 일정한 속도로 갑자기 멈춤 / 1 = 직선으로 줄어듦 / 클수록 초반에 확 빠르고 금방 느려짐
@export var thrust_recover_time: float = 0.7        # 돌진이 끝난 뒤 멈춰 있는 시간(초). 이 틈에 반격하세요
@export var thrust_count: int = 1                   # 1페이즈 연속 돌진 횟수
@export var phase2_thrust_bonus: int = 1            # 2페이즈에서 추가되는 연속 돌진 횟수 (1이면 2연속)
@export var thrust_damage: float = 14.0
@export var thrust_hit_reaction: Dictionary = {}    # 맞은 플레이어에게 줄 반응. 예) {"launch": 150, "stun": 0.3} (비우면 없음)
@export var thrust_effect: PackedScene              # 찌르기 이펙트 씬 (skill_effect.gd + Hitbox). 연결하면 그 씬이 피해를 줌 (비우면 아래 기본 판정 사용)
@export var thrust_hit_size: Vector2 = Vector2(180, 150)    # 기본 판정 크기. 씬을 연결하지 않았을 때만 사용
@export var thrust_hit_offset: Vector2 = Vector2(110, -60)  # 기본 판정 위치 (오른쪽을 볼 때 기준, 보스 위치에서. 왼쪽을 볼 땐 자동 반전)
@export var thrust_sound: AudioStream

# ---------- 2) 우산 사격 ----------
@export var shoot_ready_animation: StringName = &"aim"     # 우산으로 조준하는 동작 (없으면 idle)
@export var shoot_animation: StringName = &"shoot"         # 발사할 때마다 처음부터 재생 (없으면 idle)
@export var shoot_aim_time: float = 1.0             # 조준 시간(초). 이 중 마지막 shoot_lock_time 동안은 조준이 고정됨
@export var shoot_lock_time: float = 0.3            # 발사 직전 조준이 고정되는 시간(초). 이때부터 조준선 색이 바뀜 (플레이어가 피할 시간)
@export var shoot_burst_count: int = 3              # 1페이즈 발사 개수
@export var phase2_burst_bonus: int = 2             # 2페이즈에서 추가되는 발사 개수
@export var shoot_interval: float = 0.18            # 발사 사이 간격(초)
@export var shoot_spread_degrees: float = 3.0       # 총알마다 무작위로 흔들리는 각도(±도). 0이면 정확히 같은 방향
@export var shoot_recover_time: float = 0.7
@export var bullet_damage: float = 8.0
@export var bullet_speed: float = 950.0
@export var bullet_scene: PackedScene               # 총알 씬 (루트에 stranger_bullet.gd). 비우면 기본 총알(노란 선)
@export var bullet_hit_reaction: Dictionary = {}
@export var muzzle_offset: Vector2 = Vector2(90, -70)      # 우산 끝(총구) 위치 (오른쪽을 볼 때 기준, 보스 위치에서)
@export var muzzle_flash_effect: PackedScene               # 발사할 때 총구에 생기는 이펙트 (skill_effect.gd 씬). 비우면 아래 기본 물보라를 씀
@export var muzzle_flash_default: bool = true              # muzzle_flash_effect 가 비어 있을 때 코드가 총구에서 물방울이 튀는 기본 이펙트를 만듦
@export var muzzle_flash_color: Color = Color(0.6, 0.85, 1.0, 0.95)  # 기본 물보라 색
@export var muzzle_flash_amount: int = 14                  # 기본 물보라의 물방울 개수
@export var aim_line_enabled: bool = true           # 조준하는 동안 총구에서 목표 방향으로 선을 보여줌
@export var aim_line_color: Color = Color(1.0, 1.0, 1.0, 0.35)
@export var aim_locked_color: Color = Color(1.0, 0.25, 0.2, 0.85)  # 조준이 고정됐을 때 색
@export var aim_line_width: float = 2.0
@export var aim_line_length: float = 1400.0
@export var shoot_sound: AudioStream

# ---------- 3) 우산 낙하 (점프 → 우산 펼침 + 폭탄 → 천천히 하강) ----------
@export var jump_ready_animation: StringName = &"jump_ready"        # 웅크리는 동작 (없으면 idle)
@export var jump_animation: StringName = &"jump"                    # 위로 솟구칠 때 (없으면 idle)
@export var umbrella_open_animation: StringName = &"umbrella_open"  # 우산을 펼 때 (없으면 umbrella_fall → idle)
@export var bomb_throw_animation: StringName = &"throw"            # 물 폭탄을 던질 때마다 처음부터 재생 (없으면 재생 안 함). 던진 뒤엔 umbrella_fall 로 돌아옴
@export var umbrella_fall_animation: StringName = &"umbrella_fall"  # 우산을 펴고 내려오는 동안 (반복 재생 추천)
@export var land_animation: StringName = &"land"                    # 착지 (없으면 idle)
@export var umbrella_crouch_time: float = 0.6       # 점프 전 예고(웅크림) 시간(초)
@export var umbrella_jump_speed: float = 750.0      # 점프 출발 속도(px/s). 클수록 높이 오름 (높이 ≈ 속도² ÷ (2 × gravity))
@export var umbrella_jump_drift: float = 120.0      # 오르는 동안 플레이어 쪽으로 움직이는 속도(px/s)
@export var umbrella_open_time: float = 0.5         # 꼭대기에서 우산을 펼치며 멈춰 있는 시간(초). 이 시간 동안 폭탄이 나가기 시작함
@export var umbrella_fall_speed: float = 90.0       # 우산을 펴고 내려오는 속도(px/s). 느릴수록 오래 떠 있음
@export var umbrella_fall_drift: float = 70.0       # 내려오는 동안 플레이어 쪽으로 움직이는 속도(px/s). 0이면 수직으로 내려옴
@export var umbrella_land_time: float = 0.8         # 착지 후 멈춰 있는 시간(초)
@export var bomb_count: int = 5                     # 1페이즈 폭탄 개수
@export var phase2_bomb_bonus: int = 3              # 2페이즈에서 추가되는 폭탄 개수
@export var bomb_interval: float = 0.15             # 폭탄 사이 간격(초). 0이면 한꺼번에
@export var bomb_scatter: float = 120.0             # 목표(플레이어 위치)에서 좌우로 흩어지는 범위(±px). 첫 폭탄은 정확히 플레이어 위치로 날아감
@export var bomb_arc_height_min: float = 250.0      # 포물선 꼭대기 높이(던지는 위치보다 몇 px 위까지 솟는지)의 최소/최대. 폭탄마다 무작위 → 클수록 크고 높은 포물선
@export var bomb_arc_height_max: float = 420.0
@export var bomb_gravity: float = 4000.0            # 폭탄이 받는 중력. 클수록 빠르게 솟았다가 빠르게 '떨어짐' (높이가 같아도 훨씬 빠른 폭탄이 됨. 기존 2600 → 4000)
@export var bomb_spawn_offset: Vector2 = Vector2(0, -110)  # 폭탄이 나오는 위치 (우산 위치. 보스 위치에서)
@export var bomb_damage: float = 18.0
@export var bomb_radius: float = 110.0              # 폭발 범위(반지름, px)
@export var bomb_hit_radius: float = 14.0           # 기본 폭탄 그림/판정 크기(반지름, px)
@export var bomb_hit_reaction: Dictionary = {"launch": 150.0, "stun": 0.25}  # 폭발에 맞은 플레이어에게 줄 반응 (비우면 없음)
@export var bomb_scene: PackedScene                 # 폭탄 씬 (루트에 stranger_bomb.gd). 비우면 기본 폭탄(검붉은 구슬)
@export var explosion_effect: PackedScene           # 폭발 이펙트 씬 (skill_effect.gd, 시각 효과용). 비우면 코드가 폭발 원을 그림
@export var umbrella_open_sound: AudioStream
@export var explosion_sound: AudioStream

# ---------- 4) 큰 물 폭탄 (2페이즈 전용: 더 높이 올라가 한 발을 던져 큰 폭발) ----------
@export var big_charge_animation: StringName = &"big_charge"   # 꼭대기에서 힘을 모을 때 (없으면 umbrella_open → idle)
@export var big_throw_animation: StringName = &"big_throw"     # 큰 폭탄을 던질 때 (없으면 throw → 재생 안 함)
@export var big_jump_speed: float = 1050.0          # 점프 출발 속도(px/s). 일반 낙하(umbrella_jump_speed)보다 크게 해서 훨씬 높이 올라감
@export var big_charge_time: float = 1.3            # 꼭대기에서 힘을 모으는 시간(초). 이 동안 하얀 외곽선으로 예고됨 (플레이어가 피할 준비를 할 시간)
@export var big_bomb_damage: float = 28.0
@export var big_bomb_radius: float = 300.0          # 폭발 범위(반지름, px)
@export var big_bomb_hit_radius: float = 38.0       # 큰 폭탄 그림/판정 크기(반지름, px)
@export var big_bomb_arc_height: float = 650.0      # 포물선 꼭대기 높이 (일반 폭탄보다 훨씬 높게)
@export var big_bomb_gravity: float = 3200.0        # 큰 폭탄이 받는 중력 (일반 폭탄보다 약간 느리게 떨어져서 피할 시간이 있음. 클수록 빠름)
@export var big_bomb_trail_width: float = 40.0      # 먹 잔상 굵기
@export var big_bomb_hit_reaction: Dictionary = {"launch": 300.0, "stun": 0.6}  # 큰 폭발에 맞은 플레이어에게 줄 반응 (비우면 없음)
@export var big_explosion_shake: float = 28.0       # 폭발할 때 화면 흔들림 세기(px)
@export var big_explosion_shake_time: float = 0.8   # 화면 흔들림이 이어지는 시간(초). 점점 약해지며 멈춤
@export var big_bomb_scene: PackedScene             # 큰 폭탄 씬 (루트에 stranger_bomb.gd). 비우면 기본 물방울을 크게 그림
@export var big_explosion_effect: PackedScene       # 큰 폭발 이펙트 씬 (skill_effect.gd, 시각 효과용). 비우면 explosion_effect, 그것도 없으면 코드가 그림
@export var big_explosion_sound: AudioStream
@export var big_throw_sound: AudioStream
@export var big_dim_enabled: bool = true            # 큰 물 폭탄을 모을 때 배경이 어두워지고, 폭탄이 터지면 다시 밝아짐 (맵에 StageDimmer 노드가 있어야 함)
@export var big_dim_time: float = 0.8               # 어두워지는 데 걸리는 시간(초)
@export var big_restore_time: float = 0.4           # 폭탄이 터진 뒤 밝아지는 데 걸리는 시간(초)

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var detection_area: Area2D = $DetectionArea
@onready var status: Node = get_node_or_null("StatusEffects")  # 상태효과 매니저 (없으면 상태효과를 받지 않음)

var targets: Array[Node2D] = []       # 지금 감지 범위 안에 있는 플레이어들
var _remembered_target: Node2D = null # 감지 범위 밖으로 나가도 lose_target_time 동안 계속 쫓는 대상
var _lost_time: float = 0.0           # 감지 범위 밖에 있은 시간
var state: State = State.IDLE
var attack_cooldown_left: float = 0.0
var health: float = 0.0
var phase: int = 1                # 현재 페이즈 (1 또는 2)
var is_engaged: bool = false      # 플레이어를 한 번이라도 감지했는지 (체력바 표시용)
var _invincible: bool = false     # true 면 피해를 받지 않음 (공격 중 사라지는 연출 등에 사용)
var _transition_left: float = 0.0  # 변신 연출이 끝날 때까지 남은 시간 (애니메이션이 있으면 애니메이션 종료로 끝남)
var _hit_flash: HitFlash = null   # 피격 시 하얗게 번쩍이는 효과
var _anim_paused: bool = false    # 감전/빙결 때문에 애니메이션을 멈춘 상태인지
var _outline: AnimatedSprite2D = null  # 예고용 하얀 외곽선 (원본 스프라이트 위에 겹침)
var _outline_mat: ShaderMaterial = null
var _telegraphing: bool = false
var attack_kind: int = AttackKind.THRUST
var attack_phase: AttackPhase = AttackPhase.RECOVER
var phase_time_left: float = 0.0
var _kind_queue: Array = []       # 다음에 나올 공격 순서 (3개가 섞여서 한 바퀴씩)
var _last_kind: int = -1
var _thrust_left: int = 0         # 남은 연속 돌진 횟수
var _dash_dir: float = 1.0
var _dash_total: float = 0.1
var _hit_done: Array = []         # 이번 돌진에서 이미 맞은 대상 (한 번만 맞게)
var _aim_dir: Vector2 = Vector2.RIGHT
var _aim_locked: bool = false
var _aim_line: Line2D = null
var _shots_left: int = 0
var _shot_timer: float = 0.0
var _bombs_left: int = 0
var _bomb_total: int = 0
var _bomb_timer: float = 0.0
var _bg_dimmed: bool = false      # 큰 물 폭탄 연출로 배경을 어둡게 한 상태인지

const OUTLINE_SHADER := "shader_type canvas_item;\nuniform vec4 line_color : source_color = vec4(1.0);\nuniform float thickness = 3.0;\nvoid fragment() {\n\tfloat a = texture(TEXTURE, UV).a;\n\tvec2 px = TEXTURE_PIXEL_SIZE * thickness;\n\tfloat n = 0.0;\n\tn = max(n, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);\n\tn = max(n, texture(TEXTURE, UV - vec2(px.x, 0.0)).a);\n\tn = max(n, texture(TEXTURE, UV + vec2(0.0, px.y)).a);\n\tn = max(n, texture(TEXTURE, UV - vec2(0.0, px.y)).a);\n\tn = max(n, texture(TEXTURE, UV + px).a);\n\tn = max(n, texture(TEXTURE, UV - px).a);\n\tn = max(n, texture(TEXTURE, UV + vec2(px.x, -px.y)).a);\n\tn = max(n, texture(TEXTURE, UV + vec2(-px.x, px.y)).a);\n\tCOLOR = vec4(line_color.rgb, line_color.a * n * (1.0 - a));\n}\n"


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")  # 보스 체력바(boss_health_bar.gd)가 이 그룹으로 보스를 찾음
	health = max_health
	health_changed.emit(health, max_health)
	_setup_outline()
	_setup_aim_line()
	_hit_flash = HitFlash.new()
	add_child(_hit_flash)
	_hit_flash.setup(anim)
	_play(idle_animation)


func _physics_process(delta: float) -> void:
	if _telegraphing:
		_sync_outline()
	if not is_on_floor():
		velocity.y += gravity * delta
	attack_cooldown_left = max(attack_cooldown_left - delta, 0.0)
	_update_target_memory(delta)

	# 죽은 뒤에는 움직이지 않음
	if state == State.DEAD:
		velocity.x = 0.0
		move_and_slide()
		return

	# 2페이즈 변신 중에는 제자리에서 연출만 함 (이 동안은 피해도 받지 않음)
	if state == State.TRANSITION:
		velocity.x = 0.0
		if _transition_left != INF:
			_transition_left -= delta
			if _transition_left <= 0.0:
				_end_transition()
		move_and_slide()
		return

	# 감전/빙결 등으로 행동 불가면 그 자리에 멈춤 (애니메이션도 일시정지). 풀리면 하던 동작을 이어서 함
	if status != null and status.is_stunned():
		velocity.x = 0.0
		if not _anim_paused:
			_anim_paused = true
			anim.pause()
		move_and_slide()
		return
	elif _anim_paused:
		_anim_paused = false
		anim.play()

	# 공격 중에는 공격 패턴이 움직임을 전부 결정함
	if state == State.ATTACK:
		_attack_state(delta)
		move_and_slide()
		return

	var target := _get_closest_target()
	if target == null:
		# 쫓을 플레이어가 없으면 멈추고 대기
		velocity.x = 0.0
		_play(idle_animation)
		move_and_slide()
		return

	var dx: float = target.global_position.x - global_position.x
	var dy: float = target.global_position.y - global_position.y
	var dist: float = absf(dx)
	var can_attack: bool = attack_cooldown_left <= 0.0 and absf(dy) <= attack_vertical_tolerance

	# 1) 플레이어 쪽으로 모습(스프라이트) 돌리기
	_set_facing(dx)

	# 2) 공격할 수 있으면 공격을 시작함 (지금은 공격이 없어서 항상 false)
	if _choose_and_start_attack(dx, dist, can_attack):
		move_and_slide()
		return

	# 3) 공격 범위 밖이면 다가가고, 안이면 멈춰서 기다림
	if dist > attack_range:
		velocity.x = signf(dx) * move_speed * _speed_multiplier()  # 둔화 효과가 있으면 느려짐
		_play_or(run_animation, idle_animation)
	else:
		velocity.x = 0.0
		_play(idle_animation)

	move_and_slide()


# ---------- 공격 ----------
# 이동 중 매 프레임 호출됨. 대기시간이 끝났고 공격 범위 안이면 다음 공격을 골라 시작함
func _choose_and_start_attack(_dx: float, dist: float, _can_attack: bool) -> bool:
	if attack_cooldown_left > 0.0 or dist > attack_range:
		return false
	_start_attack(_next_kind())
	return true


# 3가지 공격을 섞어서 한 바퀴씩 돌림. 바퀴가 바뀔 때 같은 공격이 연달아 나오지 않게 함
func _next_kind() -> int:
	if _kind_queue.is_empty():
		_kind_queue = [AttackKind.THRUST, AttackKind.SHOOT, AttackKind.UMBRELLA]
		if phase == 2:
			_kind_queue.append(AttackKind.BIG_BOMB)  # 큰 물 폭탄은 2페이즈에서만
		_kind_queue.shuffle()
		if _kind_queue[0] == _last_kind:
			_kind_queue.push_back(_kind_queue.pop_front())
	var k: int = _kind_queue.pop_front()
	_last_kind = k
	return k


func _start_attack(kind: int) -> void:
	attack_kind = kind
	state = State.ATTACK
	velocity.x = 0.0
	match kind:
		AttackKind.THRUST:
			_thrust_left = thrust_count + (phase2_thrust_bonus if phase == 2 else 0)
			_begin_thrust_windup(thrust_windup_time)
		AttackKind.SHOOT:
			_begin_aim()
		AttackKind.UMBRELLA, AttackKind.BIG_BOMB:
			_begin_crouch()


# state 가 ATTACK 인 동안 매 프레임 호출됨
func _attack_state(delta: float) -> void:
	match attack_phase:
		AttackPhase.T_WINDUP:
			_thrust_windup_state(delta)
		AttackPhase.T_DASH:
			_thrust_dash_state(delta)
		AttackPhase.S_AIM:
			_aim_state(delta)
		AttackPhase.S_FIRE:
			_fire_state(delta)
		AttackPhase.U_CROUCH:
			_crouch_state(delta)
		AttackPhase.U_RISE:
			_rise_state(delta)
		AttackPhase.U_OPEN:
			_open_state(delta)
		AttackPhase.U_FLOAT:
			_float_state(delta)
		AttackPhase.RECOVER:
			_recover_state(delta)


func _finish_attack() -> void:
	_cleanup_attack()
	_invincible = false
	attack_cooldown_left = _post_attack_cooldown()
	state = State.IDLE


# 공격이 끊기거나 끝날 때 남은 연출을 정리 (2페이즈 변신, 사망, 정상 종료)
func _cleanup_attack() -> void:
	_set_telegraph(false)
	_restore_bg()
	_show_aim_line(false)
	_bombs_left = 0
	_shots_left = 0
	_thrust_left = 0


# 2페이즈에서는 큰 물 폭탄을 뺀 공격들의 대기/후딜이 짧아짐 (phase2_delay_multiplier)
func _scaled(t: float) -> float:
	if phase == 2 and attack_kind != AttackKind.BIG_BOMB:
		return t * phase2_delay_multiplier  # 큰 물 폭탄은 2페이즈여도 예고/대기 시간이 그대로
	return t


# 공통 후딜
func _begin_recover(t: float, anim_name: StringName = &"") -> void:
	attack_phase = AttackPhase.RECOVER
	phase_time_left = _scaled(t)
	velocity.x = 0.0
	if anim_name != &"":
		_play_restart_or(anim_name, idle_animation)
	else:
		_play(idle_animation)


func _recover_state(delta: float) -> void:
	velocity.x = 0.0
	phase_time_left -= delta
	if phase_time_left <= 0.0:
		_finish_attack()


# ----- 1) 우산 찌르기 -----
func _begin_thrust_windup(t: float) -> void:
	_face_target()
	attack_phase = AttackPhase.T_WINDUP
	phase_time_left = _scaled(t)
	_set_telegraph(true)
	_play_restart_or(thrust_ready_animation, idle_animation)


func _thrust_windup_state(delta: float) -> void:
	velocity.x = 0.0
	_face_target()  # 돌진 직전까지 플레이어를 바라봄
	phase_time_left -= delta
	if phase_time_left <= 0.0:
		_start_thrust_dash()


func _start_thrust_dash() -> void:
	var dir: float = _facing_dir()
	var target := _get_closest_target()
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		if dx != 0.0:
			dir = signf(dx)
	_set_facing(dir)
	_dash_dir = dir
	_set_telegraph(false)
	var spd: float = maxf(thrust_speed * _speed_multiplier(), 1.0)
	# 출발 속도에서 점점 느려져 0이 되는 동안 항상 thrust_distance 만큼 이동하도록 시간을 계산 (매번 같은 거리라 패턴을 읽기 쉬움)
	_dash_total = maxf(thrust_distance * (thrust_slide_power + 1.0) / spd, 0.05)
	phase_time_left = _dash_total
	_hit_done.clear()
	attack_phase = AttackPhase.T_DASH
	_play_restart_or(thrust_animation, run_animation)
	_play_sfx(thrust_sound)
	_spawn_thrust_effect()


func _thrust_dash_state(delta: float) -> void:
	var ratio: float = clampf(phase_time_left / _dash_total, 0.0, 1.0)
	velocity.x = _dash_dir * thrust_speed * _speed_multiplier() * pow(ratio, thrust_slide_power)
	if thrust_effect == null:
		_thrust_check_hit()
	phase_time_left -= delta
	if phase_time_left <= 0.0:
		velocity.x = 0.0
		_thrust_left -= 1
		if _thrust_left > 0:
			_begin_thrust_windup(thrust_chain_windup)  # 2페이즈: 바로 다시 예고 후 돌진
		else:
			_begin_recover(thrust_recover_time)


# 기본 판정: 보스 앞의 사각형 안에 있는 플레이어에게 피해 (이펙트 씬을 연결하지 않았을 때)
func _thrust_check_hit() -> void:
	var shape := RectangleShape2D.new()
	shape.size = thrust_hit_size
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position + Vector2(thrust_hit_offset.x * _dash_dir, thrust_hit_offset.y))
	params.collision_mask = hit_mask
	params.exclude = [get_rid()]
	for h in get_world_2d().direct_space_state.intersect_shape(params, 16):
		var b = h.get("collider")
		if b == null or not (b is Node) or _hit_done.has(b) or not b.is_in_group(player_group):
			continue
		_hit_done.append(b)
		if b.has_method("take_damage"):
			b.take_damage(thrust_damage * _phase_damage())
		if not thrust_hit_reaction.is_empty() and b.has_method("apply_hit_reaction"):
			b.apply_hit_reaction(thrust_hit_reaction)


# 찌르기 이펙트 씬: 돌진하는 보스를 따라다님 (바라보는 방향에 맞춰 좌우 반전)
func _spawn_thrust_effect() -> void:
	if thrust_effect == null:
		return
	var effect := thrust_effect.instantiate()
	if "damage" in effect:
		effect.damage = thrust_damage * _phase_damage()
	if "target_group" in effect:
		effect.target_group = player_group
	if not thrust_hit_reaction.is_empty() and "on_hit_reaction" in effect:
		effect.on_hit_reaction = thrust_hit_reaction
	add_child(effect)
	if effect is Node2D:
		effect.scale.x *= _dash_dir


# ----- 2) 우산 사격 -----
func _begin_aim() -> void:
	_face_target()
	attack_phase = AttackPhase.S_AIM
	phase_time_left = _scaled(shoot_aim_time)
	_aim_locked = false
	_set_telegraph(true)
	_play_restart_or(shoot_ready_animation, idle_animation)
	_update_aim()
	_show_aim_line(true)


func _aim_state(delta: float) -> void:
	velocity.x = 0.0
	phase_time_left -= delta
	if phase_time_left > _scaled(shoot_lock_time):
		_face_target()
		_update_aim()  # 고정되기 전까지는 플레이어를 따라 조준
	elif not _aim_locked:
		_aim_locked = true  # 발사 직전: 조준 고정 (선 색이 바뀜)
		_update_aim_line()
	if phase_time_left <= 0.0:
		_begin_fire()


func _begin_fire() -> void:
	_set_telegraph(false)
	_show_aim_line(false)
	attack_phase = AttackPhase.S_FIRE
	_shots_left = shoot_burst_count + (phase2_burst_bonus if phase == 2 else 0)
	_shot_timer = 0.0


func _fire_state(delta: float) -> void:
	velocity.x = 0.0
	_shot_timer -= delta
	if _shot_timer > 0.0:
		return
	if _shots_left > 0:
		_fire_bullet()
		_shots_left -= 1
		_shot_timer = _scaled(shoot_interval)
	else:
		_begin_recover(shoot_recover_time)


func _fire_bullet() -> void:
	_play_restart_or(shoot_animation, idle_animation)
	_play_sfx(shoot_sound)
	var muzzle: Vector2 = _muzzle_pos()
	var dir: Vector2 = _aim_dir.rotated(deg_to_rad(randf_range(-shoot_spread_degrees, shoot_spread_degrees)))
	var b: Node = bullet_scene.instantiate() if bullet_scene != null else StrangerBullet.new()
	if "damage" in b:
		b.damage = bullet_damage * _phase_damage()
	if "speed" in b:
		b.speed = bullet_speed
	if "direction" in b:
		b.direction = dir
	if "target_group" in b:
		b.target_group = player_group
	if "hit_mask" in b:
		b.hit_mask = hit_mask
	if not bullet_hit_reaction.is_empty() and "hit_reaction" in b:
		b.hit_reaction = bullet_hit_reaction
	get_parent().add_child(b)
	if b is Node2D:
		b.global_position = muzzle
	if muzzle_flash_effect != null:
		var fx := muzzle_flash_effect.instantiate()
		if "damage" in fx:
			fx.damage = 0.0
		get_parent().add_child(fx)
		if fx is Node2D:
			fx.global_position = muzzle
			fx.rotation = dir.angle()
	elif muzzle_flash_default:
		_spawn_default_muzzle_flash(muzzle, dir)


# 기본 발사 이펙트: 총구에서 쏘는 방향으로 물방울이 튀어 나감 (muzzle_flash_effect 를 연결하면 쓰지 않음)
func _spawn_default_muzzle_flash(pos: Vector2, dir: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.top_level = true
	p.z_index = 10
	get_parent().add_child(p)
	p.global_position = pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(muzzle_flash_amount, 1)
	p.lifetime = 0.3
	p.direction = dir
	p.spread = 28.0
	p.initial_velocity_min = 180.0
	p.initial_velocity_max = 520.0
	p.gravity = Vector2(0.0, 900.0)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.5
	var g := Gradient.new()
	g.colors = PackedColorArray([muzzle_flash_color, Color(muzzle_flash_color.r, muzzle_flash_color.g, muzzle_flash_color.b, 0.0)])
	p.color_ramp = g
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


# 총구 위치 (바라보는 방향 기준)
func _muzzle_pos() -> Vector2:
	return global_position + Vector2(muzzle_offset.x * _facing_dir(), muzzle_offset.y)


# 총구에서 플레이어(몸통 높이)까지의 방향을 조준 방향으로 정함
func _update_aim() -> void:
	var target := _get_closest_target()
	if target != null:
		var d: Vector2 = target.global_position + aim_target_offset - _muzzle_pos()
		if d.length() > 1.0:
			_aim_dir = d.normalized()
	else:
		_aim_dir = Vector2(_facing_dir(), 0.0)
	_update_aim_line()


func _setup_aim_line() -> void:
	_aim_line = Line2D.new()
	_aim_line.top_level = true  # 보스의 위치/크기와 상관없이 화면 좌표 그대로 그림
	_aim_line.z_index = 20
	_aim_line.visible = false
	_aim_line.add_point(Vector2.ZERO)
	_aim_line.add_point(Vector2.ZERO)
	add_child(_aim_line)
	_aim_line.position = Vector2.ZERO


func _show_aim_line(on: bool) -> void:
	if _aim_line != null:
		_aim_line.visible = on and aim_line_enabled


func _update_aim_line() -> void:
	if _aim_line == null or not aim_line_enabled:
		return
	var m: Vector2 = _muzzle_pos()
	_aim_line.width = aim_line_width
	_aim_line.default_color = aim_locked_color if _aim_locked else aim_line_color
	_aim_line.set_point_position(0, m)
	_aim_line.set_point_position(1, m + _aim_dir * aim_line_length)


# ----- 3) 우산 낙하 -----
func _begin_crouch() -> void:
	_face_target()
	attack_phase = AttackPhase.U_CROUCH
	phase_time_left = _scaled(umbrella_crouch_time)
	_set_telegraph(true)
	_play_restart_or(jump_ready_animation, idle_animation)


func _crouch_state(delta: float) -> void:
	velocity.x = 0.0
	_face_target()
	phase_time_left -= delta
	if phase_time_left <= 0.0:
		_begin_rise()


func _begin_rise() -> void:
	_set_telegraph(false)
	attack_phase = AttackPhase.U_RISE
	phase_time_left = 1.5  # 안전장치: 이 시간 안에 꼭대기에 닿지 못해도 우산을 폄
	velocity.y = -(big_jump_speed if attack_kind == AttackKind.BIG_BOMB else umbrella_jump_speed)
	_play_restart_or(jump_animation, idle_animation)


func _rise_state(delta: float) -> void:
	velocity.x = _toward_target_x() * umbrella_jump_drift
	phase_time_left -= delta
	# 올라가는 속도가 거의 0이 되면(꼭대기) 우산을 폄
	if velocity.y >= -40.0 or is_on_ceiling() or phase_time_left <= 0.0:
		_begin_open()


func _begin_open() -> void:
	attack_phase = AttackPhase.U_OPEN
	velocity = Vector2.ZERO
	if attack_kind == AttackKind.BIG_BOMB:
		# 큰 물 폭탄: 꼭대기에서 힘을 모음 (하얀 외곽선 예고). 폭탄은 모으기가 끝나면 한 발 던짐
		phase_time_left = _scaled(big_charge_time)
		_bombs_left = 0
		_set_telegraph(true)
		if big_dim_enabled:
			_bg_dimmed = true
			dim_background.emit(big_dim_time)  # 힘을 모으는 동안 배경이 어두워짐
		_play_sfx(umbrella_open_sound)
		if anim.sprite_frames.has_animation(big_charge_animation):
			_play_restart(big_charge_animation)
		else:
			_play_restart_or(umbrella_open_animation, umbrella_fall_animation)
		return
	phase_time_left = _scaled(umbrella_open_time)
	_play_sfx(umbrella_open_sound)
	if anim.sprite_frames.has_animation(umbrella_open_animation):
		_play_restart(umbrella_open_animation)
	else:
		_play_restart_or(umbrella_fall_animation, idle_animation)
	_bomb_total = bomb_count + (phase2_bomb_bonus if phase == 2 else 0)
	_bombs_left = _bomb_total
	_bomb_timer = 0.0


func _open_state(delta: float) -> void:
	velocity = Vector2.ZERO  # 꼭대기에서 잠깐 멈춤 (중력을 받지 않음)
	_face_target()
	_tick_bombs(delta)
	phase_time_left -= delta
	if phase_time_left <= 0.0:
		if attack_kind == AttackKind.BIG_BOMB:
			_set_telegraph(false)
			_throw_big_bomb()
		attack_phase = AttackPhase.U_FLOAT
		phase_time_left = 10.0  # 안전장치
		if anim.sprite_frames.has_animation(umbrella_fall_animation) and attack_kind != AttackKind.BIG_BOMB:
			_play(umbrella_fall_animation)


func _float_state(delta: float) -> void:
	velocity.y = umbrella_fall_speed  # 우산 덕분에 일정하게 천천히 내려옴
	if not anim.is_playing():
		_play(umbrella_fall_animation)  # 던지는 동작이 끝나면 우산 쓰고 내려오는 동작으로 돌아감
	velocity.x = _toward_target_x() * umbrella_fall_drift
	_tick_bombs(delta)
	phase_time_left -= delta
	if is_on_floor() or phase_time_left <= 0.0:
		velocity = Vector2.ZERO
		_bombs_left = 0
		_begin_recover(umbrella_land_time, land_animation)


# 플레이어가 아직 가까이 오지 않았으면 그쪽으로(-1/0/1), 거의 겹쳤으면 0
func _toward_target_x() -> float:
	var target := _get_closest_target()
	if target == null:
		return 0.0
	var dx: float = target.global_position.x - global_position.x
	if absf(dx) < 20.0:
		return 0.0
	_set_facing(dx)
	return signf(dx)


# 폭탄을 bomb_interval 간격으로 하나씩 던짐
func _tick_bombs(delta: float) -> void:
	if _bombs_left <= 0:
		return
	_bomb_timer -= delta
	while _bombs_left > 0 and _bomb_timer <= 0.0:
		_launch_bomb(_bomb_total - _bombs_left)
		_bombs_left -= 1
		_bomb_timer += _scaled(bomb_interval)
		if bomb_interval <= 0.0:
			_bomb_timer = 0.0


# 큰 포물선: 꼭대기 높이(height)를 먼저 정하고, 그 높이까지 솟았다가 목표(goal)에 정확히 떨어지는 속도를 계산함
#   위로 솟는 속도 vy = -√(2·g·올라가는 높이), 올라가는 시간 = |vy|/g, 내려오는 시간 = √(2·내려가는 높이/g),  vx = 가로 거리 / 전체 시간
func _arc_velocity(origin: Vector2, goal: Vector2, height: float, gravity_value: float) -> Vector2:
	var g: float = maxf(gravity_value, 1.0)
	var apex_y: float = minf(origin.y - maxf(height, 10.0), goal.y - 40.0)  # 꼭대기(작을수록 위). 목표가 더 높은 곳이어도 그 위로 솟음
	var up: float = origin.y - apex_y
	var vy: float = -sqrt(2.0 * g * up)
	var t_up: float = -vy / g
	var t_down: float = sqrt(2.0 * maxf(goal.y - apex_y, 1.0) / g)
	return Vector2((goal.x - origin.x) / (t_up + t_down), vy)


# 폭탄 노드 하나를 만들어 던짐
func _spawn_bomb(scene: PackedScene, origin: Vector2, vel: Vector2, dmg: float, radius: float, hit_r: float, reaction: Dictionary, effect: PackedScene, sound: AudioStream, shake: float, trail_w: float, grav: float) -> Node:
	var bomb: Node = scene.instantiate() if scene != null else StrangerBomb.new()
	if "damage" in bomb:
		bomb.damage = dmg * _phase_damage()
	if "radius" in bomb:
		bomb.radius = radius
	if "velocity" in bomb:
		bomb.velocity = vel
	if "fall_gravity" in bomb:
		bomb.fall_gravity = grav
	if "target_group" in bomb:
		bomb.target_group = player_group
	if "hit_mask" in bomb:
		bomb.hit_mask = hit_mask
	if scene == null and "hit_radius" in bomb:
		bomb.hit_radius = hit_r  # 기본 폭탄만 크기를 정함 (직접 만든 씬은 씬의 판정 크기를 씀)
	if "trail_width" in bomb and trail_w > 0.0:
		bomb.trail_width = trail_w
	if not reaction.is_empty() and "hit_reaction" in bomb:
		bomb.hit_reaction = reaction
	if "explosion_effect" in bomb and effect != null:
		bomb.explosion_effect = effect
	if "explosion_sound" in bomb and sound != null:
		bomb.explosion_sound = sound
	if "shake_strength" in bomb and shake > 0.0:
		bomb.shake_strength = shake
		if "shake_duration" in bomb:
			bomb.shake_duration = big_explosion_shake_time
	get_parent().add_child(bomb)
	if bomb is Node2D:
		bomb.global_position = origin
	return bomb


# 우산 낙하의 폭탄 한 개: 플레이어 위치(+흩어짐)를 향해 무작위 높이의 큰 포물선으로 빠르게 날아감 (첫 폭탄은 정확히 플레이어 위치)
func _launch_bomb(index: int) -> void:
	var origin: Vector2 = global_position + Vector2(bomb_spawn_offset.x * _facing_dir(), bomb_spawn_offset.y)
	origin += Vector2(randf_range(-20.0, 20.0), randf_range(-10.0, 10.0))
	var goal: Vector2 = _bomb_goal(origin)
	if index > 0:
		goal.x += randf_range(-bomb_scatter, bomb_scatter)
	var h: float = randf_range(minf(bomb_arc_height_min, bomb_arc_height_max), maxf(bomb_arc_height_min, bomb_arc_height_max))
	if bomb_throw_animation != &"" and anim.sprite_frames.has_animation(bomb_throw_animation):
		_play_restart(bomb_throw_animation)
	_spawn_bomb(bomb_scene, origin, _arc_velocity(origin, goal, h, bomb_gravity), bomb_damage, bomb_radius, bomb_hit_radius, bomb_hit_reaction, explosion_effect, explosion_sound, 0.0, 0.0, bomb_gravity)


# 큰 물 폭탄: 플레이어 위치로 한 발. 폭발이 크고 화면이 크게 흔들림
func _throw_big_bomb() -> void:
	var origin: Vector2 = global_position + Vector2(bomb_spawn_offset.x * _facing_dir(), bomb_spawn_offset.y)
	var goal: Vector2 = _bomb_goal(origin)
	if anim.sprite_frames.has_animation(big_throw_animation):
		_play_restart(big_throw_animation)
	elif anim.sprite_frames.has_animation(bomb_throw_animation):
		_play_restart(bomb_throw_animation)
	_play_sfx(big_throw_sound)
	var fx: PackedScene = big_explosion_effect if big_explosion_effect != null else explosion_effect
	var snd: AudioStream = big_explosion_sound if big_explosion_sound != null else explosion_sound
	var big: Node = _spawn_bomb(big_bomb_scene, origin, _arc_velocity(origin, goal, big_bomb_arc_height, big_bomb_gravity), big_bomb_damage, big_bomb_radius, big_bomb_hit_radius, big_bomb_hit_reaction, fx, snd, big_explosion_shake, big_bomb_trail_width, big_bomb_gravity)
	if _bg_dimmed:
		# 큰 폭탄이 터지면 배경이 다시 밝아짐 (폭탄 씬에 exploded 신호가 없으면 일정 시간 뒤에)
		if big != null and big.has_signal("exploded"):
			big.connect("exploded", _restore_bg, CONNECT_ONE_SHOT)
		else:
			get_tree().create_timer(2.0).timeout.connect(_restore_bg)


# 배경이 어두워진 상태면 원래대로 돌리라는 신호를 보냄 (큰 폭탄이 터질 때, 공격이 끊기거나 쓰러질 때)
func _restore_bg() -> void:
	if _bg_dimmed:
		_bg_dimmed = false
		restore_background.emit(big_restore_time)


# 폭탄의 목표: 플레이어 위치(+몸통 높이). 플레이어가 없으면 바라보는 방향의 앞쪽 땅
func _bomb_goal(origin: Vector2) -> Vector2:
	var target := _get_closest_target()
	if target != null:
		return target.global_position + aim_target_offset
	return origin + Vector2(_facing_dir() * 300.0, 400.0)


# ---------- 공격 예고 (하얀 외곽선) ----------
# 예고용 외곽선 스프라이트를 만들어 보스의 자식으로 붙임 (평소엔 숨김)
func _setup_outline() -> void:
	var shader := Shader.new()
	shader.code = OUTLINE_SHADER
	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = shader
	_outline = AnimatedSprite2D.new()
	_outline.material = _outline_mat
	_outline.visible = false
	add_child(_outline)  # 원본의 자식으로 두면 상태효과 색(modulate)을 같이 받아서, 보스의 자식으로 두고 위치/크기를 직접 맞춤


# 원본 스프라이트와 같은 애니메이션, 프레임, 방향, 위치, 크기로 맞춤
func _sync_outline() -> void:
	if _outline == null:
		return
	if _outline.sprite_frames != anim.sprite_frames:
		_outline.sprite_frames = anim.sprite_frames
	if _outline.animation != anim.animation:
		_outline.animation = anim.animation
	_outline.frame = anim.frame
	_outline.flip_h = anim.flip_h
	_outline.flip_v = anim.flip_v
	_outline.centered = anim.centered
	_outline.offset = anim.offset
	_outline.position = anim.position
	_outline.scale = anim.scale
	_outline.rotation = anim.rotation
	_outline.z_index = anim.z_index + 1


# 공격 예고: 켜면 하얀 외곽선 + 예고음, 끄면 외곽선 제거
func _set_telegraph(on: bool) -> void:
	on = on and telegraph_enabled and _outline != null
	if on == _telegraphing:
		return
	_telegraphing = on
	if on:
		_outline_mat.set_shader_parameter("line_color", telegraph_color)
		_outline_mat.set_shader_parameter("thickness", telegraph_thickness)
		_sync_outline()
		_play_sfx(telegraph_sound)
	_outline.visible = on


# 효과음 재생 (스트림이 비어 있으면 아무것도 안 함). 재생이 끝나면 스스로 사라짐
func _play_sfx(stream: AudioStream) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = sfx_bus
	player.volume_db = sfx_master_volume_db
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


# ---------- 피해 / 상태효과 ----------
# 피해를 받음 (플레이어의 공격 이펙트/투사체, 상태효과의 지속 피해가 호출). 체력이 바뀌면 health_changed로 체력바가 갱신됨
# kind: 피해 종류 (&"normal", &"poison", &"burn" 등). 피해 숫자의 색을 정하는 데 쓰임
func take_damage(amount: float, kind: StringName = &"normal") -> void:
	if state == State.DEAD or state == State.TRANSITION or _invincible:
		return  # 죽었거나, 변신 중이거나, 무적인 동안은 피해를 받지 않음
	if status != null and status.has_method("damage_taken_multiplier"):
		amount *= status.damage_taken_multiplier()  # 약화 상태면 받는 모든 피해 증가
	if kind == &"normal" and amount > 0.0:
		# 직접 공격에만: 어둠이면 고정 피해 증가, 그 뒤 아이템(나무도끼)의 추가 피해가 가장 마지막으로 더해짐
		if status != null and status.has_method("flat_damage_taken"):
			amount += status.flat_damage_taken()
		var im := get_node_or_null("/root/ItemManager")
		if im != null and im.has_method("get_final_flat_damage"):
			amount += im.get_final_flat_damage()
	health = clamp(health - amount, 0.0, max_health)
	health_changed.emit(health, max_health)
	_show_damage_number(amount, kind)
	_on_hit_feedback(kind)
	if health <= 0.0:
		_die()
	elif phase == 1 and phase2_enabled and health <= max_health * phase2_threshold:
		_enter_phase2()


# 상태효과를 받음 (독, 화상, 감전, 빙결 등). 실제 처리는 StatusEffects 노드가 함
# 예) body.apply_status(&"poison", {"damage": 2.0, "duration": 20.0, "max_stacks": 3})
func apply_status(effect_id: StringName, params: Dictionary = {}) -> void:
	if state == State.DEAD:
		return
	if status == null:
		push_warning("StatusEffects 노드가 없어요. 보스 씬에 Node(이름: StatusEffects)를 추가하고 status_effect_manager.gd 를 붙이세요.")
		return
	status.apply(effect_id, params)


func _speed_multiplier() -> float:
	return (status.speed_multiplier() if status != null else 1.0) * _phase_speed()


# 페이즈에 따른 속도 / 피해 배율
func _phase_speed() -> float:
	return phase2_speed_multiplier if phase == 2 else 1.0


func _phase_damage() -> float:
	return phase2_damage_multiplier if phase == 2 else 1.0


# 공격이 끝난 뒤 다음 공격까지의 대기시간 (2페이즈는 phase2_attack_cooldown)
func _post_attack_cooldown() -> float:
	return phase2_attack_cooldown if (phase == 2 and attack_kind != AttackKind.BIG_BOMB) else attack_cooldown


# 2페이즈 진입: 하던 공격을 끊고 변신 연출 → 끝나면 색이 바뀐 외형으로 강화된 상태로 이어짐
func _enter_phase2() -> void:
	phase = 2
	state = State.TRANSITION
	_cleanup_attack()
	_kind_queue.clear()  # 2페이즈 공격 목록(큰 물 폭탄 포함)으로 새로 섞음
	_invincible = false
	velocity = Vector2(0.0, velocity.y)
	_apply_phase_tint()
	_play_sfx(phase2_sound)
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method("shake"):
		cam.shake(phase2_shake_strength, 0.6)
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, 0.6, 0.8, 0.4)
	if anim.sprite_frames.has_animation(phase2_animation):
		_transition_left = INF  # 애니메이션이 끝나면 변신 종료
		anim.sprite_frames.set_animation_loop(phase2_animation, false)
		anim.play(phase2_animation)
		anim.animation_finished.connect(_end_transition, CONNECT_ONE_SHOT)
	else:
		_transition_left = phase2_fallback_time
		_play(idle_animation)
	phase_changed.emit(2)


func _end_transition() -> void:
	if state != State.TRANSITION:
		return
	state = State.IDLE
	attack_cooldown_left = 0.5
	_play(idle_animation)


# 2페이즈 외형 색. 상태효과 매니저가 색을 관리하므로 기본 색(base_tint)을 바꿔서 독/화상 색과 같이 곱해지게 함
func _apply_phase_tint() -> void:
	if status != null and status.has_method("set_base_tint"):
		status.set_base_tint(phase2_tint)
	else:
		anim.modulate = phase2_tint


# 맞았을 때 연출: 하얗게 번쩍임 + 약한 화면 흔들림 + 게임패드 진동
# 독 같은 지속 피해는 0.5초마다 들어오므로 연출에서 제외하고, 직접 공격(normal)에만 적용
func _on_hit_feedback(kind: StringName) -> void:
	if kind != &"normal":
		return
	if _hit_flash != null:
		_hit_flash.flash(hit_flash_duration)
	if hit_shake_strength > 0.0:
		var cam := get_viewport().get_camera_2d()
		if cam != null and cam.has_method("shake"):
			cam.shake(hit_shake_strength, hit_shake_duration)
	if hit_vibration_enabled:
		for device in Input.get_connected_joypads():
			Input.start_joy_vibration(device, 0.2, 0.3, 0.1)


# 피해 숫자 표시 (DamageNumbers 오토로드가 없으면 건너뜀)
func _show_damage_number(amount: float, kind: StringName) -> void:
	var dn := get_node_or_null("/root/DamageNumbers")
	if dn != null:
		dn.spawn(amount, global_position + damage_number_offset, kind)


func _die() -> void:
	state = State.DEAD
	anim.visible = true
	_invincible = false
	_cleanup_attack()
	velocity.x = 0.0
	targets.clear()
	_remembered_target = null
	if status != null:
		status.clear_all()
	detection_area.set_deferred("monitoring", false)
	set_deferred("collision_layer", 0)  # 죽은 뒤에는 더 이상 공격에 맞지 않음
	died.emit()
	if anim.sprite_frames.has_animation(die_animation):
		anim.sprite_frames.set_animation_loop(die_animation, false)  # 끝나면 사라지도록 반복을 끔
		anim.play(die_animation)
		anim.animation_finished.connect(queue_free, CONNECT_ONE_SHOT)
	else:
		queue_free()


# ---------- 방향 / 대상 ----------
# dir이 양수면 오른쪽, 음수면 왼쪽을 바라봄
func _set_facing(dir: float) -> void:
	if dir == 0.0:
		return
	var to_right: bool = dir > 0.0
	anim.flip_h = (not to_right) if sprite_faces_right else to_right


# 쫓는 대상 쪽을 바라봄 (없으면 그대로)
func _face_target() -> void:
	var target := _get_closest_target()
	if target != null:
		_set_facing(target.global_position.x - global_position.x)


# 바라보는 방향: 오른쪽이면 1, 왼쪽이면 -1
func _facing_dir() -> float:
	var looking_left: bool = anim.flip_h if sprite_faces_right else not anim.flip_h
	return -1.0 if looking_left else 1.0


# 쫓을 대상: 감지 범위 안의 플레이어 중 가장 가까운 대상. 범위 안에 없으면 기억해 둔 대상 (lose_target_time 이 지나기 전까지)
func _get_closest_target() -> Node2D:
	var c := _closest_in_area()
	if c != null:
		return c
	if is_instance_valid(_remembered_target):
		return _remembered_target
	return null


# 감지 범위 밖에 있은 시간을 세고, lose_target_time 이 지나면 대상을 잊음
func _update_target_memory(delta: float) -> void:
	var c := _closest_in_area()
	if c != null:
		_remembered_target = c
		_lost_time = 0.0
		return
	if _remembered_target == null:
		return
	if not is_instance_valid(_remembered_target) or not _remembered_target.is_in_group(player_group):
		_remembered_target = null  # 쓰러졌거나 사라진 대상
		return
	_lost_time += delta
	if _lost_time >= lose_target_time:
		_remembered_target = null
		_lost_time = 0.0


# 감지 범위 안의 플레이어 중 가장 가까운 대상
func _closest_in_area() -> Node2D:
	var closest: Node2D = null
	var best: float = INF
	for t in targets:
		if not is_instance_valid(t):
			continue
		var d: float = global_position.distance_to(t.global_position)
		if d < best:
			best = d
			closest = t
	return closest


# ---------- 애니메이션 ----------
# 해당 애니메이션이 있을 때만, 같은 애니메이션이 이미 재생 중이면 다시 시작하지 않음
func _play(anim_name: StringName) -> void:
	if not anim.sprite_frames.has_animation(anim_name):
		return
	if anim.animation != anim_name or not anim.is_playing():
		anim.play(anim_name)


# primary 애니메이션이 없으면 fallback을 재생
func _play_or(primary: StringName, fallback: StringName) -> void:
	_play(primary if anim.sprite_frames.has_animation(primary) else fallback)


# 같은 애니메이션이어도 처음부터 다시 재생. 재생한 애니메이션 이름을 돌려줌(없으면 빈 이름)
func _play_restart(anim_name: StringName) -> StringName:
	if not anim.sprite_frames.has_animation(anim_name):
		return &""
	anim.stop()
	anim.play(anim_name)
	return anim_name


# primary 애니메이션이 있으면 처음부터 재생, 없으면 fallback 을 재생
func _play_restart_or(primary: StringName, fallback: StringName) -> void:
	if anim.sprite_frames.has_animation(primary):
		_play_restart(primary)
	else:
		_play(fallback)


# 에디터에서 연결된 시그널 함수
func _on_detection_area_body_entered(body: Node2D) -> void:
	if body.is_in_group(player_group) and not targets.has(body):
		targets.append(body)
		if not is_engaged and state != State.DEAD:
			is_engaged = true
			attack_cooldown_left = first_attack_delay
			engaged.emit()  # 처음 감지: 체력바 표시


func _on_detection_area_body_exited(body: Node2D) -> void:
	targets.erase(body)
