class_name UnitModel
extends RefCounted
## The unit's 3D model with animations (UnitData.model). Owned by Unit (not a node).
## Replaces the simple shapes under "Visual" with the model, hides the parts this kind doesn't
## carry, puts items in its hands, adds a ring in the side's color under the feet and plays
## idle / move / attack / cast / work / death. Visual itself stays: UnitLook still scales it
## (buffs, death), makes it see-through (invisibility) and lights it up (selection, hits).

const BLEND_TIME: float = 0.15
## Faster than this counts as walking, m/s.
const MOVE_THRESHOLD: float = 0.2
## Limits of how much an attack or cast animation is sped up or slowed down to fit its time.
const ACTION_SPEED_MIN: float = 0.6
const ACTION_SPEED_MAX: float = 3.0
const RING_ALPHA: float = 0.55

## Set while the unit works (the builder at a site): anim_work instead of idle.
var working: bool = false

var _unit: Unit
var _data: UnitModelData
var _visual: Node3D
var _player: AnimationPlayer
var _current: StringName = &""
var _action_left: float = 0.0

static var _ring_materials: Dictionary = {}


## Puts the model of `unit.data.model` in place of the shapes under "Visual"; null if the unit
## has no model.
static func attach(unit: Unit) -> UnitModel:
	if unit.data == null or unit.data.model == null or unit.data.model.scene == null:
		return null
	var visual: Node3D = unit.get_node_or_null("Visual") as Node3D
	if visual == null:
		return null
	var result := UnitModel.new()
	result._unit = unit
	result._data = unit.data.model
	result._visual = visual
	for child: Node in visual.get_children():
		visual.remove_child(child)
		child.queue_free()
	var model: Node3D = make_static(result._data)
	model.name = "Model"
	visual.add_child(model)
	result._player = model.find_children("*", "AnimationPlayer", true, false).front() as AnimationPlayer \
		if not model.find_children("*", "AnimationPlayer", true, false).is_empty() else null
	if result._player != null:
		result._prepare_loops()
		result._play(result._data.anim_idle, 1.0)
	return result


## The model as a plain node tree (scaled, turned, parts hidden, hand items in place), without
## the unit: also used for the build-button pictures. Its AnimationPlayer starts with idle.
static func make_static(data: UnitModelData) -> Node3D:
	var model: Node3D = data.scene.instantiate()
	model.scale = Vector3.ONE * data.scale
	model.rotation.y = deg_to_rad(data.turn_degrees)
	for part: String in data.hidden_parts:
		var node: Node3D = model.find_child(part, true, false) as Node3D
		if node != null:
			node.visible = false
	var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		var skeleton: Skeleton3D = skeletons[0] as Skeleton3D
		_hold(skeleton, data.right_hand, data.right_hand_bone)
		_hold(skeleton, data.left_hand, data.left_hand_bone)
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		var player: AnimationPlayer = players[0] as AnimationPlayer
		if player.has_animation(data.anim_idle):
			player.autoplay = data.anim_idle
	return model


static func _hold(skeleton: Skeleton3D, item: PackedScene, bone: StringName) -> void:
	if item == null or skeleton.find_bone(bone) < 0:
		return
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	attachment.add_child(item.instantiate())


## Box around every mesh of `root`, in root's own space (works before it is in a scene).
static func local_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for node: Node in root.find_children("*", "VisualInstance3D", true, false):
		var instance := node as VisualInstance3D
		var to_root: Transform3D = Transform3D.IDENTITY
		var walker: Node = instance
		while walker != root and walker is Node3D:
			to_root = (walker as Node3D).transform * to_root
			walker = walker.get_parent()
		var box: AABB = to_root * instance.get_aabb()
		result = box if first else result.merge(box)
		first = false
	if first:
		return AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)
	return result


## A flat ring of `color` under the feet (the side's color), so armies are easy to tell apart.
func set_team_color(color: Color) -> void:
	var old: Node = _visual.get_node_or_null("TeamRing")
	if old != null:
		old.free()
	var key: String = color.to_html()
	if not _ring_materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(color, RING_ALPHA)
		_ring_materials[key] = material
	var ring := MeshInstance3D.new()
	ring.name = "TeamRing"
	var torus := TorusMesh.new()
	torus.inner_radius = _unit.data.body_radius * 0.85
	torus.outer_radius = _unit.data.body_radius * 1.1
	torus.rings = 24
	torus.ring_segments = 4
	torus.material = _ring_materials[key]
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.05, 1.0)
	ring.position.y = 0.03
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(ring)


## Every frame (physics): idle, walk or work, unless an attack or cast is playing.
func update(delta: float) -> void:
	if _player == null or _unit.is_dead:
		return
	if _action_left > 0.0:
		_action_left -= delta
		return
	var speed: float = Vector2(_unit.velocity.x, _unit.velocity.z).length()
	if speed > MOVE_THRESHOLD:
		_play(_data.anim_move, clampf(speed / _data.move_anim_speed, 0.5, 2.0))
	elif working:
		_play(_data.anim_work, 1.0)
	else:
		_play(_data.anim_idle, 1.0)


## An attack swing or a cast that lasts `duration` seconds (the animation is fit to it).
func play_action(animation: StringName, duration: float) -> void:
	if _player == null or not _player.has_animation(animation):
		return
	var length: float = _player.get_animation(animation).length
	var speed: float = clampf(length / maxf(duration, 0.05), ACTION_SPEED_MIN, ACTION_SPEED_MAX)
	_play(animation, speed, true)
	_action_left = length / speed


func play_attack(duration: float) -> void:
	play_action(_data.anim_attack, duration)


## `animation` empty = the model's own cast animation.
func play_cast(animation: StringName = &"") -> void:
	var name: StringName = animation if animation != &"" else _data.anim_cast
	if _player == null or not _player.has_animation(name):
		return
	play_action(name, _player.get_animation(name).length)


## The attack was cancelled: back to idle or walking at once.
func stop_action() -> void:
	_action_left = 0.0


## Plays the death animation; returns how long it lasts (0 without a model player).
func play_death() -> float:
	_action_left = 0.0
	working = false
	if _player == null or not _player.has_animation(_data.anim_death):
		return 0.0
	_play(_data.anim_death, 1.0, true)
	return _player.get_animation(_data.anim_death).length


## Back to life (a hero bought again): starts from idle.
func reset() -> void:
	_current = &""
	_action_left = 0.0


func _play(animation: StringName, speed: float, restart: bool = false) -> void:
	if not _player.has_animation(animation):
		return
	if animation == _current and not restart:
		_player.speed_scale = speed
		return
	_current = animation
	_player.play(animation, BLEND_TIME)
	_player.speed_scale = speed
	if restart:
		_player.seek(0.0, true)


## Idle, walking and work repeat. (The animations are shared by every unit with this model file;
## attacks and casts are cut off by `_action_left`, so a looping one does no harm.)
func _prepare_loops() -> void:
	for name: StringName in [_data.anim_idle, _data.anim_move, _data.anim_work]:
		if _player.has_animation(name):
			_player.get_animation(name).loop_mode = Animation.LOOP_LINEAR
