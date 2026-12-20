extends HBoxContainer
# 맵 선택 (Godot 4.x): [<]  맵 이름  [>]  버튼으로 갈 수 있는 맵을 고릅니다. 버튼과 글자는 코드가 만들어요.
#
# 사용법
#   1) 캐릭터 선택 씬에 HBoxContainer 노드를 추가하고 이 스크립트를 붙입니다. 위치는 에디터에서 마음대로 옮기세요.
#   2) 맵 목록은 game_state.gd 의 MAPS 에 적습니다. (id, 이름, 씬 경로)
#   3) 고른 맵은 GameState.selected_map 에 저장되고, 시작 버튼을 누르면 그 맵의 씬으로 이동해요.
#      (GameState 오토로드가 등록돼 있어야 해요)

@export var wrap_around: bool = true              # 끝에서 > 를 누르면 처음으로, 처음에서 < 를 누르면 끝으로
@export var prev_text: String = "<"
@export var next_text: String = ">"
@export var arrow_size: Vector2 = Vector2(48, 48)
@export var name_min_width: float = 180.0         # 맵 이름이 들어가는 칸의 최소 너비
@export var show_preview: bool = false            # true 면 맵 이름 위에 미리보기 그림 표시 (MAPS 의 "thumbnail" 경로)
@export var preview_size: Vector2 = Vector2(240, 135)

var _ids: Array = []
var _index: int = 0
var _prev_button: Button
var _next_button: Button
var _name_label: Label
var _preview: TextureRect


func _ready() -> void:
	_ids = GameState.MAPS.keys()

	_prev_button = Button.new()
	_prev_button.text = prev_text
	_prev_button.custom_minimum_size = arrow_size
	_prev_button.focus_mode = Control.FOCUS_NONE
	_prev_button.pressed.connect(_step.bind(-1))
	add_child(_prev_button)

	var middle := VBoxContainer.new()
	middle.custom_minimum_size.x = name_min_width
	add_child(middle)
	if show_preview:
		_preview = TextureRect.new()
		_preview.custom_minimum_size = preview_size
		_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		middle.add_child(_preview)
	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(_name_label)

	_next_button = Button.new()
	_next_button.text = next_text
	_next_button.custom_minimum_size = arrow_size
	_next_button.focus_mode = Control.FOCUS_NONE
	_next_button.pressed.connect(_step.bind(1))
	add_child(_next_button)

	# 이미 고른 맵이 있으면(다시 선택 화면으로 돌아온 경우) 그 맵부터 보여줌. 없으면 첫 번째 맵
	var found: int = _ids.find(GameState.selected_map)
	_index = found if found >= 0 else 0
	_apply()


func _step(dir: int) -> void:
	if _ids.is_empty():
		return
	var n: int = _ids.size()
	if wrap_around:
		_index = posmod(_index + dir, n)
	else:
		_index = clampi(_index + dir, 0, n - 1)
	_apply()


# 현재 칸의 맵을 GameState 에 등록하고 화면을 갱신
func _apply() -> void:
	if _ids.is_empty():
		_name_label.text = "맵 없음"
		_prev_button.disabled = true
		_next_button.disabled = true
		return
	var id: String = _ids[_index]
	GameState.select_map(id)
	var info: Dictionary = GameState.MAPS[id]
	_name_label.text = str(info.get("name", id))
	if _preview != null:
		var path: String = str(info.get("thumbnail", ""))
		_preview.texture = load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null
	var single: bool = _ids.size() <= 1
	_prev_button.disabled = single or (not wrap_around and _index == 0)
	_next_button.disabled = single or (not wrap_around and _index == _ids.size() - 1)
