class_name GogomotionSmoke
extends MultiMeshInstance3D
## All dust of a scene in one draw call. Whoever shows it says every frame which puffs there are.

const FLOATS := 20 # 12 for where it is, 4 for its colour, 4 for age, seed, stretch and strength

var _numbers := PackedFloat32Array()
var _count := 0


func _init(most := 512) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = preload("smoke.gdshader")
	var quad := QuadMesh.new()
	quad.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = most
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3.ONE * -1.0e4, Vector3.ONE * 2.0e4)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_numbers.resize(most * FLOATS)


func begin() -> void:
	_count = 0


## A puff at `at`, `wide` across and drawn out along `way`. `age` runs from 0 to 1.
func puff(at: Vector3, wide: float, way: Vector3, age: float, dice: float, color: Color, strength := 1.0, stretch := 1.6) -> void:
	if _count >= multimesh.instance_count or strength <= 0.004:
		return
	var x := (way.normalized() if way.length() > 0.001 else Vector3.RIGHT) * wide
	var n := _count * FLOATS
	for v: float in [x.x, 0.0, 0.0, at.x, x.y, wide, 0.0, at.y, x.z, 0.0, wide, at.z, color.r, color.g, color.b, 1.0, age, dice, stretch, strength]:
		_numbers[n] = v
		n += 1
	_count += 1


func end() -> void:
	multimesh.visible_instance_count = _count
	if _count:
		multimesh.buffer = _numbers
