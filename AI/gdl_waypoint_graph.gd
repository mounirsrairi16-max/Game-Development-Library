class_name GdlWaypointGraph
extends RefCounted
## Small waypoint graph with A* path finding, used by GdlBotBrain to roam the arena.
## Ported concept from Xonotic's bot waypoint navigation (server/bot/default/waypoints.qc:
## waypoint edges + Dijkstra/A* search), reimplemented for Godot NavMesh-free maps.

var points: PackedVector3Array = PackedVector3Array()
var edges: Array = []            # edges[i] = PackedInt32Array of neighbour indices (directed)
var edge_cost: Array = []        # optional manual cost; default = euclidean distance


func add_point(pos: Vector3) -> int:
	points.append(pos)
	edges.append(PackedInt32Array())
	edge_cost.append({})
	return points.size() - 1


func add_edge(a: int, b: int, bidirectional: bool = true, cost: float = -1.0) -> void:
	if a < 0 or b < 0 or a >= points.size() or b >= points.size() or a == b:
		return
	if not edges[a].has(b):
		edges[a].append(b)
		edge_cost[a][b] = cost if cost > 0.0 else points[a].distance_to(points[b])
	if bidirectional and not edges[b].has(a):
		edges[b].append(a)
		edge_cost[b][a] = cost if cost > 0.0 else points[a].distance_to(points[b])


## Connect every point to all points within max_dist (simple auto-linker).
func connect_within(max_dist: float, bidirectional: bool = true) -> int:
	var added := 0
	for i in range(points.size()):
		for j in range(i + 1, points.size()):
			if points[i].distance_to(points[j]) <= max_dist and not edges[i].has(j):
				add_edge(i, j, bidirectional)
				added += 1
	return added


func nearest_index(pos: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in range(points.size()):
		var d := points[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## A* path from start index to goal index.  Returns point indices (including both ends).
func find_path_indices(start: int, goal: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if start < 0 or goal < 0 or start >= points.size() or goal >= points.size():
		return out
	if start == goal:
		out.append(start)
		return out
	var open: Array = [start]
	var came: Dictionary = {}
	var g: Dictionary = {start: 0.0}
	var f: Dictionary = {start: points[start].distance_to(points[goal])}
	while not open.is_empty():
		# pick the node with the lowest f score (graphs here are small)
		var best_i := 0
		for i in range(1, open.size()):
			if f.get(open[i], INF) < f.get(open[best_i], INF):
				best_i = i
		var cur: int = open[best_i]
		if cur == goal:
			var n := cur
			while came.has(n):
				out.append(n)
				n = came[n]
			out.append(start)
			out.reverse()
			return out
		open.remove_at(best_i)
		for nb in edges[cur]:
			var step: float = float(edge_cost[cur].get(nb, points[cur].distance_to(points[nb])))
			var tentative: float = float(g[cur]) + step
			if tentative < float(g.get(nb, INF)):
				came[nb] = cur
				g[nb] = tentative
				f[nb] = tentative + points[nb].distance_to(points[goal])
				if not open.has(nb):
					open.append(nb)
	return out


## A* path between two world positions.  Returns world-space points, excluding the
## start point (so the bot walks straight to points[0] first).
func find_path(from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	var res := PackedVector3Array()
	var idx := find_path_indices(nearest_index(from_pos), nearest_index(to_pos))
	for i in range(1, idx.size()):
		res.append(points[idx[i]])
	return res


func total_length(index_path: PackedInt32Array) -> float:
	var total := 0.0
	for i in range(1, index_path.size()):
		total += points[index_path[i - 1]].distance_to(points[index_path[i]])
	return total


## Build a ring/rectangle test graph: `count` points around a rectangle of half extents.
static func rectangle(half_x: float, half_z: float, per_side: int = 4, y: float = 0.0) -> GdlWaypointGraph:
	var g := GdlWaypointGraph.new()
	var corners := [Vector3(-half_x, y, -half_z), Vector3(half_x, y, -half_z), Vector3(half_x, y, half_z), Vector3(-half_x, y, half_z)]
	var ids: Array = []
	for s in range(4):
		var a: Vector3 = corners[s]
		var b: Vector3 = corners[(s + 1) % 4]
		for i in range(per_side):
			var t := float(i) / float(per_side)
			ids.append(g.add_point(a.lerp(b, t)))
	# center point
	var center := g.add_point(Vector3(0.0, y, 0.0))
	for i in range(ids.size()):
		g.add_edge(ids[i], ids[(i + 1) % ids.size()])
		g.add_edge(ids[i], center)
	return g
