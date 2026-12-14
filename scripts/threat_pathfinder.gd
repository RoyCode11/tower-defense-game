extends RefCounted
# Used through a preload in main.gd: const ThreatPathfinder := preload("res://scripts/threat_pathfinder.gd")
# Picks the boss's route with A* over the dirt path tiles. Every path tile gets a cost:
#     cost = 1 + (damage per second of all towers that can hit that tile) × THREAT_WEIGHT
# A* finds the route with the lowest total cost, so the boss walks the way that is
# short AND avoids the player's strongest defenses.
#
# RefCounted = a plain helper object, not a node in the scene tree. Godot frees it
# automatically once nothing refers to it any more.

const PATH_TILE := Vector2i(1, 0)        # dirt path, atlas coords in tileset.png
const THREAT_WEIGHT := 1.0               # K: how many extra "tiles of walking" 1 DPS on a tile is worth.
                                         # 0 = always the shortest route; higher = avoids towers more.
const ROUTE_LINE_TIME := 3.0             # seconds the demo line stays on screen (half solid, half fading)
const NO_CELL := Vector2i(-1, -1)

var ground: TileMapLayer
var lanes: Array                         # the hand-drawn Path2D lanes: only used to name and compare routes
var astar := AStarGrid2D.new()
var threat := {}                         # Vector2i path cell -> total DPS of the towers that can hit it

func _init(ground_layer: TileMapLayer, lane_paths: Array) -> void:
	ground = ground_layer
	lanes = lane_paths

# Builds a Path2D for the boss under `parent`, then logs, announces and draws the choice.
# Returns null if there is no route, so the caller can fall back to a hand-drawn lane.
func build_boss_path(parent: Node2D, from: Vector2, to: Vector2) -> Path2D:
	_build_grid()
	var start := _nearest_path_cell(from)
	var goal := _nearest_path_cell(to)
	if start == NO_CELL or goal == NO_CELL:
		return null
	var cells: Array[Vector2i] = astar.get_id_path(start, goal)   # empty if A* finds no route
	if cells.is_empty():
		return null

	var path := Path2D.new()
	path.name = "BossRoute"
	parent.add_child(path)                    # add first, so to_local() below knows where the path sits
	path.curve = _make_curve(path, cells)
	_report(cells)
	_draw_route(parent, path)
	return path

# ---------------- the grid and the threat map ----------------

func _build_grid() -> void:
	astar.region = ground.get_used_rect()     # one A* point per map cell
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER                  # up/down/left/right only, like the lanes
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN     # exact distance on a grid without diagonals
	astar.update()                            # must run after changing the settings above, before touching cells

	var towers := _attacking_towers()
	for x in range(astar.region.position.x, astar.region.end.x):
		for y in range(astar.region.position.y, astar.region.end.y):
			var cell := Vector2i(x, y)
			if ground.get_cell_atlas_coords(cell) != PATH_TILE:
				astar.set_point_solid(cell)       # grass, pads, empty cells: not walkable
				continue
			threat[cell] = _threat_at(cell, towers)
			# weight_scale multiplies the cost of stepping ONTO this cell (normally 1 per step)
			astar.set_point_weight_scale(cell, 1.0 + threat[cell] * THREAT_WEIGHT)

func _attacking_towers() -> Array:
	var result := []
	for tower in ground.get_tree().get_nodes_in_group("towers"):
		if tower.data != null and tower.stats["range"] > 0.0:     # gold mines have range 0
			result.append(tower)
	return result

# Damage per second that all towers together can put on this cell, using their CURRENT level stats.
func _threat_at(cell: Vector2i, towers: Array) -> float:
	var center := _cell_center(cell)
	var dps := 0.0
	for tower in towers:
		var s: Dictionary = tower.stats
		if tower.global_position.distance_to(center) <= s["range"]:
			var targets: int = 1 + s["chain"]     # a Tesla hits 1 + chain enemies per shot; other towers have chain 0
			dps += s["damage"] * s["fire_rate"] * targets
	return dps

# ---------------- cells, curves and costs ----------------

func _cell_center(cell: Vector2i) -> Vector2:
	return ground.to_global(ground.map_to_local(cell))   # map_to_local gives the tile's center

func _walkable(cell: Vector2i) -> bool:
	return astar.is_in_boundsv(cell) and not astar.is_point_solid(cell)

# The castle sprite stands on grass, so snap a position to the closest path cell.
func _nearest_path_cell(pos: Vector2) -> Vector2i:
	var cell := ground.local_to_map(ground.to_local(pos))
	if _walkable(cell):
		return cell
	var best := NO_CELL
	var best_dist := INF
	for path_cell in threat:                  # threat has one key per walkable cell
		var dist := Vector2(path_cell - cell).length()
		if dist < best_dist:
			best = path_cell
			best_dist = dist
	return best

func _make_curve(path: Path2D, cells: Array[Vector2i]) -> Curve2D:
	var curve := Curve2D.new()
	for i in cells.size():
		var is_end := i == 0 or i == cells.size() - 1
		# Only keep corners: cells where the step in differs from the step out (straight runs merge)
		if is_end or cells[i] - cells[i - 1] != cells[i + 1] - cells[i]:
			curve.add_point(path.to_local(_cell_center(cells[i])))
	# Finish where the hand-drawn lanes finish (inside the castle), so the boss leaks at the same spot
	var lane: Path2D = lanes[0]
	var finish := lane.to_global(lane.curve.get_point_position(lane.curve.point_count - 1))
	if not finish.is_equal_approx(_cell_center(cells[-1])):
		curve.add_point(path.to_local(finish))
	return curve

# Total A* cost of walking a list of cells (the first cell is where you start, so it's free).
func _route_cost(cells: Array[Vector2i]) -> float:
	var cost := 0.0
	for i in range(1, cells.size()):
		cost += astar.get_point_weight_scale(cells[i])
	return cost

func _route_threat(cells: Array[Vector2i]) -> float:
	var total := 0.0
	for cell in cells:
		total += threat.get(cell, 0.0)
	return total

# The path cells a hand-drawn lane walks over, so its cost can be compared with the A* route.
func _lane_cells(lane: Path2D) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var curve := lane.curve
	for i in curve.point_count - 1:
		var c := ground.local_to_map(ground.to_local(lane.to_global(curve.get_point_position(i))))
		var b := ground.local_to_map(ground.to_local(lane.to_global(curve.get_point_position(i + 1))))
		while true:
			if _walkable(c) and (cells.is_empty() or cells[-1] != c):
				cells.append(c)
			if c == b:
				break
			if c.x != b.x:                        # step one axis at a time, so this always reaches b
				c.x += signi(b.x - c.x)
			else:
				c.y += signi(b.y - c.y)
	return cells

func _route_name(lane: Path2D) -> String:
	return String(lane.name).trim_suffix("Lane").to_lower()    # "TopLane" -> "top"

# ---------------- telling the player ----------------

func _report(cells: Array[Vector2i]) -> void:
	var routes := {}                          # route name -> {"cost", "threat"}
	var chosen := "a new"
	var best_overlap := 0
	for lane in lanes:
		var lane_cells := _lane_cells(lane)
		var route := _route_name(lane)
		routes[route] = {"cost": _route_cost(lane_cells), "threat": _route_threat(lane_cells)}
		var overlap := 0
		for cell in lane_cells:
			if cell in cells:
				overlap += 1
		if overlap > best_overlap:            # the lane that shares the most cells names the A* route
			chosen = route
			best_overlap = overlap

	var my_threat := _route_threat(cells)
	var other_threat := INF
	var parts: PackedStringArray = []
	var threat_parts: PackedStringArray = []
	for route in routes:
		parts.append("%s: cost %.1f, threat %.1f" % [route, routes[route]["cost"], routes[route]["threat"]])
		threat_parts.append("%s %d" % [route, int(routes[route]["threat"])])
		if route != chosen:
			other_threat = minf(other_threat, routes[route]["threat"])

	var message := "The Amalgam pushes through your defenses on the %s route!" % chosen   # the other way was too long
	if my_threat < other_threat:
		message = "The Amalgam avoids your defenses and takes the %s route!" % chosen
	elif is_equal_approx(my_threat, other_threat):
		message = "The Amalgam takes the shorter %s route!" % chosen
	GameState.announce(message)

	var entry := {
		"phase": 1, "type": "route", "choice": chosen, "routes": routes,
		"cost": _route_cost(cells), "threat": my_threat,
		"reason": "Tower threat by route (%s) -> the boss took the %s route." % [", ".join(threat_parts), chosen],
		"text": "Route: %s (A* cost %.1f) | %s" % [chosen, _route_cost(cells), " | ".join(parts)],
	}
	Telemetry.record_boss_event(entry)
	print("[Boss] ", entry["text"])

# A purple line along the chosen route that fades out, so the choice is visible in a demo.
func _draw_route(parent: Node2D, path: Path2D) -> void:
	var line := Line2D.new()
	line.width = 6.0
	line.default_color = Color(0.75, 0.4, 1.0, 0.8)
	line.z_index = 5                          # above the map and towers, below damage numbers
	parent.add_child(line)
	for i in path.curve.point_count:
		line.add_point(line.to_local(path.to_global(path.curve.get_point_position(i))))
	var tween := line.create_tween()
	tween.tween_interval(ROUTE_LINE_TIME / 2)
	tween.tween_property(line, "modulate:a", 0.0, ROUTE_LINE_TIME / 2)
	tween.tween_callback(line.queue_free)
