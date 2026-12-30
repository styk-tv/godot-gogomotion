class_name GogomotionShapes
extends Node3D
## Plain shapes from a pool: everything the stage shows is drawn anew each frame from numbers.

# Colours of what is drawn. A game may set its own before it begins: `GogomotionShapes.TENSION = Color.CRIMSON`.
static var GROUND := Color("0A0B0D")
static var SHAPE := Color("C9CDD2") ## Bodies, dust, debris.
static var LINE := Color("8A9199")
static var TENSION := Color("FF8A1F") ## Rings, sparks, warnings, and the flash of a body.
static var DONE := Color("3FA7FF")

var _pool: Array[MeshInstance3D] = []
var _used := 0
var _paints := {}
var _tori := {}
var _box := BoxMesh.new()
var _ball := _make_ball()
var _arrow := PrismMesh.new()
var _wedges: Array = range(9).map(func(i: int) -> ArrayMesh: return _make_taper(lerpf(1.0, 0.2, i / 8.0), 1.0, 1.0))
var _ribbon := _make_taper(0.45, 0.0, 0.0)
var _fade := _make_taper(1.0, 0.0, 0.0)
var smoke := GogomotionSmoke.new()


func begin_drawing() -> void:
	_used = 0
	if not smoke.get_parent():
		add_child(smoke)
	smoke.begin()


func end_drawing() -> void:
	smoke.end()
	for i in range(_used, _pool.size()):
		_pool[i].visible = false


## Godot sends positions to the renderer once per frame; filming draws in between.
func push_transforms() -> void:
	for i in _used:
		_pool[i].force_update_transform()


func shape(mesh: Mesh, at: Vector3, turn: Basis, color: Color, alpha := 1.0, shaded := false, through := false) -> void:
	if alpha <= 0.004:
		return
	if _used == _pool.size():
		var fresh := MeshInstance3D.new()
		fresh.material_override = ShaderMaterial.new()
		fresh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fresh)
		_pool.append(fresh)
	var node := _pool[_used]
	_used += 1
	node.mesh = mesh
	node.visible = true
	node.transform = Transform3D(turn, at)
	var paint: ShaderMaterial = node.material_override
	paint.shader = _paint(shaded, alpha < 0.996 or mesh == _ribbon or mesh == _fade, through)
	paint.set_shader_parameter("paint", Color(color, clampf(alpha, 0.0, 1.0)))


## Own shaders instead of StandardMaterial3D: that one applies a changed mode only once per
## main loop, so when many frames are filmed in one loop nothing would ever turn transparent.
func _paint(shaded: bool, clear: bool, through := false) -> Shader:
	var kind := int(shaded) + 2 * int(clear) + 4 * int(through)
	if not _paints.has(kind):
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode %s;\nuniform vec4 paint : source_color;\nvoid fragment() {\n\tALBEDO = paint.rgb;\n\tROUGHNESS = 1.0;\n%s}\n" % [
			("diffuse_burley" if shaded else "unshaded") + (", depth_test_disabled" if through else ""), "\tALPHA = paint.a * COLOR.a;\n" if clear else ""]
		_paints[kind] = shader
	return _paints[kind]


func box(at: Vector3, size: Vector3, color: Color, alpha := 1.0, turn := Basis.IDENTITY, shaded := false, through := false) -> void:
	shape(_box, at, turn * Basis.from_scale(size), color, alpha, shaded, through)


func ball(at: Vector3, wide: float, color: Color, alpha := 1.0) -> void:
	shape(_ball, at, Basis.from_scale(Vector3.ONE * wide), color, alpha)


func line(from: Vector3, to: Vector3, color: Color, alpha := 1.0, thick := 0.045) -> void:
	var way := to - from
	if way.length() > 0.001:
		var turn := Basis(Quaternion(Vector3.RIGHT, way.normalized())) if way.normalized().dot(Vector3.RIGHT) > -0.9999 else Basis.IDENTITY
		box((from + to) * 0.5, Vector3(way.length() + thick * 0.5, thick, thick), color, alpha, turn)


func ring(at: Vector3, radius: Vector2, color: Color, alpha := 1.0, lying := false, thick := 0.045) -> void:
	if radius.x < 0.03:
		return
	var turn := Basis.IDENTITY if lying else Basis(Vector3.RIGHT, PI * 0.5)
	shape(_torus(thick / radius.x), at, Basis.from_scale(Vector3(radius.x, radius.x if lying else radius.y, radius.x if lying else 1.0)) * turn, color, alpha)


func hoop(at: Vector3, radius: float, color: Color, alpha: float, turn: Basis, thick := 0.045) -> void:
	shape(_torus(thick / maxf(radius, 0.05)), at, turn * Basis.from_scale(Vector3.ONE * radius), color, alpha)


func _torus(thin: float) -> TorusMesh:
	var key := snappedf(minf(0.45, thin), 0.01)
	if not _tori.has(key):
		var torus := TorusMesh.new()
		torus.outer_radius = 1.0
		torus.inner_radius = 1.0 - 2.0 * maxf(key, 0.01)
		torus.rings = 40
		torus.ring_segments = 6
		_tori[key] = torus
	return _tori[key]


## The twelve edges of a box.
func frame(at: Vector3, size: Vector3, color: Color, alpha := 1.0, thick := 0.045, turn := Basis.IDENTITY, through := false) -> void:
	for axis in 3:
		for a: float in [-0.5, 0.5]:
			for b: float in [-0.5, 0.5]:
				var off := Vector3.ZERO
				off[(axis + 1) % 3] = a * size[(axis + 1) % 3]
				off[(axis + 2) % 3] = b * size[(axis + 2) % 3]
				var long := Vector3.ONE * thick
				long[axis] = size[axis] + thick
				box(at + turn * off, long, color, alpha, turn, false, through)


func _make_ball() -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 20
	m.rings = 10
	return m


## A box from -x to the origin that gets `thin` at its far end, where it can also fade out.
func _make_taper(thin: float, far_alpha: float, deep: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(x: int, y: int, z: int) -> Vector3:
		return Vector3(-1.0 + x, (y - 0.5) * (1.0 if x else thin), (z - 0.5) * deep)
	# front, back, top, bottom, near end, far end, each seen from outside
	var sides := [[[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]], [[1, 0, 0], [0, 0, 0], [0, 1, 0], [1, 1, 0]], [[0, 1, 1], [1, 1, 1], [1, 1, 0], [0, 1, 0]],
		[[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], [[1, 0, 1], [1, 0, 0], [1, 1, 0], [1, 1, 1]], [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0]]]
	for side: Array in sides.slice(0, 6 if deep > 0.0 else 2):
		for n: int in [0, 2, 1, 0, 3, 2]: # clockwise, as Godot wants it
			var c: Array = side[n]
			st.set_color(Color(1, 1, 1, 1.0 if c[0] else far_alpha))
			st.add_vertex(corner.call(c[0], c[1], c[2]))
	st.generate_normals()
	return st.commit()
