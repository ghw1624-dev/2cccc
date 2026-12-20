extends PanelContainer
# 아이템 선택 패널 (Godot 4.x): 최대 4개까지 아이템을 고르는 화면 부품입니다. 버튼과 칸은 코드가 만들어요.
#
# 사용법
#   1) 캐릭터 선택 씬(character_select.tscn)에 PanelContainer 노드를 추가하고 이 스크립트를 붙입니다.
#   2) 위치와 크기는 에디터에서 직접 정하세요. 노드를 끌어서 옮기거나, 인스펙터의 Position 으로 정해요.
#      크기는 인스펙터의 Panel Size 로 정해요. (시작 버튼 옆에 자동으로 놓으려면 Follow Start Button 을 켜고 Start Button Path 를 지정)
#   3) ItemManager 오토로드가 등록돼 있고 res://items/ 에 ItemData(.tres)가 있어야 해요.
#
# 사용 방법
#   - 아래 목록의 아이템을 누르면 선택/해제 (최대 4개, 다 차면 나머지는 눌러지지 않음)
#   - 아이템이 많아서 목록이 패널보다 길면 마우스 휠이나 스크롤바로 넘겨서 볼 수 있음
#   - 위쪽 4칸에 고른 아이템이 보이고, 칸을 누르면 빼기
#   - 아이템에 마우스를 올리면 이름과 설명이 보임
#   - 시너지가 있는 아이템을 하나라도 고르면, 그 시너지에 필요한 아이템들에 테두리가 생겨요.
#     재료를 모두 고르면 테두리 색이 바뀌고, 시너지로 추가된 아이템이 '시너지' 줄에 나타나요. (시너지 아이템은 칸을 차지하지 않음)
#   - 선택한 아이템은 ItemManager 가 기억해서 시작 버튼을 누르면 메인 씬에서 적용됨 (시작 버튼은 아이템 없이도 누를 수 있음)

@export var panel_size: Vector2 = Vector2(300, 380)  # 패널의 최소 크기. 아이템 목록은 남는 공간에 들어가고, 넘치면 스크롤됨
@export var columns: int = 3                     # 목록에서 한 줄에 놓을 아이템 수 (panel_size 의 가로가 columns x (버튼 크기 + 테두리) 보다 넓어야 해요)
@export var button_size: Vector2 = Vector2(80, 80)
@export var synergy_partial_color: Color = Color(1.0, 0.8, 0.2)   # 시너지 재료 중 일부만 골랐을 때 테두리 색 (금색)
@export var synergy_complete_color: Color = Color(0.3, 1.0, 0.6)  # 재료를 모두 골라 시너지가 발동했을 때 테두리 색 (초록)
@export var border_width: int = 3
@export var show_synergy_text: bool = true       # 시너지가 발동하면 패널 맨 위에 시너지 이름을 글자로 표시
@export var synergy_text_color: Color = Color(0.3, 1.0, 0.45)  # 그 글자 색 (초록)
@export var synergy_text_size: int = 18          # 그 글자 크기
@export var follow_start_button: bool = false    # true 면 시작 버튼의 오른쪽 위에 자동 배치 (끄면 에디터에서 정한 위치 그대로)
@export var start_button_path: NodePath          # follow_start_button 이 켜졌을 때 기준이 되는 시작 버튼
@export var offset: Vector2 = Vector2(16, -16)   # 시작 버튼 오른쪽 위에서 더 떨어뜨릴 거리 (x: 오른쪽으로, y: 위로는 음수)

var _synergy_text: Label
var _title: Label
var _grid: GridContainer
var _synergy_box: VBoxContainer
var _synergy_row: HBoxContainer
var _slot_buttons: Array[Button] = []
var _item_buttons: Dictionary = {}  # 아이템 id -> Button
var _item_frames: Dictionary = {}   # 아이템 id -> 테두리를 그리는 PanelContainer


func _ready() -> void:
	custom_minimum_size = panel_size
	var box := VBoxContainer.new()
	add_child(box)

	# 시너지가 발동하면 맨 위에 초록 글자로 시너지 이름 표시 (없으면 숨김)
	_synergy_text = Label.new()
	_synergy_text.add_theme_color_override("font_color", synergy_text_color)
	_synergy_text.add_theme_font_size_override("font_size", synergy_text_size)
	_synergy_text.visible = false
	box.add_child(_synergy_text)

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

	# 시너지로 추가된 아이템 줄 (없으면 숨김)
	_synergy_box = VBoxContainer.new()
	box.add_child(_synergy_box)
	var syn_label := Label.new()
	syn_label.text = "시너지"
	_synergy_box.add_child(syn_label)
	_synergy_row = HBoxContainer.new()
	_synergy_box.add_child(_synergy_row)

	box.add_child(HSeparator.new())

	# 고를 수 있는 아이템 목록: 스크롤 영역 안에 넣어서, 아이템이 많으면 휠/스크롤바로 넘겨 봄
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = columns
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	for id in ItemManager.selectable_ids():
		var item: ItemData = ItemManager.all_items[id]
		# 버튼을 테두리용 PanelContainer 로 감쌈 (시너지가 없으면 테두리는 투명)
		var frame := PanelContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_PASS
		_grid.add_child(frame)
		var btn := Button.new()
		btn.toggle_mode = true
		btn.custom_minimum_size = button_size
		btn.expand_icon = true
		btn.clip_text = true
		btn.icon = item.icon
		btn.text = "" if item.icon != null else (item.display_name if item.display_name != "" else str(id))
		btn.tooltip_text = _tooltip_for(id, item)
		btn.toggled.connect(_on_item_toggled.bind(id, btn))
		frame.add_child(btn)
		_item_buttons[id] = btn
		_item_frames[id] = frame

	ItemManager.loadout_changed.connect(_refresh)
	_refresh()
	if follow_start_button:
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


# 툴팁: 이름, 설명, 그리고 이 아이템이 들어가는 시너지 안내
func _tooltip_for(id: StringName, item: ItemData) -> String:
	var text: String = "%s\n%s" % [item.display_name, item.description]
	for syn in ItemManager.synergies_of(id):
		var others: Array[String] = []
		for req in syn.synergy_requires:
			if req != id:
				var o: ItemData = ItemManager.get_item(req)
				others.append(o.display_name if o != null and o.display_name != "" else str(req))
		if not others.is_empty():
			text += "\n[시너지] %s 와(과) 함께 고르면 '%s'" % [", ".join(others), syn.display_name]
		if syn.synergy_tag != &"" and item.synergy_tags.has(syn.synergy_tag):
			text += "\n[시너지] 같은 계열 아이템을 %d개 모으면 '%s'" % [syn.synergy_tag_count, syn.display_name]
	return text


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
		_style_frame(_item_frames[id], _border_color_for(id))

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

	_refresh_synergy_row()
	_refresh_synergy_text()


# 발동 중인 시너지 이름을 한 줄로 (여러 개면 쉼표로)
func _refresh_synergy_text() -> void:
	var names: Array[String] = []
	for sid in ItemManager.active_synergies:
		var item: ItemData = ItemManager.get_item(sid)
		if item != null:
			names.append(item.display_name if item.display_name != "" else str(sid))
	_synergy_text.visible = show_synergy_text and not names.is_empty()
	_synergy_text.text = ", ".join(names)


# 이 아이템의 테두리 색. 테두리가 필요 없으면 투명(alpha 0)
# - 이 아이템이 들어가는 시너지 중 재료를 하나라도 고른 게 있으면 테두리 표시
# - 그 시너지가 완성됐으면 초록, 아니면 금색
func _border_color_for(id: StringName) -> Color:
	var color := Color(0, 0, 0, 0)
	for syn in ItemManager.synergies_of(id):
		var sid: StringName = ItemManager.all_items.find_key(syn)
		var progress: int = ItemManager.synergy_progress(sid)
		if progress <= 0:
			continue
		if progress >= ItemManager.synergy_needed(sid):
			return synergy_complete_color
		color = synergy_partial_color
	return color


func _style_frame(frame: PanelContainer, color: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(4)
	frame.add_theme_stylebox_override("panel", sb)


# 시너지로 추가된 아이템을 '시너지' 줄에 표시 (눌러도 아무 일 없음, 마우스를 올리면 설명)
func _refresh_synergy_row() -> void:
	for child in _synergy_row.get_children():
		child.queue_free()
	_synergy_box.visible = not ItemManager.active_synergies.is_empty()
	for sid in ItemManager.active_synergies:
		var item: ItemData = ItemManager.get_item(sid)
		if item == null:
			continue
		var frame := PanelContainer.new()
		_style_frame(frame, synergy_complete_color)
		_synergy_row.add_child(frame)
		var btn := Button.new()
		btn.custom_minimum_size = button_size * 0.8
		btn.expand_icon = true
		btn.clip_text = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.icon = item.icon
		btn.text = "" if item.icon != null else (item.display_name if item.display_name != "" else str(sid))
		btn.tooltip_text = "%s\n%s" % [item.display_name, item.description]
		frame.add_child(btn)


# 시작 버튼의 오른쪽 위로 이동 (패널 크기가 정해진 다음 프레임에 계산)
func _place_next_to_start() -> void:
	if start_button_path.is_empty():
		return
	var start := get_node_or_null(start_button_path) as Control
	if start == null:
		return
	await get_tree().process_frame
	global_position = start.global_position + Vector2(start.size.x, -size.y) + offset
