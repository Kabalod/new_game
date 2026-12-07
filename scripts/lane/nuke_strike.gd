class_name NukeStrike
extends Node3D
## The castle's "Ядерный удар": a red circle warns for `delay` seconds, then every unit inside
## the circle dies (both sides, flying too). Buildings are not hurt, and units standing in
## `protected_area` (the enemy base) are spared. Made by LaneSide.nuke; frees itself.

const RING_SCENE: PackedScene = preload("res://scenes/effects/stomp_wave.tscn")
const WARNING_COLOR: Color = Color(1.0, 0.15, 0.1, 0.3)
const FLASH_COLOR: Color = Color(1.0, 0.85, 0.4)
const FLASH_TIME: float = 0.8
const KILL_DAMAGE: float = 1.0e9

var caster: Unit
var radius: float = 8.0
var delay: float = 1.5
## X and Z on the ground.
var protected_area: Rect2 = Rect2()

var _warning: MeshInstance3D
var _pulse: Tween


func _ready() -> void:
	_warning = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.05
	disc.material = _material(WARNING_COLOR)
	_warning.mesh = disc
	_warning.position.y = 0.03
	_warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_warning)
	_pulse = create_tween().set_loops()
	_pulse.tween_property(_warning, "transparency", 0.6, 0.25)
	_pulse.tween_property(_warning, "transparency", 0.0, 0.25)
	get_tree().create_timer(delay, false, true).timeout.connect(_explode)


func _explode() -> void:
	_pulse.kill()
	_warning.queue_free()
	var center: Vector3 = global_position
	for node: Node in get_tree().get_nodes_in_group(Unit.GROUP):
		var unit: Unit = node as Unit
		if unit == null or unit.is_dead or unit is LaneBuilding:
			continue
		var at: Vector3 = unit.global_position
		if protected_area.has_point(Vector2(at.x, at.z)):
			continue
		if Vector2(at.x - center.x, at.z - center.z).length() > radius + unit.data.body_radius:
			continue
		var source: Unit = caster if caster != null and is_instance_valid(caster) else null
		unit.take_damage(KILL_DAMAGE, source, true)
	var ring: Node3D = RING_SCENE.instantiate()
	ring.set("end_radius", radius)
	add_child(ring)
	ring.position = Vector3(0.0, 0.1, 0.0)
	_flash()
	get_tree().create_timer(FLASH_TIME + 1.0, false).timeout.connect(queue_free)


## A bright ball that swells and fades.
func _flash() -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var material := _material(FLASH_COLOR)
	material.emission_enabled = true
	material.emission = FLASH_COLOR
	material.emission_energy_multiplier = 3.0
	sphere.material = material
	ball.mesh = sphere
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.scale = Vector3.ONE * 0.5
	add_child(ball)
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(ball, "scale", Vector3(radius, radius * 0.6, radius), FLASH_TIME)
	tween.tween_property(ball, "transparency", 1.0, FLASH_TIME)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
