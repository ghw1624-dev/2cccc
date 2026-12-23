class_name ItemData
extends Resource
# 아이템 한 종류의 정보 (Godot 4.x)
#
# 만드는 법: 파일 시스템에서 res://items/ 폴더를 만들고, 우클릭 > 새로 만들기 > 리소스 > ItemData 를 골라
#           .tres 파일을 만든 뒤 인스펙터에서 값을 채우세요. 이 폴더의 ItemData 는 item_manager.gd 가 자동으로 읽어요.
#
# 아이템 종류(kind)
#   STAT       : 패시브. 가지고 있는 것만으로 최대 체력, 공격력, 이동속도가 늘어남
#   ELEMENT    : 속성 부여. 플레이어의 공격이 맞은 적에게 상태효과(화상, 감전, 빙결, 독)를 검
#   TRIGGER    : 조건 발동. 조건을 만족하면 특수공격이 자동으로 발동함
#   CONSUMABLE : 사용형. 1~4 키로 직접 사용 (체력 회복, 스택 획득)

enum Kind { STAT, ELEMENT, TRIGGER, CONSUMABLE }
enum TriggerCondition {
	HEALTH_BELOW,     # 체력이 일정 비율 이하가 되면 (trigger_value = 비율, 0.3 = 30%)
	ON_PARRY,         # 패링에 성공할 때마다
	EVERY_N_ATTACKS,  # 기본 공격을 N번 할 때마다 (trigger_value = N)
}
enum ConsumableEffect { HEAL, ADD_STACK }

@export var id: StringName = &""            # 고유 이름 (비우면 파일 이름을 사용)
@export var display_name: String = ""       # 화면에 보이는 이름
@export_multiline var description: String = ""
@export var icon: Texture2D                 # 직접 그린 아이콘
@export var kind: Kind = Kind.STAT                 # 대표 종류 (선택 화면 분류 등에 사용)
@export var extra_kinds: Array[Kind] = []           # 함께 적용할 종류. 여러 효과를 합친 시너지 아이템용 (예: kind=STAT, extra_kinds=[ELEMENT, TRIGGER])

@export_group("패시브 능력치 (STAT)")
@export var bonus_max_health: float = 0.0           # 최대 체력 증가량
@export var damage_bonus_percent: float = 0.0       # 공격력 증가 % (10 = +10%)
@export var move_speed_bonus_percent: float = 0.0   # 이동속도 증가 %

@export_group("독 강화 (아무 종류에나 가능)")
@export_range(0.0, 2.0) var poison_leech_ratio: float = 0.0  # 적이 독 피해를 입을 때, 그 피해의 이 비율만큼 내 체력 회복 (0.5 = 절반, 0이면 효과 없음)
@export var poison_bonus_damage: float = 0.0        # 적에게 들어가는 독 피해(틱마다)에 더해지는 추가 피해 (예: 독성 압정 = 3)
@export_range(0.0, 1.0) var poison_weaken_chance: float = 0.0  # 적에게 독을 걸 때마다 이 확률로 약화 디버프 부여 (0.3 = 30%, 0이면 효과 없음)
@export var poison_weaken_bonus_percent: float = 25.0   # 약화된 적이 받는 모든 피해 증가 % (25 = +25%)
@export var poison_weaken_duration: float = 10.0        # 약화 지속시간(초)

@export_group("독 와류 장판 (아무 종류에나 가능)")
@export var vortex_scene: PackedScene                    # 적에게 독을 걸 때 그 적 위치에 생기는 장판 씬 (venom_vortex.gd 를 붙인 씬). 비우면 효과 없음
@export_range(0.0, 1.0) var vortex_chance: float = 1.0   # 독을 걸 때마다 장판이 생길 확률 (1 = 항상)
@export var vortex_cooldown: float = 0.0                 # 한 번 만든 뒤 다시 만들 수 있을 때까지(초). 0이면 대기시간 없음. 장판은 독 스택이 늘어날 때(처음, 2스택, 3스택)만 생기고, 최대 스택에서 독이 갱신될 때는 안 생김

@export_group("기타 효과 (아무 종류에나 가능)")
@export var regen_percent_per_second: float = 0.0   # 1초마다 최대 체력의 이 % 만큼 회복 (1 = 1%, 재생모듈)
@export var final_flat_damage: float = 0.0          # 적에게 주는 모든 직접 공격에 '가장 마지막에' 더해지는 추가 피해 (다른 배율을 다 곱한 뒤 더함, 나무도끼 = 5). 독 같은 지속 피해에는 적용 안 됨

@export_group("조력자 / 전기 강화 (아무 종류에나 가능)")
@export var ally_damage_bonus_percent: float = 0.0      # 조력자(분신 등 "helper" 그룹)의 공격 피해 증가 % (30 = +30%). 조력자가 공격할 때 ItemManager 에게 물어봐서 적용됨
@export var electric_damage_bonus_percent: float = 0.0  # 전기(감전) 속성이 붙은 공격의 피해 증가 % (30 = +30%). 스킬2로 전기를 부여했을 때와 감전 속성 아이템을 가졌을 때 적용

@export_group("조력자 소환 (아무 종류에나 가능)")
@export var summon_helper: bool = false             # true 면 게임을 시작할 때 조력자 '찐빵이'가 플레이어 곁에 나타남 (고용증명서)
@export var summon_scene: PackedScene               # 직접 만든 찐빵이 씬 (루트에 jjinppang.gd). 비우면 코드가 기본 찐빵이(빵 모양, 근접 공격)를 만듦. 이걸 연결하면 summon_helper 를 안 켜도 소환됨
@export var summon_count: int = 1                   # 한 번에 소환하는 수 (같은 아이템 효과)
@export var summon_spacing: float = 60.0            # 여러 명일 때 서로 떨어지는 간격(px)

@export_group("주기적 회전 공격 (아무 종류에나 가능)")
@export var spin_interval: float = 0.0              # 이 시간(초)마다 회전 공격을 만듦 (0이면 효과 없음). 게임을 시작하고 이 시간이 지난 뒤 첫 발동
@export var spin_damage: float = 10.0               # 회전 공격이 한 번 맞을 때 주는 피해 (주인의 공격력 배율, 속성 부여가 같이 적용됨)
@export var spin_duration: float = 3.0              # 회전 공격이 유지되는 시간(초)
@export var spin_radius: float = 130.0              # 회전 공격의 범위(반지름, px)
@export var spin_blade_count: int = 3               # 기본 모양일 때 날의 개수
@export var spin_speed_degrees: float = 540.0       # 초당 회전 각도 (360 = 1초에 한 바퀴)
@export var spin_tick_interval: float = 0.3         # 범위 안의 적에게 피해를 주는 간격(초)
@export var spin_target_range: float = 900.0        # 플레이어에게서 이 거리 안의 가장 가까운 적에게 생김 (적이 없으면 건너뜀)
@export var spin_follow_enemy: bool = true          # true 면 그 적을 따라다니며 회전, false 면 생긴 자리에 그대로 있음
@export var spin_at_player: bool = false            # true 면 적 대신 플레이어 주위를 도는 회전 공격 (적 탐색 없이 항상 발동)
@export var spin_scene: PackedScene                 # 직접 그린 회전 모양 씬 (비우면 코드가 기본 칼날을 그림). 이 씬은 회전 속도에 맞춰 돌아감
@export var spin_hit_reaction: Dictionary = {}      # 맞은 적에게 줄 반응. 예) {"launch": 100, "stun": 0.15} (비우면 없음)
@export var spin_sound: AudioStream                 # 회전 공격이 생길 때 소리 (선택)

@export_group("시너지 (재료 쪽)")
@export var synergy_tags: Array[StringName] = []        # 이 아이템이 속한 시너지 계열 이름. 예) [&"cthulhu"]. 같은 계열을 N개 모으면 시너지 아이템이 추가됨

@export_group("시너지 (결과 아이템 쪽)")
# 아래 둘 중 하나(또는 둘 다)를 채우면 '시너지 아이템'이 됨: 직접 고를 수 없고, 조건을 채우면 자동으로 추가됨(칸도 차지하지 않음)
@export var synergy_requires: Array[StringName] = []    # 여기 적힌 아이템을 전부 고르면 추가 (예: [&"mutant_leech", &"venom_syringe", &"toxic_tack"])
@export var synergy_tag: StringName = &""               # 이 계열(synergy_tags)의 아이템을 synergy_tag_count 개 이상 고르면 추가 (예: &"cthulhu")
@export var synergy_tag_count: int = 3

@export_group("속성 부여 (ELEMENT)")
@export var element_status: StringName = &"burn"    # 공격이 거는 상태효과 이름 (poison / burn / shock / freeze 등)
@export_range(0.0, 1.0) var element_chance: float = 1.0  # 맞출 때 걸릴 확률 (1 = 항상, 0.3 = 30%)
@export var element_params: Dictionary = {}         # 상태효과 수치 덮어쓰기. 예) {"damage": 4.0, "duration": 6.0} (비우면 기본 수치)

@export var extra_elements: Array[Dictionary] = []  # 속성을 더 붙일 때. 예) [{"id": &"shock", "chance": 0.2, "params": {}}]

@export_group("조건 발동 특수공격 (TRIGGER)")
@export var trigger: TriggerCondition = TriggerCondition.HEALTH_BELOW
@export var trigger_value: float = 0.3              # 조건 값 (HEALTH_BELOW: 체력 비율 / EVERY_N_ATTACKS: 횟수)
@export var trigger_cooldown: float = 30.0          # 한 번 발동한 뒤 다시 발동할 수 있을 때까지(초)
@export var special_scene: PackedScene              # 발동할 특수공격 씬 (skill_effect.gd + 애니메이션 + Hitbox)
@export var special_damage: float = 30.0

@export_group("사용형 (CONSUMABLE)")
@export var consumable_effect: ConsumableEffect = ConsumableEffect.HEAL
@export var amount: float = 30.0                    # HEAL: 회복량 / ADD_STACK: 스택 개수
@export var max_uses: int = 1                       # 한 판에 쓸 수 있는 횟수
@export var cooldown: float = 0.0                   # 한 번 쓴 뒤 다시 쓸 수 있을 때까지(초)


# 이 아이템에 해당 종류의 효과가 있는지 (대표 종류이거나 extra_kinds 에 들어 있으면 true)
func has_kind(k: Kind) -> bool:
	return kind == k or extra_kinds.has(k)


# 시너지 아이템(결과 쪽)인지
func is_synergy_result() -> bool:
	return not synergy_requires.is_empty() or synergy_tag != &""
