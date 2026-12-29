extends SceneTree

const TEAR_SCRIPT := "res://game/ui/components/openpack_tear.gd"
const PACK_SIZE := Vector2(300.0, 500.0)
var _failures := 0


func _initialize() -> void:
	if not ResourceLoader.exists(TEAR_SCRIPT):
		_expect(false, "The native OpenPack tear component must exist.")
		quit(1)
		return
	var script := load(TEAR_SCRIPT) as Script
	if script == null or not script.can_instantiate():
		_expect(false, "The native OpenPack tear component must load.")
		quit(1)
		return
	var tear = script.new()
	tear.setup(PACK_SIZE)
	_check_grab_and_sampling(tear)
	_check_side_tears(tear)
	_check_vertical_split(tear)
	_check_turn_limits(tear)
	print("OpenPack tear geometry: %d failure(s)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check_grab_and_sampling(tear: RefCounted) -> void:
	_expect(not tear.begin(Vector2(-1.0, 60.0)), "A press outside the pack is ignored.")
	_expect(tear.begin(Vector2(150.0, 80.0)) and tear.scratch_only,
		"A press below the center crimp only scratches the foil.")
	_expect(not tear.move(Vector2(296.0, 80.0)) and tear.gap_polygon.is_empty(),
		"Scratching as far as the border cannot open the pack.")
	_expect(tear.begin(Vector2(12.0, 95.0)) and not tear.scratch_only,
		"The crimp is deeper at the corners.")
	_expect(not tear.move(Vector2(23.0, 95.0)) and tear.path.size() == 1,
		"A movement shorter than OpenPack's sample spacing is ignored.")
	var preview: PackedVector2Array = tear.crack_path(Vector2(23.0, 95.0))
	_expect(preview.size() >= 2 and preview[-1] == Vector2(23.0, 95.0),
		"The rendered tip reaches the finger even before a geometry sample is taken.")
	_expect(not tear.move(Vector2(49.0, 95.0)) and not tear.gap_polygon.is_empty(),
		"A valid partial stroke draws a slit without splitting the pack.")
	tear.reset()
	_expect(tear.path.is_empty() and tear.gap_polygon.is_empty(), "Reset clears a partial stroke.")


func _check_side_tears(tear: RefCounted) -> void:
	_expect(tear.begin(Vector2(11.0, 48.0)), "A top-left crimp grab begins a tear.")
	for p in [Vector2(64, 53), Vector2(121, 60), Vector2(184, 73), Vector2(284, 78)]:
		_expect(not tear.move(p), "No split before reaching the opposite side.")
	_expect(tear.move(Vector2(296.0, 81.0)), "Reaching the side splits even below the path sample spacing.")
	_expect(tear.exit_axis == Vector2.DOWN and tear.mover_direction.y < 0.0,
		"The top strip flies away from the body, which falls downward.")
	_check_complement(tear)

	tear.reset()
	_expect(tear.begin(Vector2(290.0, 452.0)), "A bottom-right crimp grab begins a tear.")
	_expect(not tear.move(Vector2(184.0, 444.0)), "A partial reverse tear stays joined.")
	_expect(tear.move(Vector2(3.0, 422.0)), "A reverse tear can cross the pack.")
	_expect(tear.exit_axis == Vector2.UP and tear.mover_direction.y > 0.0,
		"The bottom strip flies downward and the body moves up.")
	_check_complement(tear)


func _check_vertical_split(tear: RefCounted) -> void:
	tear.reset()
	_expect(tear.begin(Vector2(96.0, 5.0)), "A top crimp grab allows a vertical tear.")
	for p in [Vector2(105, 85), Vector2(109, 163), Vector2(105, 251), Vector2(111, 430)]:
		_expect(not tear.move(p), "A vertical tear stays joined short of the bottom.")
	_expect(tear.move(Vector2(104.0, 494.0)), "A top-to-bottom tear splits the bag vertically.")
	_expect(tear.exit_axis == Vector2.RIGHT and tear.mover_direction.x < 0.0,
		"A top-to-bottom tear sends the main body away from the smaller piece.")
	_check_complement(tear)


func _check_turn_limits(tear: RefCounted) -> void:
	tear.reset()
	tear.begin(Vector2(12.0, 52.0))
	tear.move(Vector2(56.0, 52.0))
	tear.move(Vector2(102.0, 52.0))
	_expect(not tear.move(Vector2(68.0, 46.0)) and tear.invalidated and tear.gap_polygon.is_empty(),
		"A sharp reversal invalidates and closes the slit.")
	_expect(not tear.move(Vector2(299.0, 47.0)), "A rejected stroke cannot open on a later move.")

	tear.reset()
	tear.begin(Vector2(12.0, 64.0))
	for p in [Vector2(56, 64), Vector2(95, 85), Vector2(117, 127), Vector2(121, 174)]:
		tear.move(p)
	_expect(tear.invalidated, "A gradual turn above the cumulative angle limit invalidates the stroke.")


func _check_complement(tear: RefCounted) -> void:
	var small: PackedVector2Array = tear.small_piece
	var large: PackedVector2Array = tear.large_piece
	var rect_area := PACK_SIZE.x * PACK_SIZE.y
	_expect(not Geometry2D.triangulate_polygon(small).is_empty() and not Geometry2D.triangulate_polygon(large).is_empty(),
		"Both pieces can be triangulated by Godot.")
	_expect(absf(_area(small) + _area(large) - rect_area) < 1.0,
		"The two pieces cover the sealed wrapper area.")
	var seam: PackedVector2Array = tear.seam
	_expect(seam.size() >= 2 and small.slice(0, seam.size()) == seam and large.slice(0, seam.size()) == seam,
		"Both pieces must begin with the same split path used by the opening light.")


func _area(polygon: PackedVector2Array) -> float:
	var twice_area := 0.0
	for index in polygon.size():
		twice_area += polygon[index].cross(polygon[(index + 1) % polygon.size()])
	return absf(twice_area) * 0.5


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
