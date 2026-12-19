class_name BroadcastCamera
extends RefCounted

## The live screen's broadcast camera (U12, docs/ui-design.md §6.11 "The broadcast court"): a
## fixed pinhole camera high behind one end line, which projects world points (metres, Y up,
## the net the plane x = 0) onto a 2D canvas. The court, the free zone, the lines, the players'
## floor marks, the net and the ball all go through `to_screen`, so they share one perspective.
## It is pure maths (no node), so it can be tested and reused by any view.
##
## The camera stands behind the x < 0 end line on the court's long axis, looking down the court:
## world +Z is screen right, +X is away from the viewer (up the screen). `fit` scales and
## centres the picture so the points that matter (by default the court and its net) fill a
## rectangle; the scale and offset don't change the perspective, only its size and place.

## Where the camera stands and what it looks at, for the standard court: 5.5 m behind the end
## line, 16 m up, aimed 1.2 m past the net (the approved style frame's camera).
const STANDARD_EYE := Vector3(-14.5, 16.0, 0.0)
const STANDARD_TARGET := Vector3(1.2, 0.0, 0.0)

var eye: Vector3
var target: Vector3
## The camera's axes in world space: forward (into the picture), right and up on the screen.
var forward: Vector3
var right: Vector3
var up: Vector3
## Pixels per unit of the image plane (a focal length in pixels) and the screen point the
## optical axis passes through, both set by `fit`.
var focal: float = 1.0
var centre: Vector2 = Vector2.ZERO

func _init(eye_at: Vector3 = STANDARD_EYE, look_at: Vector3 = STANDARD_TARGET) -> void:
	eye = eye_at
	target = look_at
	forward = (target - eye).normalized()
	right = forward.cross(Vector3.UP).normalized()
	up = right.cross(forward)

## The camera for `court` (the standard court's camera moved with the end line, so a smaller
## court is seen from the same distance behind it).
static func for_court(court: CourtGeometry) -> BroadcastCamera:
	var shift := court.half_length - CourtGeometry.HALF_LENGTH
	return BroadcastCamera.new(STANDARD_EYE - Vector3(shift, 0.0, 0.0), STANDARD_TARGET)

## Distance in front of the camera along its axis (larger is farther away); a point behind it
## gives zero or less. Painters sort by this, far first.
func depth(world: Vector3) -> float:
	return (world - eye).dot(forward)

## Where `world` falls on the image plane at unit focal length, screen axes (x right, y down).
func project(world: Vector3) -> Vector2:
	var d := world - eye
	var z := maxf(d.dot(forward), 0.01)
	return Vector2(d.dot(right) / z, -d.dot(up) / z)

## Where `world` lands on the canvas, after `fit`.
func to_screen(world: Vector3) -> Vector2:
	return centre + project(world) * focal

## How many pixels a metre spans at `world` (across the view, at that depth): sizes of markers
## and line widths shrink with distance by this.
func pixels_per_metre(world: Vector3) -> float:
	return focal / maxf(depth(world), 0.01)

## Scales and centres the projection so `points` (world positions) fit inside `rect`, keeping
## the perspective. With no points, the standard framing: `court`'s floor, the free zone just
## past its sidelines, and the net's posts.
func fit(rect: Rect2, points: Array = [], court: CourtGeometry = null) -> void:
	if points.is_empty():
		points = framing_points(court if court != null else CourtGeometry.standard())
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point in points:
		var p := project(point)
		low = low.min(p)
		high = high.max(p)
	var span := (high - low).max(Vector2(0.0001, 0.0001))
	focal = minf(rect.size.x / span.x, rect.size.y / span.y)
	centre = rect.get_center() - (low + high) * 0.5 * focal

## The points the standard framing keeps in view: the floor a little past the court's lines and
## the tops of the net's posts.
static func framing_points(court: CourtGeometry) -> Array:
	var x := court.half_length + 1.0
	var z := court.half_width + 1.4
	var post := court.half_width + 1.0
	return [Vector3(-x, 0.0, -z), Vector3(-x, 0.0, z), Vector3(x, 0.0, -z), Vector3(x, 0.0, z),
		Vector3(0.0, 3.2, -post), Vector3(0.0, 3.2, post)]
