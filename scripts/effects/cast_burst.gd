class_name CastBurst
extends Node3D
## A short burst at a hero casting a spell (AbilityData.cast_effect): a glowing ring spreads over
## the ground and sparks of the ability's color rise around the caster. Frees itself.
## One scene for every spell: the color comes from the ability (AbilityData.icon_color).

@export var color: Color = Color(0.6, 0.8, 1.0)
@export_range(0.2, 5.0, 0.05) var ring_radius: float = 1.8
@export_range(0.1, 3.0, 0.05) var duration: float = 0.6
@export_range(1, 200) var sparks: int = 28


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_add_ring()
	_add_sparks()
	get_tree().create_timer(duration + 1.0, false).timeout.connect(queue_free)


func _glow(alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color.lightened(0.3), alpha)
	material.vertex_color_use_as_albedo = true
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return material


func _add_ring() -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 4
	torus.material = _glow(0.9)
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.08
	ring.scale = Vector3(0.2, 0.05, 0.2)
	add_child(ring)
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(ring_radius, 0.05, ring_radius), duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "transparency", 1.0, duration)


func _add_sparks() -> void:
	var particles := CPUParticles3D.new()
	particles.amount = sparks
	particles.one_shot = true
	particles.explosiveness = 0.85
	particles.lifetime = duration * 1.4
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particles.emission_ring_axis = Vector3.UP
	particles.emission_ring_radius = 0.7
	particles.emission_ring_inner_radius = 0.4
	particles.emission_ring_height = 0.1
	particles.direction = Vector3.UP
	particles.spread = 15.0
	particles.initial_velocity_min = 2.0
	particles.initial_velocity_max = 3.5
	particles.gravity = Vector3(0.0, -1.5, 0.0)
	particles.tangential_accel_min = 2.0
	particles.tangential_accel_max = 4.0
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	var spark := SphereMesh.new()
	spark.radius = 0.07
	spark.height = 0.14
	spark.radial_segments = 6
	spark.rings = 3
	spark.material = _glow(1.0)
	particles.mesh = spark
	particles.position.y = 0.3
	add_child(particles)
	particles.emitting = true
