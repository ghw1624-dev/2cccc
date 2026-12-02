class_name HitFlash
extends Node
# 피격 시 잠깐 하얗게 번쩍이는 효과 (Godot 4.x)
# 원본 스프라이트 위에 같은 모양의 하얀 스프라이트를 겹쳐서 보여준 뒤 빠르게 투명해지게 합니다.
# 상태효과 색(modulate)이나 애니메이션과 충돌하지 않아요. 씬에 따로 만들 필요 없이 코드(boss.gd, misa.gd)가 만들어 써요.
#
# 사용: var f := HitFlash.new(); add_child(f); f.setup(애니메이티드스프라이트); ... f.flash(0.12)

const SHADER_CODE := "shader_type canvas_item;\nuniform float flash : hint_range(0.0, 1.0) = 0.0;\nvoid fragment() {\n\tCOLOR = vec4(1.0, 1.0, 1.0, texture(TEXTURE, UV).a * flash);\n}\n"

var _source: AnimatedSprite2D
var _overlay: AnimatedSprite2D
var _material: ShaderMaterial
var _tween: Tween


func setup(source: AnimatedSprite2D) -> void:
	_source = source
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader

	_overlay = AnimatedSprite2D.new()
	_overlay.material = _material
	_overlay.visible = false
	source.add_child(_overlay)  # 원본 스프라이트의 자식이라 위치/크기를 그대로 따라가고, 원본 위에 그려짐
	set_process(false)


# duration(초) 동안 하얗게 번쩍였다가 사라짐
func flash(duration: float = 0.12) -> void:
	if _overlay == null or not is_instance_valid(_source) or _source.sprite_frames == null:
		return
	_overlay.sprite_frames = _source.sprite_frames
	_sync()
	_overlay.visible = true
	set_process(true)  # 번쩍이는 동안 원본의 애니메이션/방향을 계속 따라 맞춤
	_material.set_shader_parameter("flash", 1.0)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_material, "shader_parameter/flash", 0.0, maxf(duration, 0.01))
	_tween.tween_callback(_end)


func _end() -> void:
	_overlay.visible = false
	set_process(false)


func _process(_delta: float) -> void:
	if is_instance_valid(_source):
		_sync()


# 원본 스프라이트와 같은 애니메이션, 프레임, 방향으로 맞춤
func _sync() -> void:
	if _overlay.animation != _source.animation:
		_overlay.animation = _source.animation
	_overlay.frame = _source.frame
	_overlay.flip_h = _source.flip_h
	_overlay.flip_v = _source.flip_v
	_overlay.centered = _source.centered
	_overlay.offset = _source.offset
