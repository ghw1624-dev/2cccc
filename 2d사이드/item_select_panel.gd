extends PanelContainer
# 아이템 선택 패널 (Godot 4.x): 최대 4개까지 아이템을 고르는 화면 부품입니다. 버튼과 칸은 코드가 만들어요.
#
# 사용법
#   1) 캐릭터 선택 씬(character_select.tscn)에 PanelContainer 노드를 추가하고 이 스크립트를 붙입니다.
#      (시작 버튼과 같은 부모 아래에 두세요)
#   2) 인스펙터의 Start Button Path 에 시작 버튼을 지정하면, 시작 버튼의 오른쪽 위에 자동으로 놓입니다.
#   3) ItemManager 오토로드가 등록돼 있고 res://items/ 에 ItemData(.tres)가 있어야 해요.
#
# 사용 방법
#   - 아래 목록의 아이템을 누르면 선택/해제 (최대 4개, 다 차면 나머지는 눌러지지 않음)
#   - 위쪽 4칸에 고른 아이템이 보이고, 칸을 누르면 빼기
#   - 아이템에 마우스를 올리면 이름과 설명이 보임
#   - 선택한 아이템은 ItemManager 가 기억해서 시작 버튼을 누르면 메인 씬에서 적용됨 (시작 버튼은 아이템 없이도 누를 수 있음)

@export var start_button_path: NodePath          # 시작 버튼 (지정하면 그 오른쪽 위에 자동 배치)
@export var offset: Vector2 = Vector2(16, -16)   # 시작 버튼 오른쪽 위에서 더 떨어뜨릴 거리 (x: 오른쪽으로, y: 위로는 음수)
@export var columns: int = 3                     # 목록에서 한 줄에 놓을 아이템 수
@export var button_size: Vector2 = Vector2(80, 80)

var _title: Label
var _grid: GridContainer
var _slot_buttons: Array[Button] = []
var _item_buttons: Dictionary = {}  # 아이템 id -> Button


func _ready() -> void:
	var box := VBoxContainer.new()
	add_child(box)

	_title = Label.new()
	box.add_child(_title)

	# 고른 아이템 4칸 (누르면 빼기)
	var slot_row := HBoxContainer.new()
	box.add_child(slot_row)
	for i in ItemManager.MAX_ITEMS:
		var slot := Button.new()
		slot.custom_minimum_size = button_size * 0.8
		slot.focus_mode = Control.FOCUS_NONE
		slot.expand_icon = true
		slot.clip_text = true
		slot.pressed.connect(_on_slot_pressed.bind(i))
		slot_row.add_child(slot)
		_slot_buttons.append(slot)

	box.add_child(HSeparator.new())

	# 고를 수 있는 아이템 목록
	_grid = GridContainer.new()
	_grid.columns = columns
	box.add_child(_grid)
	for id in ItemManager.all_items:
		var item: ItemData = ItemManager.all_items[id]
		var btn := Button.new()
		btn.toggle_mode = true
		btn.custom_minimum_size = button_size
		btn.expand_icon = true
		btn.clip_text = true
		btn.icon = item.icon
		btn.text = "" if item.icon != null else (item.display_name if item.display_name != "" else str(id))
		btn.tooltip_text = "%s\n%s" % [item.display_name, item.description]
		btn.toggled.connect(_on_item_toggled.bind(id, btn))
		_grid.add_child(btn)
		_item_buttons[id] = btn

	ItemManager.loadout_changed.connect(_refresh)
	_refresh()
	_place_next_to_start()


func _on_item_toggled(pressed: bool, id: StringName, btn: Button) -> void:
	if pressed:
		if not ItemManager.equip(id):
			btn.set_pressed_no_signal(false)  # 이미 4개를 골랐으면 선택 취소
	else:
		ItemManager.unequip(id)


func _on_slot_pressed(slot: int) -> void:
	if slot < ItemManager.loadout.size():
		ItemManager.unequip(ItemManager.loadout[slot])


# 선택 상태를 화면에 반영
func _refresh() -> void:
	var count: int = ItemManager.loadout.size()
	var full: bool = count >= ItemManager.MAX_ITEMS
	_title.text = "아이템 (%d/%d)" % [count, ItemManager.MAX_ITEMS]

	for id in _item_buttons:
		var btn: Button = _item_buttons[id]
		var selected: bool = ItemManager.is_equipped(id)
		btn.set_pressed_no_signal(selected)
		btn.disabled = full and not selected  # 다 찼으면 고르지 않은 아이템은 비활성화

	for i in _slot_buttons.size():
		var slot: Button = _slot_buttons[i]
		var item: ItemData = ItemManager.get_slot_item(i)
		if item != null:
			slot.icon = item.icon
			slot.text = "" if item.icon != null else item.display_name
			slot.tooltip_text = "누르면 빼기"
		else:
			slot.icon = null
			slot.text = "+"
			slot.tooltip_text = ""


# 시작 버튼의 오른쪽 위로 이동 (패널 크기가 정해진 다음 프레임에 계산)
func _place_next_to_start() -> void:
	if start_button_path.is_empty():
		return
	var start := get_node_or_null(start_button_path) as Control
	if start == null:
		return
	await get_tree().process_frame
	global_position = start.global_position + Vector2(start.size.x, -size.y) + offset
