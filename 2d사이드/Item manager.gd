extends Node
# 아이템 매니저 (Godot 4.x): 시작할 때 가져갈 아이템(최대 4개)을 관리하고, 플레이어에게 효과를 적용합니다.
#
# 사용법: 프로젝트 설정 > 오토로드 에서 이 스크립트를 "ItemManager" 이름으로 등록하세요.
#   - res://items/ 폴더의 ItemData(.tres)를 시작할 때 자동으로 모두 불러옵니다. (item_data.gd 참고)
#   - 선택 화면에서 ItemManager.equip(아이템id) / unequip(아이템id) 로 고르면 되고(item_select_panel.gd 가 해 줘요),
#     오토로드라서 메인 씬으로 넘어가도 선택이 유지됩니다.
#   - 메인 씬에서 캐릭터(misa.gd)가 생성될 때 apply_loadout_to() 로 아이템 효과가 적용됩니다.
#       패시브(STAT)   → 최대 체력, 공격력, 이동속도 증가
#       속성(ELEMENT)  → 플레이어 공격에 상태효과 부여
#       조건(TRIGGER)  → 조건을 만족하면 특수공격 발동 (체력 이하 / 패링 성공 / N번 공격마다)
#       사용형         → 1, 2, 3, 4 키로 슬롯 1~4번 아이템 사용

signal loadout_changed                       # 가져갈 아이템이 바뀔 때
signal synergies_changed                     # 시너지로 추가된 아이템이 바뀔 때 (선택 화면 표시용)
signal item_used(slot: int, item: ItemData)  # 사용형 아이템을 썼을 때
signal trigger_fired(item: ItemData)         # 조건 발동 아이템이 발동했을 때 (효과음/UI 연결용)

const MAX_ITEMS: int = 4                     # 가져갈 수 있는 아이템 수
const ITEM_DIR: String = "res://items/"
const SLOT_KEYS = [KEY_1, KEY_2, KEY_3, KEY_4]

var all_items: Dictionary = {}               # id -> ItemData (불러온 모든 아이템)
var loadout: Array[StringName] = []          # 지금 가져가기로 고른 아이템 id (슬롯 순서)
var active_synergies: Array[StringName] = [] # 조건을 채워서 자동으로 추가된 시너지 아이템 id

var _uses_left: Dictionary = {}
var _cooldown_left: Dictionary = {}
var _triggers: Array[Dictionary] = []        # 조건 발동 아이템의 진행 상태 {item, cooldown_left, counter}
var _player: Node = null
var _poison_leech_ratio: float = 0.0         # 독 피해 흡혈 비율 (고른 아이템들의 합)
var _poison_bonus_damage: float = 0.0        # 독 틱마다 더해지는 추가 피해 (고른 아이템들의 합)
var _regen_percent: float = 0.0              # 1초마다 회복하는 최대 체력 % (고른 아이템들의 합)
var _regen_timer: float = 0.0
var _ally_damage_percent: float = 0.0        # 조력자 공격 피해 증가 % (고른 아이템들의 합)
var _electric_damage_percent: float = 0.0    # 전기 속성 공격 피해 증가 % (고른 아이템들의 합)
var _final_flat_damage: float = 0.0          # 모든 직접 공격에 마지막으로 더해지는 추가 피해 (고른 아이템들의 합)
var _weaken_rules: Array[Dictionary] = []    # 독을 걸 때 약화를 거는 규칙들 {chance, bonus_percent, duration}
var _vortex_rules: Array[Dictionary] = []    # 독을 걸 때 독 와류 장판을 만드는 규칙들 {scene, chance, cooldown, left}
var _summon_rules: Array[Dictionary] = []    # 조력자 소환 규칙들 {scene, count, spacing} (고용증명서 등)
var _spin_rules: Array[Dictionary] = []      # 주기적 회전 공격 규칙들 {item, left}
var _summons: Array = []                     # 지금 소환돼 있는 조력자들 (다시 적용할 때 정리)


func _ready() -> void:
	for i in MAX_ITEMS:
		_ensure_key("item%d" % (i + 1), SLOT_KEYS[i])
	_load_items()


func _process(delta: float) -> void:
	_process_regen(delta)
	for id in _cooldown_left.keys():
		_cooldown_left[id] = maxf(float(_cooldown_left[id]) - delta, 0.0)
	for t in _triggers:
		t["cooldown_left"] = maxf(float(t["cooldown_left"]) - delta, 0.0)
	for v in _vortex_rules:
		v["left"] = maxf(float(v["left"]) - delta, 0.0)
	_process_spin(delta)


func _unhandled_input(event: InputEvent) -> void:
	for i in MAX_ITEMS:
		if event.is_action_pressed("item%d" % (i + 1)):
			use_slot(i)
			return


# ---------- 선택 ----------
func equip(id: StringName) -> bool:
	if not all_items.has(id) or is_equipped(id) or loadout.size() >= MAX_ITEMS:
		return false
	if (all_items[id] as ItemData).is_synergy_result():
		return false  # 시너지 아이템은 직접 고를 수 없음
	loadout.append(id)
	_uses_left[id] = all_items[id].max_uses
	_cooldown_left[id] = 0.0
	_update_synergies()
	loadout_changed.emit()
	return true


func unequip(id: StringName) -> void:
	if loadout.has(id):
		loadout.erase(id)
		_update_synergies()
		loadout_changed.emit()


# 이미 고른 아이템이면 빼고, 아니면 고름 (선택 화면 버튼용)
func toggle(id: StringName) -> bool:
	if is_equipped(id):
		unequip(id)
		return false
	return equip(id)


func clear_loadout() -> void:
	loadout.clear()
	_update_synergies()
	loadout_changed.emit()


# ---------- 시너지 ----------
# 직접 고를 수 있는 아이템 id 목록 (시너지 아이템 제외). 선택 화면은 이걸로 목록을 만듦
func selectable_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for id in all_items:
		if not (all_items[id] as ItemData).is_synergy_result():
			result.append(id)
	return result


# 이 아이템이 재료로 들어가는 시너지 아이템들 (지정 재료 목록 또는 같은 계열 태그)
func synergies_of(id: StringName) -> Array[ItemData]:
	var result: Array[ItemData] = []
	var me: ItemData = get_item(id)
	for sid in all_items:
		var s: ItemData = all_items[sid]
		if s.synergy_requires.has(id):
			result.append(s)
		elif s.synergy_tag != &"" and me != null and me.synergy_tags.has(s.synergy_tag):
			result.append(s)
	return result


# 시너지 아이템이 되려면 필요한 개수 (지정 재료 수 + 계열 태그 개수)
func synergy_needed(synergy_id: StringName) -> int:
	var s: ItemData = get_item(synergy_id)
	if s == null:
		return 0
	return s.synergy_requires.size() + (s.synergy_tag_count if s.synergy_tag != &"" else 0)


# 시너지 아이템의 조건 중 지금 채운 개수 (지정 재료 + 같은 계열 태그 아이템)
func synergy_progress(synergy_id: StringName) -> int:
	var s: ItemData = get_item(synergy_id)
	if s == null:
		return 0
	var n: int = 0
	for req in s.synergy_requires:
		if loadout.has(req):
			n += 1
	if s.synergy_tag != &"":
		var tagged: int = 0
		for id in loadout:
			var it: ItemData = get_item(id)
			if it != null and it.synergy_tags.has(s.synergy_tag):
				tagged += 1
		n += mini(tagged, s.synergy_tag_count)
	return n


# 고른 아이템이 바뀔 때마다: 재료를 모두 고른 시너지 아이템을 active_synergies 에 넣음
func _update_synergies() -> void:
	var now: Array[StringName] = []
	for sid in all_items:
		var s: ItemData = all_items[sid]
		if not s.is_synergy_result():
			continue
		if synergy_progress(sid) >= synergy_needed(sid):
			now.append(sid)
	if now != active_synergies:
		active_synergies = now
		synergies_changed.emit()


# 효과를 적용할 아이템 전부: 고른 아이템 + 시너지로 추가된 아이템
func active_items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id in loadout:
		var item: ItemData = get_item(id)
		if item != null:
			result.append(item)
	for id in active_synergies:
		var item: ItemData = get_item(id)
		if item != null:
			result.append(item)
	return result


func is_equipped(id: StringName) -> bool:
	return loadout.has(id)


func get_item(id: StringName) -> ItemData:
	return all_items.get(id) as ItemData


# 슬롯(0~3)의 아이템. 비어 있으면 null
func get_slot_item(slot: int) -> ItemData:
	if slot < 0 or slot >= loadout.size():
		return null
	return get_item(loadout[slot])


func uses_left(id: StringName) -> int:
	return int(_uses_left.get(id, 0))


func cooldown_left(id: StringName) -> float:
	return float(_cooldown_left.get(id, 0.0))


# 새 판을 시작할 때 호출: 고른 아이템의 사용 횟수와 쿨타임을 처음 상태로
func reset_run_state() -> void:
	for id in loadout:
		_uses_left[id] = all_items[id].max_uses
		_cooldown_left[id] = 0.0


# ---------- 플레이어에게 적용 ----------
# 플레이어(misa.gd)가 생성될 때 호출됨. 고른 아이템의 패시브/속성/조건 발동을 설정함
func apply_loadout_to(player: Node) -> void:
	_player = player
	_triggers.clear()
	_poison_leech_ratio = 0.0
	_poison_bonus_damage = 0.0
	_regen_percent = 0.0
	_regen_timer = 0.0
	_final_flat_damage = 0.0
	_ally_damage_percent = 0.0
	_electric_damage_percent = 0.0
	_weaken_rules.clear()
	_vortex_rules.clear()
	_summon_rules.clear()
	_spin_rules.clear()
	_update_synergies()

	var bonus_health: float = 0.0
	var damage_percent: float = 0.0
	var speed_percent: float = 0.0
	var elements: Array = []
	for item in active_items():
		_poison_leech_ratio += item.poison_leech_ratio
		_poison_bonus_damage += item.poison_bonus_damage
		_regen_percent += item.regen_percent_per_second
		_final_flat_damage += item.final_flat_damage
		_ally_damage_percent += item.ally_damage_bonus_percent
		_electric_damage_percent += item.electric_damage_bonus_percent
		if item.poison_weaken_chance > 0.0:
			_weaken_rules.append({"chance": item.poison_weaken_chance, "bonus_percent": item.poison_weaken_bonus_percent, "duration": item.poison_weaken_duration})
		if item.summon_helper or item.summon_scene != null:
			_summon_rules.append({"scene": item.summon_scene, "count": maxi(item.summon_count, 1), "spacing": item.summon_spacing})
		if item.spin_interval > 0.0:
			_spin_rules.append({"item": item, "left": item.spin_interval})
		if item.vortex_scene != null:
			_vortex_rules.append({"scene": item.vortex_scene, "chance": item.vortex_chance, "cooldown": item.vortex_cooldown, "left": 0.0})
		# 종류별 if 로 각각 검사하므로, 한 아이템에 여러 효과를 합칠 수 있음 (STAT 수치는 0이면 영향 없음)
		bonus_health += item.bonus_max_health
		damage_percent += item.damage_bonus_percent
		speed_percent += item.move_speed_bonus_percent
		if item.has_kind(ItemData.Kind.ELEMENT):
			elements.append({"id": item.element_status, "params": item.element_params, "chance": item.element_chance})
			for extra in item.extra_elements:
				elements.append({"id": extra.get("id", &"burn"), "params": extra.get("params", {}), "chance": float(extra.get("chance", 1.0))})
		if item.has_kind(ItemData.Kind.TRIGGER):
			_triggers.append({"item": item, "cooldown_left": 0.0, "counter": 0})

	if player.has_method("apply_item_modifiers"):
		player.apply_item_modifiers(bonus_health, damage_percent, speed_percent)
	if player.has_method("set_attack_elements"):
		player.set_attack_elements(elements)

	# 조건 발동에 필요한 플레이어의 신호 연결
	if player.has_signal("health_changed") and not player.is_connected("health_changed", _on_player_health_changed):
		player.connect("health_changed", _on_player_health_changed)
	if player.has_signal("parried") and not player.is_connected("parried", _on_player_parried):
		player.connect("parried", _on_player_parried)
	if player.has_signal("attacked") and not player.is_connected("attacked", _on_player_attacked):
		player.connect("attacked", _on_player_attacked)

	reset_run_state()
	_spawn_summons.call_deferred(player)  # 플레이어가 아직 씬에 들어오는 중일 수 있어서 한 프레임 뒤에 소환


# 조력자(찐빵이) 소환: 이전에 소환한 조력자는 정리하고, 아이템 규칙대로 플레이어 곁에 만듦
func _spawn_summons(player: Node) -> void:
	for h in _summons:
		if is_instance_valid(h):
			h.queue_free()
	_summons.clear()
	if _summon_rules.is_empty() or not is_instance_valid(player) or not (player is Node2D) or player.get_parent() == null:
		return
	var slot: int = 0
	for rule in _summon_rules:
		var scene: PackedScene = rule.get("scene")
		for i in int(rule["count"]):
			var h: Node = scene.instantiate() if scene != null else Jjinppang.new()
			var offset_x: float = -60.0 - slot * float(rule["spacing"])  # 플레이어 뒤쪽부터 줄지어 섬
			if h.has_method("setup"):
				h.setup(player, slot, offset_x)
			player.get_parent().add_child(h)  # 플레이어 다음 순서로 추가 (카메라/아이템이 본체를 먼저 찾음)
			if h is Node2D:
				h.global_position = (player as Node2D).global_position + Vector2(offset_x, 0.0)
			_summons.append(h)
			slot += 1


# ---------- 주기적 회전 공격 ----------
func _process_spin(delta: float) -> void:
	if _spin_rules.is_empty() or not is_instance_valid(_player) or not _player.is_in_group("player"):
		return
	for r in _spin_rules:
		r["left"] = float(r["left"]) - delta
		if float(r["left"]) > 0.0:
			continue
		var item: ItemData = r["item"]
		if _spawn_spin(item):
			r["left"] = item.spin_interval
		else:
			r["left"] = 0.5  # 주변에 적이 없으면 잠깐 뒤에 다시 찾음


# 가장 가까운 적(또는 플레이어)에게 회전 공격을 만듦. 만들었으면 true
func _spawn_spin(item: ItemData) -> bool:
	var player := _player as Node2D
	if player == null or player.get_parent() == null:
		return false
	var target: Node2D = player
	if not item.spin_at_player:
		target = _nearest_enemy(player.global_position, item.spin_target_range)
		if target == null:
			return false
	var spin = null  # SpinAttack (또는 spin_attack.gd 를 붙인 씬)
	if item.spin_scene != null:
		spin = item.spin_scene.instantiate() as Node2D
		if spin != null and not ("blade_count" in spin):
			push_warning("spin_scene 의 루트에 spin_attack.gd 를 붙여야 해요. 기본 모양으로 대신 만듭니다.")
			spin.queue_free()
			spin = null
	if spin == null:
		spin = SpinAttack.new()
	spin.damage = item.spin_damage * (float(player.get("item_damage_multiplier")) if "item_damage_multiplier" in player else 1.0)
	spin.duration = item.spin_duration
	spin.radius = item.spin_radius
	spin.blade_count = item.spin_blade_count
	spin.spin_speed_degrees = item.spin_speed_degrees
	spin.tick_interval = item.spin_tick_interval
	spin.hit_reaction = item.spin_hit_reaction
	spin.elements = player.get("attack_elements") if "attack_elements" in player else []
	spin.follow = target if (item.spin_follow_enemy or item.spin_at_player) else null
	player.get_parent().add_child(spin)
	spin.global_position = target.global_position
	if item.spin_sound != null:
		var sfx := AudioStreamPlayer.new()
		sfx.stream = item.spin_sound
		player.get_parent().add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
	return true


func _nearest_enemy(from: Vector2, max_dist: float) -> Node2D:
	var best: Node2D = null
	var best_d: float = max_dist
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node2D) or e.is_queued_for_deletion():
			continue
		var d: float = (e as Node2D).global_position.distance_to(from)
		if d < best_d:
			best_d = d
			best = e
	return best


# ---------- 조건 발동 ----------
func _on_player_health_changed(current: float, maximum: float) -> void:
	if maximum <= 0.0 or current <= 0.0:
		return
	for t in _triggers:
		var item: ItemData = t["item"]
		if item.trigger == ItemData.TriggerCondition.HEALTH_BELOW and current / maximum <= item.trigger_value:
			_try_fire(t)


func _on_player_parried() -> void:
	for t in _triggers:
		var item: ItemData = t["item"]
		if item.trigger == ItemData.TriggerCondition.ON_PARRY:
			_try_fire(t)


func _on_player_attacked() -> void:
	for t in _triggers:
		var item: ItemData = t["item"]
		if item.trigger == ItemData.TriggerCondition.EVERY_N_ATTACKS:
			t["counter"] = int(t["counter"]) + 1
			if int(t["counter"]) >= int(item.trigger_value):
				t["counter"] = 0
				_try_fire(t)


# 쿨타임이 끝났으면 특수공격 발동
func _try_fire(t: Dictionary) -> void:
	if float(t["cooldown_left"]) > 0.0 or not is_instance_valid(_player):
		return
	var item: ItemData = t["item"]
	if _player.has_method("spawn_item_special"):
		_player.spawn_item_special(item.special_scene, item.special_damage)
	t["cooldown_left"] = item.trigger_cooldown
	trigger_fired.emit(item)


# ---------- 재생 / 최종 추가 피해 ----------
# 1초마다 최대 체력의 일정 %를 회복 (재생모듈). 체력이 가득 찼거나 쓰러졌으면 건너뜀
func _process_regen(delta: float) -> void:
	if _regen_percent <= 0.0 or not is_instance_valid(_player) or not _player.is_in_group("player"):
		return
	_regen_timer += delta
	if _regen_timer < 1.0:
		return
	_regen_timer -= 1.0
	var hp: Variant = _player.get("health")
	var max_hp: Variant = _player.get("max_health")
	if hp == null or max_hp == null or float(hp) <= 0.0 or float(hp) >= float(max_hp):
		return
	if _player.has_method("heal"):
		_player.heal(float(max_hp) * _regen_percent / 100.0)


# 적이 받는 직접 공격 피해에 마지막으로 더해질 추가 피해 (나무도끼). 적의 take_damage 가 물어봄
func get_final_flat_damage() -> float:
	return _final_flat_damage


# 조력자(분신 등)의 공격 피해 배율. 조력자가 공격할 때 곱함 (1.3 = +30%)
func get_ally_damage_multiplier() -> float:
	return 1.0 + _ally_damage_percent / 100.0


# 전기(감전) 속성이 붙은 공격의 피해 배율 (1.3 = +30%)
func get_electric_damage_multiplier() -> float:
	return 1.0 + _electric_damage_percent / 100.0


# ---------- 독 강화 (추가 피해 / 약화) ----------
# 적에게 들어가는 독 틱 한 번에 더해질 추가 피해 (status_effect_manager.gd 가 물어봄)
func get_poison_bonus_damage() -> float:
	return _poison_bonus_damage


# 적에게 독이 걸릴 때마다 호출됨: 확률로 약화(받는 피해 증가) 디버프를 검
# stacks_gained: 이번에 독 스택이 실제로 늘었는지 (처음 걸림, 2스택, 3스택). 최대 스택에서 갱신만 된 경우는 false
func on_enemy_poison_applied(target: Node, stacks_gained: bool = true, _stacks: int = 1) -> void:
	if not is_instance_valid(target):
		return
	if target.has_method("apply_status"):
		for rule in _weaken_rules:
			if randf() <= float(rule["chance"]):
				target.apply_status(&"vulnerable", {"damage_taken": 1.0 + float(rule["bonus_percent"]) / 100.0, "duration": float(rule["duration"])})
	if stacks_gained:
		_try_spawn_vortex(target)  # 독 와류 장판은 스택이 늘어날 때만 (독 상태로 계속 맞는 동안은 안 생김)


# 독을 건 적의 위치에 독 와류 장판(폭풍)을 만듦. 규칙마다 확률과 재사용 대기시간이 있음
func _try_spawn_vortex(target: Node) -> void:
	if _vortex_rules.is_empty() or not (target is Node2D) or target.get_parent() == null:
		return
	for rule in _vortex_rules:
		if float(rule["left"]) > 0.0 or randf() > float(rule["chance"]):
			continue
		rule["left"] = float(rule["cooldown"])
		var zone: Node = (rule["scene"] as PackedScene).instantiate()
		if "target" in zone:
			zone.target = target
		target.get_parent().add_child(zone)  # 적이 아니라 적의 부모(메인 씬)에 만들어서, 적이 죽어도 장판은 남음
		if zone is Node2D:
			var offset: Vector2 = zone.spawn_offset if "spawn_offset" in zone else Vector2.ZERO
			zone.global_position = (target as Node2D).global_position + offset


# ---------- 독 흡혈 ----------
# status_effect_manager.gd 가 적에게 독 피해가 실제로 들어갈 때마다 호출함
func on_enemy_poison_damage(dealt: float) -> void:
	if _poison_leech_ratio <= 0.0 or dealt <= 0.0 or not is_instance_valid(_player):
		return
	if _player.has_method("heal"):
		_player.heal(dealt * _poison_leech_ratio)


# ---------- 사용형 아이템 ----------
func use_slot(slot: int) -> bool:
	var item := get_slot_item(slot)
	if item == null or not item.has_kind(ItemData.Kind.CONSUMABLE):
		return false
	var id: StringName = loadout[slot]
	if uses_left(id) <= 0 or cooldown_left(id) > 0.0:
		return false
	var player := get_tree().get_first_node_in_group("player")
	if player == null or not _apply_consumable(item, player):
		return false
	_uses_left[id] = uses_left(id) - 1
	_cooldown_left[id] = item.cooldown
	item_used.emit(slot, item)
	return true


func _apply_consumable(item: ItemData, player: Node) -> bool:
	match item.consumable_effect:
		ItemData.ConsumableEffect.HEAL:
			if player.has_method("heal"):
				player.heal(item.amount)
				return true
		ItemData.ConsumableEffect.ADD_STACK:
			if player.has_method("add_stack"):
				player.add_stack(int(item.amount))
				return true
	return false


# ---------- 내부 ----------
func _load_items() -> void:
	var dir := DirAccess.open(ITEM_DIR)
	if dir == null:
		push_warning("아이템 폴더 '%s'를 찾을 수 없어요. 폴더를 만들고 ItemData(.tres)를 넣어주세요." % ITEM_DIR)
		return
	for file_name in dir.get_files():
		var f: String = file_name.trim_suffix(".remap")  # 게임을 내보낸 뒤에는 .remap이 붙어요
		if not f.ends_with(".tres"):
			continue
		var res := load(ITEM_DIR + f)
		if res is ItemData:
			var key: StringName = res.id if res.id != &"" else StringName(f.get_basename())
			all_items[key] = res


func _ensure_key(action: StringName, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.physical_keycode == key:
			return
	var new_ev := InputEventKey.new()
	new_ev.physical_keycode = key
	InputMap.action_add_event(action, new_ev)
