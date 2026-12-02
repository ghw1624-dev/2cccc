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
@export var kind: Kind = Kind.STAT

@export_group("패시브 능력치 (STAT)")
@export var bonus_max_health: float = 0.0           # 최대 체력 증가량
@export var damage_bonus_percent: float = 0.0       # 공격력 증가 % (10 = +10%)
@export var move_speed_bonus_percent: float = 0.0   # 이동속도 증가 %

@export_group("속성 부여 (ELEMENT)")
@export var element_status: StringName = &"burn"    # 공격이 거는 상태효과 이름 (poison / burn / shock / freeze 등)
@export_range(0.0, 1.0) var element_chance: float = 1.0  # 맞출 때 걸릴 확률 (1 = 항상, 0.3 = 30%)
@export var element_params: Dictionary = {}         # 상태효과 수치 덮어쓰기. 예) {"damage": 4.0, "duration": 6.0} (비우면 기본 수치)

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
