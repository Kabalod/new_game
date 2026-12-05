class_name SelectionRing
extends MeshInstance3D
## Ring on the ground under the selected unit: green for ours, red for enemies.

const OWN_COLOR: Color = Color(0.3, 1.0, 0.35)
const ENEMY_COLOR: Color = Color(1.0, 0.3, 0.25)


## Sizes the ring to the unit and sets its color.
func setup(unit: Unit, is_enemy: bool) -> void:
	var size: float = unit.data.body_radius + 0.25
	scale = Vector3(size, 1.0, size)
	position = Vector3(0.0, 0.08, 0.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = ENEMY_COLOR if is_enemy else OWN_COLOR
	material_override = material
