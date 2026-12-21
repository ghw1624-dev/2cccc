class_name HitStop
extends Node
# 화면(게임 시간) 잠깐 멈추기 - 타격감 연출용 (Godot 4.x)
# 사용: HitStop.freeze(get_tree(), 0.15)
# 오토로드 등록 필요 없음. 처음 부를 때 루트에 스스로 붙어서, 씬이 바뀌어도 시간이 반드시 원래대로 돌아옵니다.
# 멈추는 시간은 게임 시간이 아니라 실제 시간으로 잼 (Engine.time_scale = 0 이어도 흐름).

static var _inst: HitStop = null
var _end_ms: int = 0


static func freeze(tree: SceneTree, seconds: float) -> void:
	if seconds <= 0.0 or tree == null:
		return
	if _inst == null or not is_instance_valid(_inst):
		_inst = HitStop.new()
		_inst.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_inst)  # 물리 처리 중에 불려도 안전하게
	_inst._end_ms = maxi(_inst._end_ms, Time.get_ticks_msec() + int(seconds * 1000.0))
	Engine.time_scale = 0.0
	_inst.set_process(true)


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _end_ms:
		Engine.time_scale = 1.0
		set_process(false)
