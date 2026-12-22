class_name RainEffect
extends CanvasLayer
# 비 이펙트 (Godot 4.x) - 화면 전체에 빗줄기가 내림. 그림 없이 코드가 빗줄기를 만들어요.
#
# 사용법
#   1) 2스테이지 맵 씬(stage2_rain.tscn)에 CanvasLayer 노드를 추가하고 이 스크립트를 붙입니다. (이름: Rain 등)
#   2) 체력바 같은 UI(HUD)보다 '아래'에 그려지게 하려면, Layer 값을 HUD 의 Layer 보다 작게 하세요 (HUD 가 1이면 비는 0 이하).
#      Layer 값이 같다면 트리에서 더 위(먼저)에 있는 노드가 아래에 그려져요.
#   3) 먼 비(작고 느리고 흐림)와 가까운 비(굵고 빠르고 진함) 두 겹이라 입체감이 있어요.
# 카메라와 상관없이 화면에 붙어서 내리는 비입니다 (플레이어가 움직여도 비는 계속 같은 자리에서 내려옴).
# 코드에서 세기를 바꾸려면: $Rain.set_intensity(2.0) / $Rain.set_enabled(false) / $Rain.set_storm(true)
# 보스가 2페이즈에 들어가면(보스의 phase_changed 신호) 자동으로 폭우로 바뀝니다 (아래 '보스 2페이즈' 설정). "boss" 그룹의 보스를 자동으로 찾아요.

@export var enabled: bool = true
@export_range(0.0, 3.0) var intensity: float = 1.0   # 비의 양 배율 (0 = 안 내림, 1 = 기본, 2 = 폭우)
@export var wind: float = 0.2                        # 바람: 빗줄기가 기우는 정도 (0 = 수직, 양수 = 오른쪽으로 기움, 음수 = 왼쪽)
@export var tint_color: Color = Color(0.05, 0.1, 0.2, 0.0)  # 화면 전체에 입히는 어두운 푸른빛. 알파(마지막 값)를 0.1~0.3 으로 올리면 비 오는 분위기가 나요 (0이면 끔)
@export var rain_sound: AudioStream                  # 빗소리 (반복 재생). 파일의 Loop 를 켜 두세요
@export var rain_volume_db: float = -8.0
@export var sound_bus: StringName = &"Master"

@export_group("보스 2페이즈 (폭우)")
@export var storm_on_boss_phase: bool = true         # 보스가 2페이즈가 되면 폭우로 바뀜
@export var boss_group: StringName = &"boss"         # 이 그룹의 보스가 보내는 phase_changed 신호를 기다림
@export var storm_multiplier: float = 2.5            # 폭우일 때 비의 양 배율 (평소의 몇 배. 2.5 = 2.5배)
@export var storm_speed_multiplier: float = 1.15     # 추가되는 빗줄기가 평소보다 빠른 정도
@export var storm_tint_alpha: float = 0.22           # 폭우일 때 화면이 어두워지는 정도(알파). 평소 tint_color 의 알파보다 크게
@export var storm_volume_boost_db: float = 5.0       # 폭우일 때 빗소리가 커지는 정도(dB)
@export var storm_transition_time: float = 2.0       # 폭우로 바뀌는 데 걸리는 시간(초). 이 동안 서서히 어두워지고 소리가 커지며, 비는 위에서부터 점점 늘어남

@export_group("먼 비 (뒤쪽, 작고 흐림)")
@export var far_amount: int = 220                    # 빗방울 개수 (intensity 가 곱해짐)
@export var far_speed: float = 750.0                 # 떨어지는 속도(px/s)
@export var far_color: Color = Color(0.75, 0.85, 1.0, 0.28)
@export var far_scale_min: float = 0.5               # 빗줄기 크기 배율 (1 = 길이 24px)
@export var far_scale_max: float = 0.85

@export_group("가까운 비 (앞쪽, 굵고 빠름)")
@export var near_amount: int = 110
@export var near_speed: float = 1350.0
@export var near_color: Color = Color(0.85, 0.92, 1.0, 0.55)
@export var near_scale_min: float = 1.0
@export var near_scale_max: float = 1.7

var _far: CPUParticles2D = null
var _near: CPUParticles2D = null
var _tint: ColorRect = null
var _sound: AudioStreamPlayer = null
var _texture: ImageTexture = null
var _storm: bool = false
var _storm_far: CPUParticles2D = null
var _storm_near: CPUParticles2D = null
var _fx_tween: Tween = null


func _ready() -> void:
	_texture = _make_streak_texture()
	_tint = ColorRect.new()
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_tint)
	if rain_sound != null:
		_sound = AudioStreamPlayer.new()
		_sound.stream = rain_sound
		_sound.volume_db = rain_volume_db
		_sound.bus = sound_bus
		add_child(_sound)
	get_viewport().size_changed.connect(_rebuild)
	_rebuild()
	if storm_on_boss_phase:
		_connect_boss.call_deferred()  # 보스가 씬에 다 들어온 뒤에 찾음


# 보스의 2페이즈 신호에 연결 (이미 2페이즈면 바로 폭우)
func _connect_boss() -> void:
	for n in get_tree().get_nodes_in_group(boss_group):
		if n.has_signal("phase_changed") and not n.phase_changed.is_connected(_on_boss_phase_changed):
			n.phase_changed.connect(_on_boss_phase_changed)
		if "phase" in n and int(n.phase) >= 2:
			set_storm(true)


func _on_boss_phase_changed(new_phase: int) -> void:
	set_storm(new_phase >= 2)


# 폭우 켜기/끄기: 비가 위에서부터 점점 늘어나고, 화면이 서서히 어두워지고, 빗소리가 커짐
func set_storm(on: bool) -> void:
	if on == _storm:
		return
	_storm = on
	_build_storm(false)  # 한꺼번에 채우지 않고 위에서부터 서서히 늘어나게 함
	if _fx_tween != null:
		_fx_tween.kill()
	_fx_tween = create_tween().set_parallel(true)
	var t: float = maxf(storm_transition_time, 0.01)
	if _tint != null:
		_tint.visible = enabled
		_tint.color = Color(tint_color.r, tint_color.g, tint_color.b, _tint.color.a)
		_fx_tween.tween_property(_tint, "color:a", storm_tint_alpha if on else tint_color.a, t)
	if _sound != null:
		_fx_tween.tween_property(_sound, "volume_db", rain_volume_db + (storm_volume_boost_db if on else 0.0), t)


func set_intensity(value: float) -> void:
	intensity = maxf(value, 0.0)
	_rebuild()


func set_enabled(on: bool) -> void:
	enabled = on
	_rebuild()


# 화면 크기에 맞춰 빗줄기 발생기를 다시 만듦 (처음, 창 크기가 바뀔 때, 세기를 바꿀 때)
func _rebuild() -> void:
	for p in [_far, _near, _storm_far, _storm_near]:
		if is_instance_valid(p):
			p.queue_free()
	_far = null
	_near = null
	_storm_far = null
	_storm_near = null
	var tint_a: float = storm_tint_alpha if _storm else tint_color.a
	_tint.color = Color(tint_color.r, tint_color.g, tint_color.b, tint_a)
	_tint.visible = enabled and tint_a > 0.0
	if _sound != null:
		if enabled and not _sound.playing:
			_sound.play()
		elif not enabled:
			_sound.stop()
	if not enabled or intensity <= 0.0:
		return
	_far = _make_emitter(far_amount, far_speed, far_color, far_scale_min, far_scale_max)
	_near = _make_emitter(near_amount, near_speed, near_color, near_scale_min, near_scale_max)
	_build_storm(true)


# 폭우일 때 평소 비에 더해지는 빗줄기 (평소의 (storm_multiplier - 1)배가 추가돼서 합쳐서 storm_multiplier 배)
func _build_storm(prefill: bool) -> void:
	for p in [_storm_far, _storm_near]:
		if is_instance_valid(p):
			p.queue_free()
	_storm_far = null
	_storm_near = null
	if not _storm or not enabled or intensity <= 0.0:
		return
	var extra: float = maxf(storm_multiplier - 1.0, 0.0)
	_storm_far = _make_emitter(int(far_amount * extra), far_speed * storm_speed_multiplier, far_color, far_scale_min, far_scale_max, prefill)
	_storm_near = _make_emitter(int(near_amount * extra), near_speed * storm_speed_multiplier, near_color, near_scale_min, near_scale_max, prefill)


func _make_emitter(amount: int, speed: float, color: Color, scale_min: float, scale_max: float, prefill: bool = true) -> CPUParticles2D:
	var size: Vector2 = get_viewport().get_visible_rect().size
	var p := CPUParticles2D.new()
	var dir := Vector2(wind, 1.0).normalized()
	var fall_time: float = (size.y + 120.0) / maxf(speed, 1.0)
	p.amount = maxi(int(amount * intensity), 1)
	p.lifetime = fall_time
	p.preprocess = fall_time if prefill else 0.0  # 시작하자마자 화면 전체에 비가 이미 내리고 있게 함 (폭우가 시작될 때만 위에서부터 채움)
	p.texture = _texture
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	# 바람 때문에 옆으로 밀리는 만큼 발생 구역을 넓히고 반대쪽으로 옮겨서, 화면 어디든 고르게 내리게 함
	var drift: float = absf(wind) * size.y
	p.emission_rect_extents = Vector2(size.x * 0.5 + drift * 0.5 + 80.0, 2.0)
	p.position = Vector2(size.x * 0.5 - wind * size.y * 0.5, -40.0)
	p.direction = dir
	p.spread = 2.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed * 0.9
	p.initial_velocity_max = speed * 1.1
	p.particle_flag_align_y = true           # 빗줄기가 떨어지는 방향으로 길게 기울어짐
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	p.color = color
	p.local_coords = true
	add_child(p)
	p.emitting = true
	return p


# 위쪽은 투명하고 아래쪽(떨어지는 쪽)이 진한 가는 줄 그림을 코드로 만듦
func _make_streak_texture() -> ImageTexture:
	var w: int = 2
	var h: int = 24
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var a: float = float(y) / float(h - 1)
		for x in w:
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	return ImageTexture.create_from_image(img)
