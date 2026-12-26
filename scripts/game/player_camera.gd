class_name PlayerCamera
extends Camera3D
## The three views of the game: from above (the main one), from behind and from the eyes.

## How many metres the view from above moves towards the aim, at the edge of the screen.
const LEAD := Vector2(3.4, 2.4)

## How far one can look up from behind a tank: farther, and the camera would dig itself in. And its room above the ground.
const LOWEST := 0.42
const ABOVE := 0.35

enum { TOP, BEHIND, EYES }

var field: Battlefield
var view := TOP
## Where the player looks in the views from behind and from the eyes.
var yaw := 0.0
var pitch := -0.1
var zoom := 1.0
var _centre := Vector3.INF
var _shake := 0.0
var _higher := 1.0
var _lead := Vector2.ZERO


func _init(on: Battlefield) -> void:
	field = on
	near = 0.08
	far = 420.0
	fov = 50.0
	field.shaken.connect(func(at: Vector3, strength: float) -> void:
		_shake = maxf(_shake, strength * clampf(1.0 - at.distance_to(global_position) / 45.0, 0.0, 1.0)))


## Shakes the picture whatever the distance.
func jolt(strength: float) -> void:
	_shake = maxf(_shake, strength)


func look(by: Vector2) -> void:
	yaw = wrapf(yaw - by.x, -PI, PI)
	pitch = clampf(pitch - by.y, -1.1, 0.9)


## [param at]: feet of the soldier or the middle of the tank; [param eyes]: where the eyes are;
## [param higher]: how many times higher than usual the view from above is;
## [param lead]: where on the screen one aims (-1 to 1): the view from above moves a little that way. It is a place on
## the screen and not in the world, or the view would run away from a finger that keeps still.
func follow(delta: float, at: Vector3, eyes: Vector3, big: bool, higher := 1.0, lead := Vector2.ZERO) -> void:
	_lead = _lead.lerp(lead.clampf(-1.0, 1.0) * LEAD * (1.4 if big else 1.0), 1.0 - exp(-delta * 3.5))
	_higher = lerpf(_higher, higher, 1.0 - exp(-delta * 8.0))
	if _centre == Vector3.INF or _centre.distance_to(at) > 20.0:
		_centre = at
	_centre = _centre.lerp(at, 1.0 - exp(-delta * 10.0))
	if big and view == BEHIND:
		pitch = minf(pitch, LOWEST)
	var turned := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	match view:
		TOP:
			fov = 42.0
			var middle := _centre + Vector3(_lead.x, 0, _lead.y)
			var away := (19.0 if big else 14.0) * maxf(zoom, zoom * _higher)
			transform = Transform3D(Basis.IDENTITY, middle + Vector3(0, away * 0.84, away * 0.56))
			look_at(middle + Vector3(0, 0.6, -0.8))
		BEHIND:
			fov = 60.0
			var pivot := _centre + Vector3(0, 3.0 if big else 1.55, 0)
			var back := turned * (Vector3(0, 0.9, 7.5) if big else Vector3(0.55, 0.25, 2.7))
			var hit := field.cast(pivot, pivot + back * 1.08)
			if not hit.is_empty() and hit["kind"] in ["ground", "wall"]:
				back *= clampf((pivot.distance_to(hit["position"]) - 0.2) / back.length(), 0.12, 1.0)
			var place := pivot + back
			place.y = maxf(place.y, field.terrain.height_at(place.x, place.z) + ABOVE)
			transform = Transform3D(turned, place)
		EYES:
			fov = 68.0
			transform = Transform3D(turned, eyes)
	_shake = maxf(0.0, _shake - delta * 2.2)
	if _shake > 0.0:
		var by := _shake * _shake * (0.12 if view == TOP else 0.03)
		position += basis * Vector3(randf_range(-by, by), randf_range(-by, by), 0)


## The point under a place on the screen.
func point_under(place: Vector2, ignore: Node3D = null) -> Vector3:
	var from := project_ray_origin(place)
	var way := project_ray_normal(place)
	if view != TOP:  # not what stands between the camera and the soldier
		from += way * (0.3 if view == EYES else global_position.distance_to(_centre + Vector3.UP * 1.5))
	var hit := field.cast(from, from + way * 130.0, ignore, view == TOP)
	return hit.get("position", from + way * 130.0)
