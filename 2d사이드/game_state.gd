extends Node
# 오토로드(싱글톤) 스크립트: 씬이 바뀌어도 선택 내용을 유지합니다. (Godot 4.x)
# 프로젝트 설정 > 오토로드 에서 이 스크립트를 "GameState" 이름으로 등록하세요.

const MAIN_SCENE_PATH := "res://main.tscn"

# 캐릭터 목록: { "id": "캐릭터 씬 경로" }
# id는 캐릭터 선택창의 버튼 이름과 똑같이 맞춰야 합니다. 경로는 실제 씬 경로로 바꿔주세요.
const CHARACTERS: Dictionary = {
	"godo": "res://player.tscn",
	"misa": "res://misa.tscn",
	"vergil": "res://vergil.tscn",
}

# 맵(스테이지) 목록: { "id": {"name": 화면에 보일 이름, "scene": 씬 경로, "thumbnail": 미리보기 그림 경로(선택)} }
# 위에서부터 순서대로 < > 버튼으로 넘겨 볼 수 있어요. 새 스테이지를 만들면 한 줄만 추가하세요.
# 각 맵 씬은 main.gd 를 붙인 메인 씬과 같은 구조(PlayerSpawn 등)로 만들면 돼요.
const MAPS: Dictionary = {
	"Stage2": {"name": "빗길", "scene": "res://stage2_rain.tscn"},
	"Stage1": {"name": "쥐들의 왕", "scene": "res://main.tscn"},
	# 새 맵을 만들면 위처럼 한 줄 추가하세요 (위에 적은 것이 먼저 나옵니다)
}

# 선택 내용
var selected_character: String = ""
var selected_map: String = ""            # MAPS 의 id (비어 있으면 MAIN_SCENE_PATH 로 시작)
var selected_items: Array[String] = []   # 나중에 아이템 선택용


func select_character(id: String) -> void:
	if CHARACTERS.has(id):
		selected_character = id
	else:
		push_warning("CHARACTERS에 '%s'가 없어요. 버튼 이름과 id를 확인하세요." % id)


func get_character_scene() -> PackedScene:
	if selected_character == "" or not CHARACTERS.has(selected_character):
		return null
	return load(CHARACTERS[selected_character]) as PackedScene


func select_map(id: String) -> void:
	if MAPS.has(id):
		selected_map = id
	else:
		push_warning("MAPS에 '%s'가 없어요. id를 확인하세요." % id)


# 선택한 맵의 씬 경로. 선택한 맵이 없거나 MAPS에 없으면 기본 메인 씬
func get_map_scene_path() -> String:
	if selected_map != "" and MAPS.has(selected_map):
		return str(MAPS[selected_map].get("scene", MAIN_SCENE_PATH))
	return MAIN_SCENE_PATH


func can_start() -> bool:
	# 나중에 맵/아이템도 필수라면 여기에 조건을 추가하세요.
	return selected_character != ""


func start_game() -> void:
	if can_start():
		get_tree().change_scene_to_file(get_map_scene_path())
