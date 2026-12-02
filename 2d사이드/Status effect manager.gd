extends Node
# 상태효과 매니저 (Godot 4.x): 독, 화상, 감전, 빙결 같은 효과를 한 곳에서 관리하는 부품(컴포넌트)입니다.
# 효과 규칙(지속시간, 스택, 틱 피해, 기절, 둔화)을 여기에만 두고, 보스/적/플레이어는 이 노드만 달면 됩니다.
#
# 사용법
#   1) 효과를 받을 캐릭터 씬(보스 등)에 Node를 자식으로 추가하고 이름을 StatusEffects 로 바꾼 뒤 이 스크립트를 붙입니다.
#   2) 효과를 주는 쪽(투사체, 이펙트 등)은 대상의 apply_status(효과이름, {수치}) 를 호출합니다.
#      예) body.apply_status(&"burn", {"damage": 4.0, "duration": 6.0})
#   3) 대상은 is_stunned() / speed_multiplier() 를 읽어서 행동 불가, 둔화를 반영합니다. (boss.gd 참고)
#
# 새 효과 추가: 아래 DEFAULTS 에 한 줄만 적으면 됩니다.

signal effect_applied(effect_id: StringName, stacks: int)
signal effect_ticked(effect_id: StringName, damage: float, stacks: int)
signal effect_ended(effect_id: StringName)

# 효과 종류별 기본 수치 (아래 값은 임시이니 마음대로 바꾸세요). apply() 할 때 넘기는 값이 이 값을 덮어씁니다.
#   tick       : 피해가 들어가는 간격(초). 0이면 지속 피해 없음
#   damage     : 틱마다 (스택 1개당) 들어가는 피해
#   duration   : 지속시간(초). 다시 걸릴 때마다 처음부터 갱신됨
#   max_stacks : 최대 스택 (1이면 스택 없이 지속시간만 갱신)
#   stun       : true면 지속되는 동안 행동 불가
#   slow       : 이동 속도 배율 (1 = 그대로, 0.5 = 절반, 0 = 정지)
#   tint       : 지속되는 동안 스프라이트에 입히는 색
const DEFAULTS := {
	&"poison": {"tick": 0.5, "damage": 2.0, "duration": 20.0, "max_stacks": 3, "tint": Color(0.75, 1.0, 0.75)},
	&"burn": {"tick": 0.5, "damage": 3.0, "duration": 5.0, "max_stacks": 1, "tint": Color(1.0, 0.75, 0.55)},
	&"shock": {"tick": 0.0, "damage": 0.0, "duration": 1.0, "max_stacks": 1, "stun": true, "tint": Color(1.0, 1.0, 0.65)},
	&"freeze": {"tick": 0.0, "damage": 0.0, "duration": 2.0, "max_stacks": 1, "stun": true, "slow": 0.0, "tint": Color(0.65, 0.85, 1.0)},
}

# 효과가 들어올 때 나오는 이펙트 씬 (직접 그린 애니메이션, skill_effect.gd 를 붙인 씬). 비워두면 이펙트 없음
@export var poison_effect: PackedScene   # 독: 피해가 들어갈 때마다
@export var burn_effect: PackedScene     # 화상: 피해가 들어갈 때마다
@export var shock_effect: PackedScene    # 감전: 걸릴 때 한 번
@export var freeze_effect: PackedScene   # 빙결: 걸릴 때 한 번
@export var tint_sprite_path: NodePath   # 색을 입힐 스프라이트 (비우면 대상의 AnimatedSprite2D를 자동으로 찾음)

@onready var host: Node = get_parent()

var _active: Dictionary = {}  # 효과이름 -> {stacks, time_left, tick_left, params}


# 효과를 겁니다. 이미 걸려 있으면 스택이 늘고(최대치까지) 지속시간이 갱신됩니다.
func apply(effect_id: StringName, params: Dictionary = {}) -> void:
	var p: Dictionary = DEFAULTS.get(effect_id, {}).duplicate()
	p.merge(params, true)  # 넘겨받은 수치가 기본 수치를 덮어씀
	var max_stacks: int = int(p.get("max_stacks", 1))
	var duration: float = float(p.get("duration", 1.0))
	var tick: float = float(p.get("tick", 0.0))

	var stacks: int = 1
	if _active.has(effect_id):
		var entry: Dictionary = _active[effect_id]
		entry["stacks"] = mini(int(entry["stacks"]) + 1, max_stacks)
		entry["params"] = p            # 가장 최근에 걸린 수치를 사용
		entry["time_left"] = duration  # 지속시간 갱신
		stacks = entry["stacks"]
	else:
		_active[effect_id] = {"stacks": 1, "time_left": duration, "tick_left": tick, "params": p}

	effect_applied.emit(effect_id, stacks)
	if tick <= 0.0:
		_spawn_visual(effect_id)  # 지속 피해가 없는 효과는 걸릴 때 한 번 이펙트
	_update_tint()


func has_effect(effect_id: StringName) -> bool:
	return _active.has(effect_id)


func stacks_of(effect_id: StringName) -> int:
	return int(_active[effect_id]["stacks"]) if _active.has(effect_id) else 0


# 행동 불가 효과(감전, 빙결 등)가 하나라도 걸려 있는지
func is_stunned() -> bool:
	for id in _active:
		if bool(_active[id]["params"].get("stun", false)):
			return true
	return false


# 걸려 있는 둔화 효과 중 가장 강한 이동 속도 배율 (없으면 1.0)
func speed_multiplier() -> float:
	var m: float = 1.0
	for id in _active:
		m = minf(m, float(_active[id]["params"].get("slow", 1.0)))
	return m


func clear(effect_id: StringName) -> void:
	if _active.erase(effect_id):
		effect_ended.emit(effect_id)
		_update_tint()


func clear_all() -> void:
	var ids: Array = _active.keys()
	_active.clear()
	for id in ids:
		effect_ended.emit(id)
	_update_tint()


func _physics_process(delta: float) -> void:
	if _active.is_empty():
		return
	var ended: Array[StringName] = []
	for id in _active.keys():
		var e: Dictionary = _active[id]
		var p: Dictionary = e["params"]
		e["time_left"] = float(e["time_left"]) - delta

		var tick: float = float(p.get("tick", 0.0))
		if tick > 0.0:
			e["tick_left"] = float(e["tick_left"]) - delta
			while float(e["tick_left"]) <= 0.0:
				e["tick_left"] = float(e["tick_left"]) + tick
				_deal_tick(id, int(e["stacks"]) * float(p.get("damage", 0.0)), int(e["stacks"]))
				if _active.is_empty():
					return  # 이 피해로 대상이 죽어서 효과가 전부 지워짐
		if float(e["time_left"]) <= 0.0:
			ended.append(id)

	for id in ended:
		_active.erase(id)
		effect_ended.emit(id)
	if not ended.is_empty():
		_update_tint()


# 지속 피해 1틱: 대상의 take_damage()를 호출 (효과 이름을 같이 넘겨서 피해 숫자 색을 구분)
func _deal_tick(effect_id: StringName, damage: float, stacks: int) -> void:
	if damage > 0.0 and host.has_method("take_damage"):
		host.take_damage(damage, effect_id)
	effect_ticked.emit(effect_id, damage, stacks)
	_spawn_visual(effect_id)


func _spawn_visual(effect_id: StringName) -> void:
	var scene: PackedScene = null
	match effect_id:
		&"poison":
			scene = poison_effect
		&"burn":
			scene = burn_effect
		&"shock":
			scene = shock_effect
		&"freeze":
			scene = freeze_effect
	if scene == null:
		return
	# Node2D 이펙트가 대상의 위치를 따라가도록 대상(host)의 자식으로 생성
	host.add_child(scene.instantiate())


# 걸려 있는 효과들의 색을 곱해서 스프라이트에 입힘 (아무 효과도 없으면 원래 색)
func _update_tint() -> void:
	var sprite := _get_sprite()
	if sprite == null:
		return
	var color: Color = Color.WHITE
	for id in _active:
		var t: Variant = _active[id]["params"].get("tint", null)
		if t is Color:
			color *= t
	sprite.modulate = color


func _get_sprite() -> CanvasItem:
	if not tint_sprite_path.is_empty():
		return get_node_or_null(tint_sprite_path) as CanvasItem
	return host.get_node_or_null("AnimatedSprite2D") as CanvasItem
