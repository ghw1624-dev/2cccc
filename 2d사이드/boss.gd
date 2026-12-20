extends CharacterBody2D
# 보스 몬스터 (Godot 4.x, AnimatedSprite2D 기준)
# "player" 그룹을 감지하면 플레이어 쪽을 보고 run 애니메이션으로 다가가다가, 공격 범위 안에 들어오면 공격 패턴을 시작합니다.
#
# 공격 패턴: 아래 패턴 중 하나가 랜덤으로 뽑혀 순서대로 진행됨 (플레이어가 가까우면 패턴 사이에 평타 한 번)
#   [1페이즈]
#   1) 꼬리 회전(휩쓸기 → 내려찍기) → 솟아오름 → 솟아오름
#   2) 점프 내려찍기 → 3연속 베기 → 큰 솟아오름(S!)
#   3) 평타 → 꼬리 회전 → 큰 솟아오름(S!) → 점프 내려찍기
#   [2페이즈]
#   1) 점프 내려찍기 → 점프 내려찍기 → 솟아오름
#   2) 평타(1연 베기) → 3연속 베기 → 3연속 베기 → 강화 베기
#   3) 꼬리 회전 → 큰 솟아오름(S!) → 큰 솟아오름(S!)
#   행동 설명:
#   평타 : 0.5초 대기모션 → 플레이어 쪽으로 대쉬하며 베기
#   3연속 베기 : 2초 대기모션 → 대쉬하며 3번 베기(0.5초 간격)
#   솟아오름 : 무기를 휘두르면 땅 솟아오름 투사체가 플레이어 쪽으로 달려감 (S!는 크고 빠름)
#   꼬리 회전 : 회전 → 꼬리로 횡 휩쓸기(피해 10) → 0.5초 뒤 내려찍기(피해 30, 화면 흔들림, 플레이어 약하게 뜸 + 1초 못 움직임)
#   충격파장 (2페이즈 전용) : 한 사이클(위 패턴 하나)이 2번 끝날 때마다 사용. 손에 에너지를 쥐고 → 플레이어 위치에서 솟아나는 공격 2번(1초 간격) → 2초 충전 후 큰 범위 내려치기
#   강화 베기 (2페이즈 전용) : 0.5초 준비 → 보스가 사라지고 플레이어 쪽으로 빠르게 이동하며, 주변 일대에 참격 이펙트만 연속으로 나타남 (랜덤 회전 / 랜덤 애니메이션)
#   점프 내려찍기 : 웅크렸다가 뛰어올라 곡선으로 플레이어 위로 이동 → 잠깐 멈췄다가 내려찍으며 충격파
# 참격과 투사체는 플레이어의 take_damage()로 피해를 줍니다.
#
# 상태효과(독, 화상, 감전, 빙결 등)는 StatusEffects 노드(status_effect_manager.gd)가 관리합니다.
#
# 씬 구조 (이름을 맞춰주세요):
# Boss (CharacterBody2D)  <- 이 스크립트
# ├─ CollisionShape2D
# ├─ AnimatedSprite2D     <- idle / run / attack_ready / attack / ranged_attack / s_attack 애니메이션이 있는 노드
# ├─ StatusEffects (Node) <- status_effect_manager.gd (상태효과를 받으려면 필요)
# └─ DetectionArea (Area2D)
#    └─ CollisionShape2D  <- 감지 범위(원형 추천). 원거리/점프 공격을 쓰려면 넉넉하게
#
# 주의: DetectionArea의 body_entered / body_exited 시그널은 에디터(노드 탭)에서 연결한 상태입니다.
#       그래서 _ready()에서 다시 connect 하지 않습니다.

enum State { IDLE, ATTACK, DEAD, TRANSITION }
enum AttackKind { BASIC, COMBO, RANGED, S_RANGED, TAIL, JUMP_SLAM, FIELD, ENHANCED, FINAL }
enum AttackPhase { WINDUP, DASH, GAP, CAST, TAIL_SWEEP, TAIL_SLAM, JUMP_RISE, JUMP_HOVER, JUMP_FALL, FIELD_CAST, FIELD_CHARGE, FIELD_SLAM, ENH_SLASH, FINAL_WAVE, RECOVER }

@export var idle_animation: StringName = &"idle"
@export var run_animation: StringName = &"run"                  # 이동할 때 재생
@export var windup_animation: StringName = &"attack_ready"      # 공격 전 대기모션 (없으면 idle)
@export var attack_animation: StringName = &"attack"            # 대쉬하며 벨 때 재생
@export var player_group: StringName = &"player"                # 감지할 그룹 이름

# ---------- 이동 ----------
@export var move_speed: float = 120.0     # 이동 속도(px/s)
@export var gravity: float = 980.0
@export var sprite_faces_right: bool = true  # 스프라이트 원본 그림이 오른쪽을 보고 있으면 true, 왼쪽이면 false

# ---------- 체력 ----------
@export var boss_name: String = "보스"          # 체력바에 표시되는 이름 (인스펙터에서 자유롭게 변경)
@export var max_health: float = 500.0
@export var die_animation: StringName = &"die"  # 죽을 때 재생 (없으면 바로 사라짐)
@export var hit_flash_duration: float = 0.12   # 피해를 받을 때 하얗게 번쩍이는 시간(초)
@export var hit_shake_strength: float = 4.0    # 보스를 공격해서 맞출 때 화면 흔들림 세기(px). 0이면 끔
@export var hit_shake_duration: float = 0.12   # 화면 흔들림 시간(초)
@export var hit_vibration_enabled: bool = true # 보스를 맞출 때 게임패드를 약하게 진동
@export var damage_number_offset: Vector2 = Vector2(0, -100)  # 피해 숫자가 뜨는 위치 (보스 위치 기준)
signal health_changed(current: float, maximum: float)
signal died
signal engaged  # 플레이어를 처음 감지했을 때 한 번 발생 (보스 체력바가 이때 나타남)

# ---------- 공격 공통 ----------
@export var slash_effect: PackedScene           # 참격 이펙트 씬 (skill_effect.gd 를 붙인 씬). 대쉬를 시작할 때마다 생성됨
@export var attack_range: float = 300.0         # 가로 거리가 이 안이면 멈추고 근접 공격 시작 (대쉬 공격이라 넉넉하게)
@export var attack_vertical_tolerance: float = 80.0  # 세로 거리가 이 안일 때만 공격
@export var attack_cooldown: float = 1.0        # 공격 하나가 끝난 뒤 다음 공격을 시작하기까지 대기시간(초)
@export var dash_slide_power: float = 1.5       # 미끄러지는 정도: 1 = 일정하게 느려짐, 클수록 빠르게 출발해서 길게 미끄러지며 멈춤
@export var dash_speed: float = 1400.0          # 대쉬 출발 순간의 최고 속도(px/s)
@export var dash_distance: float = 350.0        # 한 번 대쉬할 때 이동하는 거리(px). 플레이어 위치와 상관없이 항상 이만큼 쭉 감
@export var recover_time: float = 0.4           # 마지막 동작 뒤 굳어 있는 시간(초)

# ---------- 기본 공격 / 콤보 공격 ----------
@export var attack_damage: float = 10.0         # 기본 공격 피해
@export var basic_windup_time: float = 0.5      # 기본 공격 대기모션 시간(초)
@export var combo_damage: float = 10.0          # 콤보 공격 베기 1회당 피해
@export var combo_windup_time: float = 2.0      # 콤보 공격 대기모션 시간(초)
@export var combo_slash_count: int = 3          # 콤보 공격에서 베는 횟수
@export var combo_gap: float = 0.5              # 콤보에서 베기와 베기 사이 간격(초)

# ---------- 꼬리 회전 공격 (원거리 공격을 ranged_before_tail번 한 뒤 사용) ----------
@export var tail_range: float = 250.0            # 꼬리 공격은 이 거리 안까지 다가간 뒤 시작
@export var tail_spin_animation: StringName = &"tail_spin"      # 회전하는 준비 모션 (없으면 attack_ready)
@export var tail_sweep_animation: StringName = &"tail_sweep"    # 꼬리로 횡으로 휩쓸기 (없으면 attack)
@export var tail_slam_animation: StringName = &"tail_slam"      # 꼬리로 내려찍기 (없으면 attack)
@export var tail_sweep_effect: PackedScene       # 횡 휩쓸기 이펙트 씬 (skill_effect.gd + 애니메이션 + Hitbox)
@export var tail_slam_effect: PackedScene        # 내려찍기 이펙트 씬 (skill_effect.gd + 애니메이션 + Hitbox)
@export var tail_windup_time: float = 0.6        # 회전 준비 시간(초)
@export var tail_sweep_damage: float = 10.0      # 횡 휩쓸기 피해
@export var tail_sweep_duration: float = 0.4     # 횡 휩쓸기 모션 시간(초)
@export var tail_slam_delay: float = 0.5         # 휩쓸기가 끝난 뒤 내려찍기까지 간격(초)
@export var tail_slam_damage: float = 30.0       # 내려찍기 피해
@export var tail_slam_hit_delay: float = 0.25    # 내려찍기 모션이 시작되고 실제로 땅을 찍는 순간까지(초)
@export var tail_slam_duration: float = 0.7      # 내려찍기 모션 전체 시간(초)
@export var tail_slam_shake_strength: float = 16.0  # 내려찍을 때 화면 흔들림 세기(px) - 강하게
@export var tail_slam_shake_duration: float = 0.4   # 화면 흔들림 시간(초)
@export var tail_slam_launch: float = 250.0      # 맞은 플레이어가 위로 뜨는 속도 (약하게)
@export var tail_slam_stun: float = 1.0          # 맞은 플레이어가 못 움직이는 시간(초)

# ---------- 2페이즈 (체력이 일정 비율 이하가 되면 진입) ----------
@export var phase2_enabled: bool = true
@export_range(0.0, 1.0) var phase2_threshold: float = 0.5    # 체력이 이 비율 이하가 되면 2페이즈 (0.5 = 50%)
@export var phase2_animation: StringName = &"phase2"         # 변신 애니메이션 (없으면 phase2_fallback_time 동안 대기). 한 번만 재생됨
@export var phase2_fallback_time: float = 1.5                # 변신 애니메이션이 없을 때 연출 시간(초)
@export var phase2_tint: Color = Color(0.6, 0.2, 0.2)        # 2페이즈 외형 색 (어둡고 붉게)
@export var phase2_shake_strength: float = 12.0              # 변신할 때 화면 흔들림 세기(px)
@export var phase2_damage_multiplier: float = 1.5            # 2페이즈 피해 배율
@export var phase2_speed_multiplier: float = 1.5             # 2페이즈 이동/대쉬/점프 속도 배율
@export var phase2_combo_windup_time: float = 1.0            # 2페이즈 3연속 베기 시작 딜레이(초). 1페이즈는 combo_windup_time
@export var phase2_attack_cooldown: float = 0.0              # 2페이즈에서 공격이 끝난 뒤 다음 공격까지의 대기시간(초). 1페이즈는 attack_cooldown
@export var phase2_recover_multiplier: float = 0.0           # 2페이즈에서 공격 직후 굳어 있는 시간(recover_time 등)에 곱하는 배율 (0 = 딜레이 없음, 1 = 1페이즈와 같음)
@export var phase2_sound: AudioStream                        # 변신할 때 효과음
signal dim_background(duration: float)     # 배경을 서서히 어둡게 해 달라는 신호 (stage_dimmer.gd 가 받음)
signal restore_background(duration: float) # 배경을 원래대로 돌려 달라는 신호
signal phase_changed(new_phase: int)                         # 2페이즈에 진입했을 때 발생 (음악 변경 등에 연결)

# ---------- 충격파장 (2페이즈 전용, 패턴 사이클이 field_after_cycles번 끝난 뒤 사용) ----------
@export var field_enabled: bool = true
@export var field_after_cycles: int = 2          # 2페이즈에서 패턴 사이클을 이만큼 끝내면 다음은 충격파장
@export var field_ready_animation: StringName = &"field_ready"     # 한 손을 들고 에너지를 쥐는 모션 (없으면 attack_ready)
@export var field_cast_animation: StringName = &"field_cast"       # 솟아나는 공격을 내는 모션 (없으면 ranged_attack)
@export var field_charge_animation: StringName = &"field_charge"   # 마지막 공격 전 에너지를 모으는 모션 (없으면 attack_ready)
@export var field_slam_animation: StringName = &"field_slam"       # 에너지를 내려치는 모션 (없으면 attack)
@export var field_effect: PackedScene            # 플레이어 위치에서 솟아나는 이펙트 씬 (skill_effect.gd + 애니메이션 + Hitbox). 1, 2번째 공격
@export var field_big_effect: PackedScene        # 큰 범위 이펙트 씬 (skill_effect.gd + 애니메이션 + 큰 Hitbox). 3번째 공격
@export var field_effect_offset: Vector2 = Vector2.ZERO      # 솟아나는 이펙트 위치 보정 (x = 플레이어 x, y = 보스 y 기준) - 바닥에 맞추세요
@export var field_big_offset: Vector2 = Vector2.ZERO         # 큰 이펙트 위치 보정 (보스 위치 기준)
@export var field_windup_time: float = 0.6       # 손을 들고 에너지를 쥐는 시간(초)
@export var field_interval: float = 1.0          # 1번째와 2번째 공격 사이 간격(초)
@export var field_spawn_delay: float = 0.5       # 각 공격 모션이 시작되고 이펙트가 생기기까지(초)
@export var field_damage: float = 12.0           # 1, 2번째 공격 피해
@export var field_charge_time: float = 2.0       # 3번째 공격 준비 시간(초)
@export var field_slam_hit_delay: float = 0.3    # 내려치는 모션이 시작되고 실제로 타격하는 순간까지(초)
@export var field_slam_duration: float = 0.7     # 내려치는 모션 전체 시간(초)
@export var field_big_damage: float = 30.0       # 3번째(큰 범위) 공격 피해
@export var field_big_launch: float = 250.0      # 큰 공격에 맞은 플레이어가 뜨는 속도
@export var field_big_stun: float = 0.8          # 큰 공격에 맞은 플레이어가 못 움직이는 시간(초)
@export var field_big_shake_strength: float = 18.0
@export var field_big_shake_duration: float = 0.5
@export var field_dim_enabled: bool = true      # 에너지를 모을 때 배경을 어둡게 하는 연출
@export var field_restore_time: float = 0.3     # 큰 공격이 터질 때 배경이 원래대로 돌아오는 시간(초)
@export var field_recover_time: float = 0.8      # 마지막 공격 뒤 굳어 있는 시간(초)
@export var field_cast_sound: AudioStream        # 솟아나는 공격을 낼 때
@export var field_charge_sound: AudioStream      # 에너지를 모으기 시작할 때
@export var field_slam_sound: AudioStream        # 큰 공격이 터질 때

# ---------- 강화 베기 (2페이즈 전용) ----------
@export var enhanced_ready_animation: StringName = &"enhanced_ready"   # 준비 애니메이션 (없으면 attack_ready)
@export var enhanced_slash_effect: PackedScene   # 참격 이펙트 씬 (skill_effect.gd + AnimatedSprite2D + Hitbox). 아래 애니메이션 목록 중 하나를 랜덤 재생
@export var enhanced_slash_animations: Array[StringName] = [&"slash1", &"slash2", &"slash3", &"slash4", &"slash5"]  # 참격 이펙트 씬 안의 애니메이션 이름들 (매번 랜덤으로 하나 선택)
@export var enhanced_slash_scenes: Array[PackedScene] = []   # 참격을 애니메이션이 아니라 씬 5개로 나눠 만들었다면 여기에 넣기 (비어 있지 않으면 이 중 랜덤 씬을 사용)
@export var enhanced_windup_time: float = 0.5    # 준비 시간(초). 마지막 telegraph_time 동안 하얀 외곽선 예고
@export var enhanced_slash_count: int = 18       # 연속으로 베는 횟수
@export var enhanced_slash_interval: float = 0.12  # 베기와 베기 사이 간격(초). 작을수록 와바바박 빠르게
@export var enhanced_move_speed: float = 2500.0  # 베는 동안 플레이어 쪽으로 이동하는 최고 속도(px/s)
@export var enhanced_slash_radius: float = 140.0 # 참격 이펙트가 플레이어 주변 이 반경 안에서 랜덤한 위치에 나타남
@export var enhanced_damage: float = 6.0         # 베기 1회당 피해
@export var enhanced_end_delay: float = 0.2      # 마지막 베기 뒤 보스가 다시 나타나기까지(초)
@export var enhanced_recover_time: float = 0.8   # 다시 나타난 뒤 굳어 있는 시간(초)
@export var enhanced_slash_sound: AudioStream    # 베기마다 재생되는 효과음
@export var enhanced_guard_damage_ratio: float = 0.25  # 강화 베기에 한해, 플레이어가 방어 중이면 받는 피해 비율 (0.25 = 1/4). 평소 방어는 미사의 guard_damage_reduction 을 따름
@export var enhanced_dim_enabled: bool = true    # 준비할 때 배경이 서서히 어두워지는 연출 (충격파장 3번째 공격과 같음)
@export var enhanced_restore_on_start: bool = false  # true면 베기가 시작되는 순간 밝아짐 / false면 베기가 모두 끝나고 보스가 다시 나타날 때 밝아짐
@export var enhanced_restore_time: float = 0.3   # 밝아지는 데 걸리는 시간(초)

# ---------- 쥐떼 쓰나미 (마지막 패턴) ----------
# 체력이 final_health_threshold 이하가 되면, 하던 공격이 끝난 뒤 이 공격을 한 번 사용함.
# 사용하기 전까지(쥐떼를 내보내기 전까지)는 피해를 final_damage_ratio 만큼만 받고, 이 공격이 끝나기 전엔 죽지 않음.
# 준비하는 동안 구조물(final_shelter_scene, rat_shelter.gd)이 생기고, 그 안에 있으면 쥐떼(final_wave_scene, rat_tide.gd)의 피해를 받지 않음.
@export_group("쥐떼 쓰나미 (마지막 패턴)")
@export var final_enabled: bool = true
@export var final_health_threshold: float = 10.0        # 이 체력 이하가 되면 발동 (final_threshold_percent 가 켜져 있으면 최대 체력의 % 로 읽음)
@export var final_threshold_percent: bool = false       # true 면 위 값을 % 로 사용 (10 = 최대 체력의 10%)
@export_range(0.0, 1.0) var final_damage_ratio: float = 0.05  # 발동 후 쥐떼를 내보내기 전까지 받는 피해 비율 (0.05 = 5%)
@export var final_ready_animation: StringName = &"final_ready"  # 준비 자세 (없으면 attack_ready)
@export var final_cast_animation: StringName = &"final_cast"    # 쥐떼를 내보내는 모션 (없으면 ranged_attack)
@export var final_shelter_scene: PackedScene            # 준비할 때 생기는 구조물 씬 (rat_shelter.gd 를 루트에 붙임)
@export var final_wave_scene: PackedScene               # 쥐떼 쓰나미 씬 (rat_tide.gd 를 루트에 붙임)
@export var final_windup_time: float = 2.5              # 준비 시간(초). 이 동안 구조물이 생기고 플레이어가 들어갈 시간
@export var final_shelter_distance: float = 300.0       # 구조물이 플레이어 앞(보스 쪽)으로 이만큼 떨어진 곳에 생김
@export var final_shelter_offset: Vector2 = Vector2.ZERO  # 구조물 위치 보정 (x = 위치 기준, y = 보스 y 기준) - 바닥에 맞추세요
@export var final_wave_offset: Vector2 = Vector2.ZERO   # 쥐떼 y 위치 보정 (보스 y 기준). 쓰나미 높이가 화면을 덮도록 맞추세요
@export var final_wave_speed: float = 900.0             # 쥐떼가 지나가는 속도 (px/초)
@export var final_wave_margin: float = 400.0            # 화면 밖 얼마나 먼 곳에서 출발해서 반대편 밖까지 갈지
@export var final_damage: float = 8.0                   # 쥐떼에 닿아 있는 동안 한 번에 들어가는 피해 (2페이즈 배율 적용)
@export var final_tick_interval: float = 0.15           # 닿아 있는 동안 피해가 들어가는 간격(초)
@export var final_guard_damage_ratio: float = 1.0       # 방어 중 받는 비율 (1 = 방어해도 줄지 않음, -1 = 일반 방어 규칙)
@export var final_wave_end_delay: float = 0.8           # 쥐떼가 다 지나간 뒤 구조물이 사라지고 굳어 있는 시간(초)
@export var final_recover_time: float = 1.0
@export var final_dim_enabled: bool = true              # 준비하는 동안 배경을 어둡게 함
@export var final_restore_time: float = 0.3
@export var final_shake_strength: float = 8.0           # 쥐떼가 지나가는 동안 화면 흔들림 (0이면 없음)
@export var final_windup_sound: AudioStream
@export var final_release_sound: AudioStream

# ---------- 행동 패턴 (아래 패턴 중 하나가 랜덤으로 선택되어 순서대로 진행) ----------
@export var basic_when_close: bool = true        # true면 플레이어가 attack_range 안에 있을 때 새 패턴 전에 평타를 한 번 사용
@export var avoid_repeat_pattern: bool = true    # true면 같은 패턴이 연속으로 나오지 않음

# ---------- 공격 예고 (하얀 외곽선) ----------
# 색(modulate)은 건드리지 않아서 독/화상 등 상태효과 색과 겹치지 않음
@export var telegraph_enabled: bool = true
@export var telegraph_time: float = 0.4          # 공격이 나가기 이 시간(초) 전부터 하얀 외곽선이 나타남. 공격이 시작되면 사라짐
@export var telegraph_color: Color = Color(1.0, 1.0, 1.0)    # 외곽선 색
@export var telegraph_thickness: float = 3.0     # 외곽선 두께(픽셀). 스프라이트 둘레에 투명한 여백이 있어야 잘리지 않음

# ---------- 효과음 (비워 두면 소리 없음) ----------
@export var sfx_master_volume_db: float = 0.0    # 모든 효과음에 더해지는 전체 크기 (줄이려면 음수)
@export var sfx_bus: StringName = &"Master"      # 효과음이 나가는 오디오 버스
@export var telegraph_sound: AudioStream         # 외곽선이 나타날 때 (공격 예고음)
@export var slash_sound: AudioStream             # 대쉬하며 벨 때 (평타/콤보 베기마다)
@export var ranged_sound: AudioStream            # 일반 솟아오름을 휘두를 때
@export var s_sound: AudioStream                 # S! 를 휘두를 때
@export var tail_sweep_sound: AudioStream        # 꼬리 횡 휩쓸기
@export var tail_slam_sound: AudioStream         # 꼬리 내려찍기가 땅에 닿을 때
@export var jump_sound: AudioStream              # 점프로 뛰어오를 때
@export var jump_impact_sound: AudioStream       # 점프 내려찍기 착지(충격파)

# ---------- 점프 내려찍기 (중간 거리에서 쿨타임마다 사용) ----------
@export var jump_ready_animation: StringName = &"jump_ready"   # 웅크리는 준비 모션 (없으면 attack_ready)
@export var jump_up_animation: StringName = &"jump_up"         # 뛰어올라 공중에 떠 있는 모션 (없으면 attack_ready)
@export var jump_slam_animation: StringName = &"jump_slam"     # 내려찍는 모션 (없으면 attack)
@export var jump_shockwave_effect: PackedScene   # 착지할 때 주변에 퍼지는 충격파 이펙트 씬 (skill_effect.gd + 애니메이션 + Hitbox)
@export var jump_windup_time: float = 0.6        # 웅크리는 준비 시간(초)
@export var jump_height: float = 450.0           # 뛰어오르는 높이(px)
@export var jump_rise_time: float = 0.5          # 뛰어오르는 데 걸리는 시간(초). 올라가는 동안 플레이어 쪽으로도 같이 이동해서 곡선을 그림
@export var jump_hang_time: float = 0.5          # 정점 부근에서 플레이어 위치를 계속 따라가는 시간(초)
@export var jump_track_speed: float = 1100.0     # 공중에서 플레이어 쪽으로 이동하는 최고 속도(px/s)
@export var jump_lock_time: float = 0.25         # 내려찍기 직전 이 시간 동안은 위치를 고정함 (플레이어가 피할 틈)
@export var jump_slam_speed: float = 1800.0      # 내려찍는 속도(px/s)
@export var jump_slam_damage: float = 25.0       # 충격파 피해
@export var jump_slam_launch: float = 200.0      # 충격파에 맞은 플레이어가 뜨는 속도 (0이면 안 뜸)
@export var jump_slam_stun: float = 0.5          # 충격파에 맞은 플레이어가 못 움직이는 시간(초)
@export var jump_slam_shake_strength: float = 14.0   # 착지할 때 화면 흔들림 세기(px)
@export var jump_slam_shake_duration: float = 0.35
@export var jump_recover_time: float = 0.9       # 착지 후 굳어 있는 시간(초). 플레이어가 반격할 틈

# ---------- 원거리 공격 / S! ----------
@export var ranged_projectile: PackedScene      # 일반 원거리 투사체 씬 (ground_wave.gd 를 붙인 씬)
@export var s_projectile: PackedScene           # S! 투사체 씬 (ground_wave.gd, 일반보다 크고 빠르게 설정한 별도 씬)
@export var ranged_animation: StringName = &"ranged_attack"  # 무기를 휘두르는 모션 (없으면 attack)
@export var s_animation: StringName = &"s_attack"            # S! 때 무기를 휘두르는 모션 (없으면 ranged_attack)
@export var ranged_ready_animation: StringName = &"ranged_ready"  # 솟아오름 공격 전 준비 자세 (없으면 attack_ready)
@export var s_ready_animation: StringName = &"s_ready"             # S! 공격 전 준비 자세 (없으면 ranged_ready, 그것도 없으면 attack_ready)
@export var projectile_spawn_offset: Vector2 = Vector2(60, 0)  # 보스 위치 기준 투사체 시작 위치 (오른쪽을 볼 때 기준)
@export var ranged_damage: float = 8.0          # 일반 원거리 피해 (솟아오름 1번당)
@export var ranged_windup_time: float = 0.5     # 일반 원거리 대기모션 시간(초)
@export var ranged_cast_duration: float = 0.6   # 일반 원거리 휘두르는 모션 전체 시간(초)
@export var ranged_spawn_delay: float = 0.3     # 휘두르기 시작 후 투사체가 나오기까지(초)
@export var s_damage: float = 15.0              # S! 피해 (솟아오름 1번당)
@export var s_windup_time: float = 1.0          # S! 대기모션 시간(초)
@export var s_cast_duration: float = 0.8        # S! 휘두르는 모션 전체 시간(초)
@export var s_spawn_delay: float = 0.4          # S! 휘두르기 시작 후 투사체가 나오기까지(초)

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var detection_area: Area2D = $DetectionArea
@onready var status: Node = get_node_or_null("StatusEffects")  # 상태효과 매니저 (없으면 상태효과를 받지 않음)

var targets: Array[Node2D] = []
var state: State = State.IDLE
var attack_cooldown_left: float = 0.0
var attack_kind: AttackKind = AttackKind.BASIC
var attack_phase: AttackPhase = AttackPhase.WINDUP
var phase_time_left: float = 0.0
var dashes_left: int = 0
var dash_dir: float = 1.0
var dash_total: float = 0.1       # 이번 대쉬가 지속되는 전체 시간(초)
var cast_elapsed: float = 0.0     # 원거리 공격에서 휘두르기를 시작한 뒤 지난 시간
var cast_spawned: bool = false    # 이번 원거리 공격에서 투사체를 이미 만들었는지
# 패턴 목록: RANGED = 작은 솟아오름, S_RANGED = 큰 솟아오름, TAIL = 꼬리 회전(내려찍기까지), JUMP_SLAM = 점프 내려찍기, COMBO = 3연속 베기
var _patterns: Array = [
	[AttackKind.TAIL, AttackKind.RANGED, AttackKind.RANGED],                                  # 1) 꼬리 → 솟아오름 → 솟아오름
	[AttackKind.JUMP_SLAM, AttackKind.COMBO, AttackKind.S_RANGED],                            # 2) 점프 → 3연속 베기 → 큰 솟아오름
	[AttackKind.BASIC, AttackKind.TAIL, AttackKind.S_RANGED, AttackKind.JUMP_SLAM],           # 3) 평타 → 꼬리 → 큰 솟아오름 → 점프
]
# 2페이즈 패턴 목록
var _patterns_phase2: Array = [
	[AttackKind.JUMP_SLAM, AttackKind.JUMP_SLAM, AttackKind.RANGED],                          # 1) 점프 → 점프 → 솟아오름
	[AttackKind.BASIC, AttackKind.COMBO, AttackKind.COMBO, AttackKind.ENHANCED],              # 2) 1연 베기 → 3연 베기 → 3연 베기 → 강화 베기
	[AttackKind.TAIL, AttackKind.S_RANGED, AttackKind.S_RANGED],                              # 3) 꼬리 → 큰 솟아오름 → 큰 솟아오름
]
var pattern_queue: Array[AttackKind] = []  # 지금 진행 중인 패턴에서 남은 행동들
var _last_pattern: int = -1
var _filler_done: bool = false   # 패턴 사이의 평타를 이미 했는지
var _bg_dimmed: bool = false      # 지금 배경을 어둡게 한 상태인지
var _invincible: bool = false     # 강화 베기로 사라져 있는 동안 무적
var enh_slashes_left: int = 0     # 강화 베기에서 남은 베기 횟수
var field_step: int = 1           # 충격파장에서 지금 몇 번째 솟아나는 공격인지 (1, 2)
var _cycles: int = 0              # 2페이즈에서 끝낸 패턴 사이클 수
var _final_triggered: bool = false  # 쥐떼 쓰나미 조건을 이미 만족했는지 (한 번만 발동)
var _final_pending: bool = false    # 발동 대기 중: 피해가 줄어들고, 공격이 끝나면 곧바로 쥐떼 쓰나미를 씀
var _shelter: Node = null           # 지금 떠 있는 구조물
var phase: int = 1                # 현재 페이즈 (1 또는 2)
var _transition_left: float = 0.0  # 변신 연출이 끝날 때까지 남은 시간 (애니메이션이 있으면 애니메이션 종료로 끝남)
var _outline: AnimatedSprite2D = null  # 예고용 하얀 외곽선 (원본 스프라이트 위에 겹침)
var _outline_mat: ShaderMaterial = null
var _telegraphing: bool = false
var jump_target_x: float = 0.0        # 내려찍을 때 노리는 x 좌표 (공중에서 고정됨)
var health: float = 0.0
var is_engaged: bool = false      # 플레이어를 한 번이라도 감지했는지 (체력바 표시용)
var _hit_flash: HitFlash = null   # 피격 시 하얗게 번쩍이는 효과
var _anim_paused: bool = false    # 감전/빙결 때문에 애니메이션을 멈춘 상태인지


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")  # 보스 체력바(boss_health_bar.gd)가 이 그룹으로 보스를 찾음
	health = max_health
	health_changed.emit(health, max_health)
	_setup_outline()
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

	# 마지막 패턴 발동 대기 중이고 지금 아무 공격도 안 하면 바로 쥐떼 쓰나미를 시작
	if _final_pending:
		pattern_queue.clear()
		pattern_queue.append(AttackKind.FINAL)
		_start_attack(AttackKind.FINAL)
		move_and_slide()
		return

	var target := _get_closest_target()
	if target == null:
		# 감지된 플레이어가 없으면 멈추고 대기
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

	# 2) 공격 선택: 예약된 패턴의 행동을 순서대로 진행. 예약이 없으면 가까울 때 평타 한 번 → 새 패턴 뽑기
	var step: AttackKind
	if pattern_queue.is_empty():
		if basic_when_close and not _filler_done and dist <= attack_range:
			step = AttackKind.BASIC  # 가까우면 무조건 평타
		else:
			_pick_pattern()
			step = pattern_queue[0]
	else:
		step = pattern_queue[0]
	_do_step(step, dx, dist, can_attack)

	move_and_slide()


# ---------- 공격 패턴 ----------
# 패턴 하나를 랜덤으로 뽑아 대기열에 채움
func _pick_pattern() -> void:
	if phase == 2 and field_enabled and _cycles >= field_after_cycles:
		_filler_done = false
		pattern_queue.assign([AttackKind.FIELD])  # 사이클을 채웠으니 충격파장
		return
	var list: Array = _patterns_phase2 if phase == 2 else _patterns
	var idx: int = randi() % list.size()
	if avoid_repeat_pattern and list.size() > 1:
		while idx == _last_pattern:
			idx = randi() % list.size()
	_last_pattern = idx
	_filler_done = false
	pattern_queue.assign(list[idx])


# 패턴의 현재 행동을 수행: 필요한 거리까지 다가간 뒤 시작 (원거리/점프는 거리와 상관없이 바로 시작)
func _do_step(step: AttackKind, dx: float, dist: float, can_attack: bool) -> void:
	var reach: float = 0.0
	match step:
		AttackKind.BASIC, AttackKind.COMBO:
			reach = attack_range
		AttackKind.TAIL:
			reach = tail_range
		_:
			reach = INF  # RANGED, S_RANGED, JUMP_SLAM, FIELD
	if dist > reach:
		velocity.x = signf(dx) * move_speed * _speed_multiplier()  # 둔화 효과가 있으면 느려짐
		_play_or(run_animation, idle_animation)
		return
	velocity.x = 0.0
	# 근접 행동은 세로 거리도 맞아야 하고, 원거리/점프는 대기시간만 지나면 됨
	var can_start: bool = can_attack if reach != INF else attack_cooldown_left <= 0.0
	if can_start:
		_start_attack(step)
	else:
		_play(idle_animation)


func _start_attack(kind: AttackKind) -> void:
	state = State.ATTACK
	attack_kind = kind
	attack_phase = AttackPhase.WINDUP
	match kind:
		AttackKind.BASIC:
			dashes_left = 1
			phase_time_left = basic_windup_time
		AttackKind.COMBO:
			dashes_left = combo_slash_count
			phase_time_left = phase2_combo_windup_time if phase == 2 else combo_windup_time
		AttackKind.RANGED:
			phase_time_left = ranged_windup_time
		AttackKind.S_RANGED:
			phase_time_left = s_windup_time
		AttackKind.TAIL:
			phase_time_left = tail_windup_time
		AttackKind.JUMP_SLAM:
			phase_time_left = jump_windup_time
		AttackKind.FIELD:
			phase_time_left = field_windup_time
		AttackKind.ENHANCED:
			phase_time_left = enhanced_windup_time
			if enhanced_dim_enabled:
				_bg_dimmed = true
				dim_background.emit(enhanced_windup_time)  # 준비하는 동안 서서히 어두워짐
		AttackKind.FINAL:
			phase_time_left = final_windup_time
			_play_sfx(final_windup_sound)
			_spawn_final_shelter()
			if final_dim_enabled:
				_bg_dimmed = true
				dim_background.emit(final_windup_time)
	velocity.x = 0.0
	if kind == AttackKind.TAIL:
		_play_or(tail_spin_animation, windup_animation)  # 회전하는 준비 모션
	elif kind == AttackKind.JUMP_SLAM:
		_play_or(jump_ready_animation, windup_animation)  # 웅크리는 준비 모션
	elif kind == AttackKind.FIELD:
		_play_or(field_ready_animation, windup_animation)  # 한 손을 들고 에너지를 쥐는 모션
	elif kind == AttackKind.ENHANCED:
		_play_or(enhanced_ready_animation, windup_animation)  # 강화 베기 준비 자세
	elif kind == AttackKind.FINAL:
		_play_or(final_ready_animation, windup_animation)  # 쥐떼 쓰나미 준비 자세
	elif kind == AttackKind.RANGED:
		_play_or(ranged_ready_animation, windup_animation)  # 솟아오름 준비 자세
	elif kind == AttackKind.S_RANGED:
		var ready_anim: StringName = s_ready_animation
		if not anim.sprite_frames.has_animation(ready_anim):
			ready_anim = ranged_ready_animation
		_play_or(ready_anim, windup_animation)  # S! 준비 자세
	else:
		_play_or(windup_animation, idle_animation)


func _is_ranged_attack() -> bool:
	return attack_kind == AttackKind.RANGED or attack_kind == AttackKind.S_RANGED


func _attack_state(delta: float) -> void:
	phase_time_left -= delta
	# 공격이 나가기 직전(대기모션/베기 사이 간격/점프 정점)에는 하얀 외곽선으로 예고
	var warn: bool = (attack_phase == AttackPhase.WINDUP or attack_phase == AttackPhase.GAP or attack_phase == AttackPhase.JUMP_HOVER \
			or attack_phase == AttackPhase.FIELD_CHARGE) and phase_time_left <= telegraph_time
	if attack_phase == AttackPhase.FIELD_CAST and field_step >= 2 and not cast_spawned:
		warn = cast_elapsed >= field_spawn_delay - telegraph_time  # 2번째 솟아나는 공격도 직전에 예고
	_set_telegraph(warn)
	match attack_phase:
		AttackPhase.WINDUP:
			# 대기모션: 제자리에서 플레이어 쪽을 계속 바라봄. 끝나면 대쉬(근접) 또는 휘두르기(원거리) 시작
			velocity.x = 0.0
			_face_target()
			if phase_time_left <= 0.0:
				if attack_kind == AttackKind.TAIL:
					_start_tail_sweep()
				elif attack_kind == AttackKind.JUMP_SLAM:
					_start_jump_rise()
				elif attack_kind == AttackKind.FIELD:
					_start_field_cast(1)
				elif attack_kind == AttackKind.ENHANCED:
					_start_enhanced_slash()
				elif attack_kind == AttackKind.FINAL:
					_start_final_wave()
				elif _is_ranged_attack():
					_start_cast()
				else:
					_start_dash()
		AttackPhase.DASH:
			var slide: float = pow(clampf(phase_time_left / dash_total, 0.0, 1.0), dash_slide_power)
			velocity.x = dash_dir * dash_speed * _phase_speed() * slide  # 빠르게 출발해서 점점 느려지며 미끄러지듯 멈춤
			if phase_time_left <= 0.0:
				velocity.x = 0.0
				dashes_left -= 1
				if dashes_left > 0:
					# 콤보: 잠깐 쉬었다가 다시 플레이어를 조준해서 다음 베기
					attack_phase = AttackPhase.GAP
					phase_time_left = combo_gap
					_play_or(windup_animation, idle_animation)  # 다음 베기를 준비하는 동안에도 준비 동작 유지
				else:
					attack_phase = AttackPhase.RECOVER
					phase_time_left = _recover(recover_time)
					_play(idle_animation)
		AttackPhase.GAP:
			velocity.x = 0.0
			_face_target()
			if phase_time_left <= 0.0:
				if attack_kind == AttackKind.TAIL:
					_start_tail_slam()  # 꼬리 공격: 휩쓸기 후 간격이 지나면 내려찍기
				else:
					_start_dash()
		AttackPhase.CAST:
			# 무기를 휘두르는 모션: spawn_delay가 지나면 투사체 생성
			velocity.x = 0.0
			cast_elapsed += delta
			var spawn_delay: float = s_spawn_delay if attack_kind == AttackKind.S_RANGED else ranged_spawn_delay
			if not cast_spawned and cast_elapsed >= spawn_delay:
				cast_spawned = true
				_spawn_ground_wave()
			if phase_time_left <= 0.0:
				if not cast_spawned:
					cast_spawned = true
					_spawn_ground_wave()
				attack_phase = AttackPhase.RECOVER
				phase_time_left = _recover(recover_time)
				_play(idle_animation)
		AttackPhase.TAIL_SWEEP:
			# 꼬리로 횡 휩쓸기 모션이 끝나면 내려찍기 전 간격(tail_slam_delay)을 기다림
			velocity.x = 0.0
			if phase_time_left <= 0.0:
				attack_phase = AttackPhase.GAP
				phase_time_left = tail_slam_delay
				_play_or(tail_spin_animation, windup_animation)  # 내려찍기를 준비하는 자세
		AttackPhase.TAIL_SLAM:
			# 내려찍기 모션: 땅을 찍는 순간(tail_slam_hit_delay)에 판정, 화면 흔들림이 나옴
			velocity.x = 0.0
			cast_elapsed += delta
			if not cast_spawned and cast_elapsed >= tail_slam_hit_delay:
				cast_spawned = true
				_slam_impact()
			if phase_time_left <= 0.0:
				if not cast_spawned:
					cast_spawned = true
					_slam_impact()
				attack_phase = AttackPhase.RECOVER
				phase_time_left = _recover(recover_time)
				_play(idle_animation)
		AttackPhase.JUMP_RISE:
			# 위로 뛰어오르면서 동시에 플레이어 쪽으로 이동 (곡선). 위로 오르는 속도는 정점에서 0이 되도록 점점 느려짐
			_track_player_x()
			velocity.y = -2.0 * jump_height / maxf(jump_rise_time, 0.05) * clampf(phase_time_left / maxf(jump_rise_time, 0.05), 0.0, 1.0)
			if phase_time_left <= 0.0:
				attack_phase = AttackPhase.JUMP_HOVER
				phase_time_left = jump_hang_time
				velocity.y = 0.0
				_play_or(jump_up_animation, windup_animation)
		AttackPhase.JUMP_HOVER:
			# 공중에서 플레이어 위로 이동. 마지막 jump_lock_time 동안은 멈춰서 위치를 고정함 (피할 틈)
			velocity.y = 0.0
			if phase_time_left > jump_lock_time:
				_track_player_x()
			else:
				velocity.x = 0.0
			if phase_time_left <= 0.0:
				_start_jump_fall()
		AttackPhase.JUMP_FALL:
			# 고정된 x 위치를 향해 빠르게 내려찍음. 땅에 닿으면 충격파
			velocity.y = jump_slam_speed * _phase_speed()
			velocity.x = clampf((jump_target_x - global_position.x) * 10.0, -jump_track_speed * _phase_speed(), jump_track_speed * _phase_speed())
			if is_on_floor() or phase_time_left <= 0.0:
				_jump_impact()
		AttackPhase.FIELD_CAST:
			# 솟아나는 공격 모션: field_spawn_delay 뒤 플레이어 위치에 이펙트 생성. 1번째와 2번째는 field_interval 간격
			velocity.x = 0.0
			cast_elapsed += delta
			if not cast_spawned and cast_elapsed >= field_spawn_delay:
				cast_spawned = true
				_spawn_field_eruption()
			if phase_time_left <= 0.0:
				if not cast_spawned:
					cast_spawned = true
					_spawn_field_eruption()
				if field_step < 2:
					_start_field_cast(field_step + 1)
				else:
					_start_field_charge()
		AttackPhase.FIELD_CHARGE:
			# 에너지를 모으는 동안 플레이어 쪽을 바라봄. 끝나면 내려침
			velocity.x = 0.0
			_face_target()
			if phase_time_left <= 0.0:
				_start_field_slam()
		AttackPhase.FIELD_SLAM:
			velocity.x = 0.0
			cast_elapsed += delta
			if not cast_spawned and cast_elapsed >= field_slam_hit_delay:
				cast_spawned = true
				_field_big_impact()
			if phase_time_left <= 0.0:
				if not cast_spawned:
					cast_spawned = true
					_field_big_impact()
				attack_phase = AttackPhase.RECOVER
				phase_time_left = _recover(field_recover_time)
				_play(idle_animation)
		AttackPhase.ENH_SLASH:
			# 보스는 보이지 않고 플레이어 쪽으로 빠르게 이동하며, 간격마다 참격 이펙트를 하나씩 만듦
			_enhanced_move()
			if phase_time_left <= 0.0:
				if enh_slashes_left > 0:
					_enhanced_slash_once()
				else:
					_end_enhanced_slash()
		AttackPhase.FINAL_WAVE:
			# 쥐떼가 화면을 지나가는 동안 제자리에서 기다림. 다 지나가면 구조물이 사라지고 잠깐 굳어 있음
			velocity.x = 0.0
			if phase_time_left <= 0.0:
				_dismiss_shelter()
				attack_phase = AttackPhase.RECOVER
				phase_time_left = final_recover_time
				_play(idle_animation)
		AttackPhase.RECOVER:
			velocity.x = 0.0
			if phase_time_left <= 0.0:
				_finish_attack()


# 플레이어 쪽으로 방향을 정하고 대쉬하며 벰
func _start_dash() -> void:
	var target := _get_closest_target()
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		dash_dir = signf(dx) if dx != 0.0 else _facing_dir()
	else:
		dash_dir = _facing_dir()  # 플레이어를 놓쳤으면 바라보던 방향으로 대쉬
	_set_facing(dash_dir)
	attack_phase = AttackPhase.DASH
	# 출발 속도(dash_speed)에서 점점 느려져 0이 되는 동안 항상 dash_distance만큼 이동하도록 시간을 계산
	# (플레이어 위치와 상관없이 매번 같은 거리/시간이라 패턴을 읽기 쉬움)
	dash_total = maxf(dash_distance * (dash_slide_power + 1.0) / maxf(dash_speed * _phase_speed(), 1.0), 0.05)
	phase_time_left = dash_total
	_play_restart(attack_animation)
	_play_sfx(slash_sound)
	_spawn_slash(combo_damage if attack_kind == AttackKind.COMBO else attack_damage)


# 원거리 공격: 무기를 휘두르는 모션 시작 (S!는 s_animation, 없으면 ranged_animation, 그것도 없으면 attack)
func _start_cast() -> void:
	var is_s: bool = attack_kind == AttackKind.S_RANGED
	attack_phase = AttackPhase.CAST
	cast_elapsed = 0.0
	cast_spawned = false
	phase_time_left = s_cast_duration if is_s else ranged_cast_duration
	_face_target()
	var swing: StringName = s_animation if (is_s and anim.sprite_frames.has_animation(s_animation)) else ranged_animation
	if not anim.sprite_frames.has_animation(swing):
		swing = attack_animation
	_play_restart(swing)
	_play_sfx(s_sound if is_s else ranged_sound)


func _finish_attack() -> void:
	if not pattern_queue.is_empty() and pattern_queue[0] == attack_kind:
		pattern_queue.pop_front()  # 패턴의 이번 행동 완료 → 다음 행동으로
		if pattern_queue.is_empty():  # 패턴 하나(사이클)가 끝남
			if attack_kind == AttackKind.FIELD:
				_cycles = 0
			elif attack_kind == AttackKind.FINAL:
				pass  # 마지막 패턴은 사이클 횟수에 넣지 않음
			elif phase == 2:
				_cycles += 1
	elif pattern_queue.is_empty():
		_filler_done = true  # 패턴 사이에 끼운 평타가 끝남 → 다음엔 새 패턴
	anim.visible = true  # 강화 베기 도중에 끊겨도 보스는 반드시 다시 보이게
	_invincible = false
	_dismiss_shelter()
	attack_cooldown_left = _post_attack_cooldown()
	_restore_bg(field_restore_time)  # 혹시 도중에 끊겼어도 배경은 반드시 복구
	_set_telegraph(false)
	state = State.IDLE


# 꼬리 공격 1단계: 회전한 뒤 꼬리로 횡으로 한 번 휩쓸기 (피해 tail_sweep_damage)
func _start_tail_sweep() -> void:
	attack_phase = AttackPhase.TAIL_SWEEP
	phase_time_left = tail_sweep_duration
	_face_target()
	_play_restart(tail_sweep_animation if anim.sprite_frames.has_animation(tail_sweep_animation) else attack_animation)
	_play_sfx(tail_sweep_sound)
	_spawn_tail_effect(tail_sweep_effect, tail_sweep_damage, {})


# 꼬리 공격 2단계: 꼬리로 내려찍기. 땅을 찍는 순간 _slam_impact()가 판정과 연출을 만듦
func _start_tail_slam() -> void:
	attack_phase = AttackPhase.TAIL_SLAM
	phase_time_left = tail_slam_duration
	cast_elapsed = 0.0
	cast_spawned = false
	_face_target()
	_play_restart(tail_slam_animation if anim.sprite_frames.has_animation(tail_slam_animation) else attack_animation)


# 내려찍는 순간: 판정 생성(맞으면 위로 뜨고 잠깐 못 움직임) + 강한 화면 흔들림과 게임패드 진동
func _slam_impact() -> void:
	_play_sfx(tail_slam_sound)
	_spawn_tail_effect(tail_slam_effect, tail_slam_damage, {"launch": tail_slam_launch, "stun": tail_slam_stun})
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method("shake"):
		cam.shake(tail_slam_shake_strength, tail_slam_shake_duration)
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, 0.6, 1.0, 0.3)


# 공중에서 플레이어의 x 위치로 부드럽게 이동 (최고 속도 jump_track_speed). 내려찍을 목표 x 도 갱신
func _track_player_x() -> void:
	var t := _get_closest_target()
	if t == null:
		velocity.x = 0.0
		return
	var dx: float = t.global_position.x - global_position.x
	velocity.x = clampf(dx * 8.0, -jump_track_speed * _phase_speed(), jump_track_speed * _phase_speed())
	_set_facing(dx)
	jump_target_x = t.global_position.x


const OUTLINE_SHADER := "shader_type canvas_item;\nuniform vec4 line_color : source_color = vec4(1.0);\nuniform float thickness = 3.0;\nvoid fragment() {\n\tfloat a = texture(TEXTURE, UV).a;\n\tvec2 px = TEXTURE_PIXEL_SIZE * thickness;\n\tfloat n = 0.0;\n\tn = max(n, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);\n\tn = max(n, texture(TEXTURE, UV - vec2(px.x, 0.0)).a);\n\tn = max(n, texture(TEXTURE, UV + vec2(0.0, px.y)).a);\n\tn = max(n, texture(TEXTURE, UV - vec2(0.0, px.y)).a);\n\tn = max(n, texture(TEXTURE, UV + px).a);\n\tn = max(n, texture(TEXTURE, UV - px).a);\n\tn = max(n, texture(TEXTURE, UV + vec2(px.x, -px.y)).a);\n\tn = max(n, texture(TEXTURE, UV + vec2(-px.x, px.y)).a);\n\tCOLOR = vec4(line_color.rgb, line_color.a * n * (1.0 - a));\n}\n"


# 예고용 외곽선 스프라이트를 만들어 원본 스프라이트의 자식으로 붙임 (평소엔 숨김)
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


# 충격파장: n번째 솟아나는 공격 모션 시작
func _start_field_cast(step: int) -> void:
	field_step = step
	attack_phase = AttackPhase.FIELD_CAST
	phase_time_left = field_interval
	cast_elapsed = 0.0
	cast_spawned = false
	_face_target()
	var a: StringName = field_cast_animation
	if not anim.sprite_frames.has_animation(a):
		a = ranged_animation if anim.sprite_frames.has_animation(ranged_animation) else attack_animation
	_play_restart(a)
	_play_sfx(field_cast_sound)


# 충격파장: 플레이어가 서 있는 위치(x)에서 이펙트가 솟아남
func _spawn_field_eruption() -> void:
	if field_effect == null:
		return  # 이펙트 씬이 아직 없으면 모션만 실행
	var t := _get_closest_target()
	var x: float = t.global_position.x if t != null else global_position.x
	var effect := field_effect.instantiate()
	if "damage" in effect:
		effect.damage = field_damage * _phase_damage()
	if "target_group" in effect:
		effect.target_group = player_group
	get_parent().add_child(effect)
	if effect is Node2D:
		effect.global_position = Vector2(x, global_position.y) + field_effect_offset


# 충격파장: 3번째 공격 준비 (에너지를 모음)
func _start_field_charge() -> void:
	attack_phase = AttackPhase.FIELD_CHARGE
	phase_time_left = field_charge_time
	_play_or(field_charge_animation, windup_animation)
	_play_sfx(field_charge_sound)
	if field_dim_enabled:
		_bg_dimmed = true
		dim_background.emit(field_charge_time)  # 모으는 시간 동안 서서히 어두워짐


# 배경이 어두워진 상태면 duration 초 안에 원래대로 돌리라는 신호를 보냄
func _restore_bg(duration: float) -> void:
	if _bg_dimmed:
		_bg_dimmed = false
		restore_background.emit(duration)


# 충격파장: 손의 에너지를 내려침
func _start_field_slam() -> void:
	attack_phase = AttackPhase.FIELD_SLAM
	phase_time_left = field_slam_duration
	cast_elapsed = 0.0
	cast_spawned = false
	_face_target()
	_play_restart(field_slam_animation if anim.sprite_frames.has_animation(field_slam_animation) else attack_animation)


# 내려치는 순간: 큰 범위 이펙트 + 강한 화면 흔들림과 진동
func _field_big_impact() -> void:
	_restore_bg(field_restore_time)
	_play_sfx(field_slam_sound)
	if field_big_effect != null:
		var effect := field_big_effect.instantiate()
		if "damage" in effect:
			effect.damage = field_big_damage * _phase_damage()
		if "target_group" in effect:
			effect.target_group = player_group
		if "on_hit_reaction" in effect:
			effect.on_hit_reaction = {"launch": field_big_launch, "stun": field_big_stun}
		get_parent().add_child(effect)
		if effect is Node2D:
			effect.global_position = global_position + field_big_offset
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method("shake"):
		cam.shake(field_big_shake_strength, field_big_shake_duration)
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, 0.6, 1.0, 0.35)


# 강화 베기 시작: 보스가 사라지고 연속 베기 단계로 들어감 (첫 베기는 바로)
func _start_enhanced_slash() -> void:
	attack_phase = AttackPhase.ENH_SLASH
	enh_slashes_left = maxi(enhanced_slash_count, 1)
	anim.visible = false  # 보스는 보이지 않고 참격 이펙트만 보임
	if enhanced_restore_on_start:
		_restore_bg(enhanced_restore_time)
	_invincible = true    # 사라져 있는 동안 무적
	_enhanced_slash_once()


# 베기 한 번: 랜덤 참격 이펙트를 플레이어 주변에 만들고, 다음 베기까지 간격을 둠
func _enhanced_slash_once() -> void:
	enh_slashes_left -= 1
	phase_time_left = enhanced_slash_interval if enh_slashes_left > 0 else enhanced_end_delay
	_play_sfx(enhanced_slash_sound)
	var scene: PackedScene = enhanced_slash_effect
	if not enhanced_slash_scenes.is_empty():
		scene = enhanced_slash_scenes[randi() % enhanced_slash_scenes.size()]
	if scene == null:
		return  # 참격 씬이 아직 없으면 이동만 함
	var t := _get_closest_target()
	var center: Vector2 = t.global_position if t != null else global_position
	var effect := scene.instantiate()
	if "damage" in effect:
		effect.damage = enhanced_damage * _phase_damage()
	if "target_group" in effect:
		effect.target_group = player_group
	if "guard_damage_ratio" in effect:
		effect.guard_damage_ratio = enhanced_guard_damage_ratio  # 방어 중이면 이 비율만 피해
	if "effect_animation" in effect and enhanced_slash_scenes.is_empty() and not enhanced_slash_animations.is_empty():
		effect.effect_animation = enhanced_slash_animations[randi() % enhanced_slash_animations.size()]  # 랜덤 참격 애니메이션
	get_parent().add_child(effect)
	if effect is Node2D:
		var offset := Vector2.from_angle(randf() * TAU) * randf() * enhanced_slash_radius
		effect.global_position = center + offset
		effect.rotation = randf() * TAU  # 랜덤 회전


# 베는 동안 (보이지 않는) 보스가 플레이어 쪽으로 빠르게 이동
func _enhanced_move() -> void:
	var t := _get_closest_target()
	if t == null or enh_slashes_left <= 0:
		velocity.x = 0.0
		return
	var dx: float = t.global_position.x - global_position.x
	var max_speed: float = enhanced_move_speed * _phase_speed()
	velocity.x = clampf(dx / maxf(enhanced_slash_interval, 0.02), -max_speed, max_speed)
	_set_facing(dx)


# 마지막 베기 뒤: 보스가 다시 나타나고 잠깐 굳어 있음
func _end_enhanced_slash() -> void:
	velocity.x = 0.0
	anim.visible = true
	_invincible = false
	_restore_bg(enhanced_restore_time)  # 베기가 모두 끝나면 밝아짐
	attack_phase = AttackPhase.RECOVER
	phase_time_left = _recover(enhanced_recover_time)
	_play(idle_animation)


# ---------- 쥐떼 쓰나미 ----------
# 쥐떼가 가는 방향: 보스에서 플레이어 쪽 (플레이어가 없으면 보던 방향)
func _final_dir() -> float:
	var t := _get_closest_target()
	if t != null:
		var dx: float = t.global_position.x - global_position.x
		if dx != 0.0:
			return signf(dx)
	return _facing_dir()


# 준비 시작: 플레이어와 보스 사이(플레이어 앞)에 구조물을 만듦
func _spawn_final_shelter() -> void:
	_dismiss_shelter()
	if final_shelter_scene == null:
		return
	var dir: float = _final_dir()
	var t := _get_closest_target()
	var x: float
	if t != null:
		var dist: float = minf(final_shelter_distance, absf(t.global_position.x - global_position.x))
		x = t.global_position.x - dir * dist
	else:
		x = global_position.x + dir * final_shelter_distance
	_shelter = final_shelter_scene.instantiate()
	get_parent().add_child(_shelter)
	if _shelter is Node2D:
		_shelter.global_position = Vector2(x, global_position.y) + final_shelter_offset


func _dismiss_shelter() -> void:
	if is_instance_valid(_shelter):
		if _shelter.has_method("disappear"):
			_shelter.disappear()
		else:
			_shelter.queue_free()
	_shelter = null


# 준비가 끝남: 쥐떼를 내보냄. 이 순간부터 피해 감소가 풀림
func _start_final_wave() -> void:
	attack_phase = AttackPhase.FINAL_WAVE
	_final_pending = false
	_restore_bg(final_restore_time)
	_face_target()
	var a: StringName = final_cast_animation
	if not anim.sprite_frames.has_animation(a):
		a = ranged_animation if anim.sprite_frames.has_animation(ranged_animation) else attack_animation
	_play_restart(a)
	_play_sfx(final_release_sound)
	var travel_time: float = _spawn_rat_tide()
	phase_time_left = travel_time + final_wave_end_delay
	if final_shake_strength > 0.0:
		var cam := get_viewport().get_camera_2d()
		if cam != null and cam.has_method("shake"):
			cam.shake(final_shake_strength, travel_time)


# 화면 한쪽 밖에서 반대쪽 밖까지 가는 쥐떼를 만들고, 지나가는 데 걸리는 시간을 돌려줌
func _spawn_rat_tide() -> float:
	var dir: float = _final_dir()
	var center_x: float = global_position.x
	var half_w: float = 1000.0
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		center_x = cam.get_screen_center_position().x
		half_w = get_viewport_rect().size.x / maxf(cam.zoom.x, 0.01) * 0.5
	var start_x: float = center_x - dir * (half_w + final_wave_margin)
	var end_x: float = center_x + dir * (half_w + final_wave_margin)
	var speed: float = maxf(final_wave_speed * _phase_speed(), 1.0)
	var travel_time: float = absf(end_x - start_x) / speed
	if final_wave_scene == null:
		return travel_time  # 쥐떼 씬이 아직 없으면 모션과 시간만 진행
	var wave := final_wave_scene.instantiate()
	if "direction" in wave:
		wave.direction = dir
	if "end_x" in wave:
		wave.end_x = end_x
	if "speed" in wave:
		wave.speed = speed
	if "damage" in wave:
		wave.damage = final_damage * _phase_damage()
	if "tick_interval" in wave:
		wave.tick_interval = final_tick_interval
	if "target_group" in wave:
		wave.target_group = player_group
	if "guard_damage_ratio" in wave:
		wave.guard_damage_ratio = final_guard_damage_ratio
	get_parent().add_child(wave)
	if wave is Node2D:
		wave.global_position = Vector2(start_x, global_position.y) + final_wave_offset
	return travel_time


# 점프 내려찍기 1단계: 위로 뛰어오름
func _start_jump_rise() -> void:
	attack_phase = AttackPhase.JUMP_RISE
	phase_time_left = jump_rise_time
	_play_or(jump_up_animation, windup_animation)
	_play_sfx(jump_sound)


# 점프 내려찍기 3단계: 공중에서 고정한 위치를 향해 수직으로 내려꽂음
func _start_jump_fall() -> void:
	attack_phase = AttackPhase.JUMP_FALL
	phase_time_left = 2.5  # 안전장치: 바닥에 못 닿아도 이 시간이 지나면 강제로 착지 처리
	_play_restart(jump_slam_animation if anim.sprite_frames.has_animation(jump_slam_animation) else attack_animation)


# 착지: 충격파 생성 + 강한 화면 흔들림 + 게임패드 진동. 이후 jump_recover_time 동안 굳어 있음
func _jump_impact() -> void:
	velocity = Vector2.ZERO
	_play_sfx(jump_impact_sound)
	_spawn_tail_effect(jump_shockwave_effect, jump_slam_damage, {"launch": jump_slam_launch, "stun": jump_slam_stun})
	var cam := get_viewport().get_camera_2d()
	if cam != null and cam.has_method("shake"):
		cam.shake(jump_slam_shake_strength, jump_slam_shake_duration)
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, 0.5, 0.9, 0.25)
	attack_phase = AttackPhase.RECOVER
	phase_time_left = _recover(jump_recover_time)
	_play(idle_animation)


# 꼬리 공격 이펙트 씬 생성. reaction 은 맞은 플레이어에게 줄 반응({"launch": ..., "stun": ...})
func _spawn_tail_effect(scene: PackedScene, damage: float, reaction: Dictionary) -> void:
	if scene == null:
		return  # 이펙트 씬이 아직 없으면 모션과 화면 흔들림만 실행
	var effect := scene.instantiate()
	if "damage" in effect:
		effect.damage = damage * _phase_damage()
	if "target_group" in effect:
		effect.target_group = player_group
	if "on_hit_reaction" in effect:
		effect.on_hit_reaction = reaction
	add_child(effect)
	if effect is Node2D:
		effect.scale.x *= _facing_dir()


# 참격 이펙트 씬을 보스의 자식으로 생성 (대쉬하는 동안 보스를 따라다니고, 바라보는 방향에 맞춰 좌우 반전)
func _spawn_slash(damage: float) -> void:
	if slash_effect == null:
		return  # 참격 씬이 아직 없으면 공격 애니메이션과 대쉬만 실행
	var effect := slash_effect.instantiate()
	if "damage" in effect:
		effect.damage = damage * _phase_damage()
	if "target_group" in effect:
		effect.target_group = player_group  # 플레이어에게만 피해를 줌 (플레이어의 take_damage 호출)
	add_child(effect)
	if effect is Node2D:
		effect.scale.x *= _facing_dir()  # 씬에서 정해 둔 크기는 유지하고 방향만 뒤집음


# 땅 솟아오름 투사체를 플레이어 쪽으로 발사. 투사체는 보스의 자식이 아니라 부모(메인 씬)에 생성함
# 일반(RANGED)과 S!(S_RANGED)는 서로 다른 씬을 사용
func _spawn_ground_wave() -> void:
	var is_s: bool = attack_kind == AttackKind.S_RANGED
	var scene: PackedScene = s_projectile if is_s else ranged_projectile
	if scene == null:
		return  # 투사체 씬이 아직 없으면 휘두르는 모션만 실행
	var dir: float = _facing_dir()
	var target := _get_closest_target()
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		if dx != 0.0:
			dir = signf(dx)
	_set_facing(dir)

	var wave := scene.instantiate()
	if "damage" in wave:
		wave.damage = (s_damage if is_s else ranged_damage) * _phase_damage()
	if "direction" in wave:
		wave.direction = dir
	if "target_group" in wave:
		wave.target_group = player_group
	get_parent().add_child(wave)
	if wave is Node2D:
		wave.global_position = global_position + Vector2(projectile_spawn_offset.x * dir, projectile_spawn_offset.y)


# ---------- 피해 / 상태효과 ----------
# 피해를 받음 (플레이어의 공격 이펙트/투사체, 상태효과의 지속 피해가 호출). 체력이 바뀌면 health_changed로 체력바가 갱신됨
# kind: 피해 종류 (&"normal", &"poison", &"burn" 등). 피해 숫자의 색을 정하는 데 쓰임
func take_damage(amount: float, kind: StringName = &"normal") -> void:
	if state == State.DEAD or state == State.TRANSITION or _invincible:
		return  # 죽었거나, 변신 중이거나, 강화 베기로 사라져 있는 동안은 피해를 받지 않음
	if status != null and status.has_method("damage_taken_multiplier"):
		amount *= status.damage_taken_multiplier()  # 약화(맹독주사기) 상태면 받는 모든 피해 증가
	if kind == &"normal" and amount > 0.0:
		# 직접 공격에만: 어둠이면 고정 피해 증가, 그 뒤 아이템(나무도끼)의 추가 피해가 가장 마지막으로 더해짐
		if status != null and status.has_method("flat_damage_taken"):
			amount += status.flat_damage_taken()
		var im := get_node_or_null("/root/ItemManager")
		if im != null and im.has_method("get_final_flat_damage"):
			amount += im.get_final_flat_damage()
	var lowest: float = 0.0
	if _final_pending:
		amount *= final_damage_ratio  # 마지막 패턴을 쓰기 전까지는 피해를 조금만 받음
		lowest = minf(1.0, health)    # 그리고 쥐떼 쓰나미를 쓰기 전에는 죽지 않음
	health = clamp(health - amount, lowest, max_health)
	health_changed.emit(health, max_health)
	_show_damage_number(amount, kind)
	_on_hit_feedback(kind)
	if health <= 0.0:
		_die()
	elif final_enabled and not _final_triggered and health <= _final_threshold():
		_final_triggered = true
		_final_pending = true  # 지금 하는 공격이 끝나면 곧바로 쥐떼 쓰나미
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


func _final_threshold() -> float:
	return max_health * final_health_threshold / 100.0 if final_threshold_percent else final_health_threshold


func _speed_multiplier() -> float:
	return (status.speed_multiplier() if status != null else 1.0) * _phase_speed()


# 페이즈에 따른 속도 / 피해 배율
func _phase_speed() -> float:
	return phase2_speed_multiplier if phase == 2 else 1.0


# 공격이 끝난 뒤 다음 공격까지의 대기시간 (2페이즈는 phase2_attack_cooldown)
func _post_attack_cooldown() -> float:
	return phase2_attack_cooldown if phase == 2 else attack_cooldown


# 공격 직후 굳어 있는 시간 (2페이즈는 phase2_recover_multiplier 배)
func _recover(t: float) -> float:
	return t * phase2_recover_multiplier if phase == 2 else t


func _phase_damage() -> float:
	return phase2_damage_multiplier if phase == 2 else 1.0


# 2페이즈 진입: 하던 공격을 끊고 변신 연출 → 끝나면 어둡고 붉은 외형으로 강화된 패턴 시작
func _enter_phase2() -> void:
	phase = 2
	_cycles = 0
	_last_pattern = -1  # 1페이즈 패턴 번호와 섞이지 않게 초기화
	state = State.TRANSITION
	_set_telegraph(false)
	pattern_queue.clear()
	_filler_done = false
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
	_final_pending = false
	_dismiss_shelter()
	_restore_bg(field_restore_time)
	_set_telegraph(false)
	velocity.x = 0.0
	targets.clear()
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


# 가장 가까운 플레이어 쪽을 바라봄 (없으면 그대로)
func _face_target() -> void:
	var target := _get_closest_target()
	if target != null:
		_set_facing(target.global_position.x - global_position.x)


# 바라보는 방향: 오른쪽이면 1, 왼쪽이면 -1
func _facing_dir() -> float:
	var looking_left: bool = anim.flip_h if sprite_faces_right else not anim.flip_h
	return -1.0 if looking_left else 1.0


# 감지 범위 안의 플레이어 중 가장 가까운 대상
func _get_closest_target() -> Node2D:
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


# 에디터에서 연결된 시그널 함수
func _on_detection_area_body_entered(body: Node2D) -> void:
	if body.is_in_group(player_group) and not targets.has(body):
		targets.append(body)
		if not is_engaged and state != State.DEAD:
			is_engaged = true
			engaged.emit()  # 처음 감지: 체력바 표시


func _on_detection_area_body_exited(body: Node2D) -> void:
	targets.erase(body)
