class_name Zone
extends MeshInstance3D
## A mark on the sand covering exactly the ground an attack will hit. The shader measures distance to the
## weapon's real path, the same way CombatSim does.

const LONGEST := 128
const CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 lines[128];
uniform int count = 0;
uniform float radius = 0.4;
uniform vec4 tint : source_color = vec4(1.0);
uniform float fill = 0.1;
uniform float edge = 0.5;
varying vec2 at;
void vertex() { at = VERTEX.xz; }
void fragment() {
	float d = 1e6;
	for (int i = 0; i < count; i++) {
		vec2 a = lines[i].xy;
		vec2 ab = lines[i].zw - a;
		float t = clamp(dot(at - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
		d = min(d, distance(at, a + ab * t));
	}
	d -= radius;
	float soft = max(fwidth(d), 0.004);
	float inside = 1.0 - smoothstep(-soft, soft, d);
	float rim = inside * smoothstep(-0.075 - soft, -0.075 + soft, d);
	float glow = inside * smoothstep(-0.45, 0.0, d) * fill;
	float near = smoothstep(0.35, 0.8, length(at));
	ALBEDO = tint.rgb;
	ALPHA = clamp(max(fill * inside + glow, rim * edge) * near, 0.0, 1.0);
}"""

static var _shader: Shader
var zone := {"lines": [], "radius": 0.0}
var _key := []
var _paint := ShaderMaterial.new()


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	_paint.shader = _shader
	var plane := PlaneMesh.new()
	plane.size = Vector2(26, 26)
	mesh = plane
	material_override = _paint
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func show_move(f: Fighter, move: String, anim: String, target_radius: float) -> void:
	var key := [move, anim, snappedf(f.haste(), 0.01), f.speed_scale]
	if key == _key: return
	_key = key
	zone = Blade.zone(f, move, anim, target_radius)
	var packed := PackedVector4Array()
	for s: Array in zone.lines.slice(0, LONGEST): packed.append(Vector4(s[0].x, s[0].y, s[1].x, s[1].y))
	var used := packed.size()
	var far := 0.0
	for v in packed: far = maxf(far, maxf(maxf(absf(v.x), absf(v.y)), maxf(absf(v.z), absf(v.w))))
	(mesh as PlaneMesh).size = Vector2.ONE * 2.0 * (far + zone.radius + 0.1)   # no bigger than needed, it costs per pixel
	packed.resize(LONGEST)
	_paint.set_shader_parameter("lines", packed)
	_paint.set_shader_parameter("count", used)
	_paint.set_shader_parameter("radius", zone.radius)


func paint(color: Color, fill: float, edge: float) -> void:
	_paint.set_shader_parameter("tint", color)
	_paint.set_shader_parameter("fill", fill)
	_paint.set_shader_parameter("edge", edge)


func covers(at: Vector2) -> bool:
	return Blade.in_zone(zone, Vector2(at.x - global_position.x, at.y - global_position.z).rotated(global_rotation.y))
