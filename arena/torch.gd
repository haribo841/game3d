class_name Torch
extends Node3D
## A wall torch: a wooden stick, a blocky flame and a flickering orange light.

var light: OmniLight3D
var flame: MeshInstance3D
var core: MeshInstance3D
var base_energy := 1.6
var _t := 0.0
var _seed := 0.0


func _ready() -> void:
	_seed = randf() * 100.0
	var stick := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.07, 0.5, 0.07)
	stick.mesh = sm
	stick.material_override = Arena._mat(Arena.WOOD, 2.0)
	stick.position = Vector3(0, -0.2, 0)
	stick.rotation_degrees = Vector3(-18, 0, 0)
	add_child(stick)
	flame = _glow(Vector3(0.16, 0.26, 0.16), Color(1.0, 0.45, 0.1))
	flame.position = Vector3(0, 0.12, -0.08)
	core = _glow(Vector3(0.08, 0.16, 0.08), Color(1.0, 0.85, 0.4))
	core.position = Vector3(0, 0.08, -0.08)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.32)
	light.light_energy = base_energy
	light.omni_range = 10.0
	light.omni_attenuation = 1.1
	light.position = Vector3(0, 0.3, -0.25)
	add_child(light)


func _glow(size: Vector3, colour: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t += delta
	var n := sin(_t * 13.0 + _seed) * 0.5 + sin(_t * 7.3 + _seed * 2.0) * 0.35 + sin(_t * 23.0) * 0.15
	light.light_energy = base_energy * (0.88 + 0.12 * n)
	flame.scale = Vector3(1.0, 1.0 + 0.18 * n, 1.0)
	flame.rotation.y = _t * 2.0
	core.rotation.y = -_t * 3.0
