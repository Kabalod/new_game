class_name InvulnerableShell
extends MeshInstance3D
## A golden see-through shell around a unit while it can't be hurt (invulnerability potion).

const COLOR: Color = Color(1.0, 0.85, 0.3, 0.35)
const NODE_NAME: StringName = &"InvulnerableShell"


static func show_on(unit: Unit, seconds: float) -> void:
	var old: Node = unit.get_node_or_null(NodePath(NODE_NAME))
	if old != null:
		old.queue_free()
	var shell := InvulnerableShell.new()
	shell.name = NODE_NAME
	var sphere := SphereMesh.new()
	sphere.radius = unit.data.body_radius + 0.45
	sphere.height = 2.6
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = COLOR
	sphere.material = material
	shell.mesh = sphere
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.position.y = 0.9
	unit.add_child(shell)
	unit.get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if is_instance_valid(shell):
			shell.queue_free())
