class_name EditorRoute
extends RefCounted
## Where an editor level sits in the game: which stage graph, what leads into
## it, where each of its outcomes goes, and its outro. The level keeps these in
## its "stage" settings (EditorLevel.stage); "Export & add to route" writes the
## stage scene and edits the graph's .tres to match. See docs/level-editor.md,
## "Putting a level in the game", and docs/three-paths.md §8.
##
## A graph's `stages` is {id: {"name", "H", "N", "D"}}, with StringName ids; an
## empty successor ends the run there. Everything here works on a copy of that
## dictionary, so the panel can show the route as it would be before anything
## is written.

const GRAPHS := {"prototype": "res://src/core/prototype_graph.tres", "full": "res://src/core/stage_graph.tres"}
const GRAPH_NAMES := {"prototype": "Prototype route", "full": "Full game route"}
const CODES: Array[String] = ["H", "N", "D"]
const CODE_NAMES := {"H": "Hero", "N": "Neutral", "D": "Dark"}
const CUTSCENE_DIR := "res://src/cutscenes"

## Tests point a graph somewhere else: {"prototype": "user://x.tres"}.
static var graph_override := {}


static func graph_path(key: String) -> String:
	return String(graph_override.get(key, GRAPHS.get(key, GRAPHS["prototype"])))


## A fresh copy of a graph from disk (not the cached one GameState plays).
static func load_graph(key: String) -> StageGraph:
	var path := graph_path(key)
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as StageGraph


## A level's route settings with every key filled in. What's missing comes from
## the graph: the links already pointing at this stage, and where it leads now.
static func settings_for(level: EditorLevel) -> Dictionary:
	var s := level.stage.duplicate(true)
	var key := String(s.get("graph", "prototype"))
	if not GRAPHS.has(key):
		key = "prototype"
	s["graph"] = key
	var graph := load_graph(key)
	var id := StringName(level.id)
	var entry: Dictionary = graph.entry(id) if graph else {}
	if not s.has("name"):
		s["name"] = String(entry.get("name", level.name.to_upper()))
	if not s.has("from"):
		s["from"] = links_into(graph.stages if graph else {}, id)
	if not s.has("next"):
		s["next"] = {}
		for code in CODES:
			s["next"][code] = String(entry.get(code, ""))
	if not s.has("outro"):
		s["outro"] = ""
	if not s.has("first"):
		s["first"] = graph != null and graph.first_stage == id
	return s


## [[stage id, code]] for every outcome that leads to `id`.
static func links_into(stages: Dictionary, id: StringName) -> Array:
	var out := []
	for s in stages:
		for code in CODES:
			if StringName(stages[s].get(code, &"")) == id and s != id:
				out.append([String(s), code])
	return out


## The graph's stages as they'd be with this level placed: its own entry, the
## outcomes that lead into it, and any link that used to lead here and was
## taken off the list now ending the run. Returns {"stages", "first", "cut":
## [[stage, code]] links that now end the run}.
static func apply(stages: Dictionary, first: StringName, id: StringName, s: Dictionary) -> Dictionary:
	var out := stages.duplicate(true)
	var wanted := {}
	for link in s.get("from", []):
		wanted["%s:%s" % [link[0], link[1]]] = true
	var cut := []
	for link in links_into(stages, id):
		if not wanted.has("%s:%s" % [link[0], link[1]]):
			out[StringName(link[0])][link[1]] = &""
			cut.append(link)
	var entry := {"name": String(s.get("name", String(id).to_upper()))}
	var next: Dictionary = s.get("next", {})
	for code in CODES:
		entry[code] = StringName(String(next.get(code, "")))
	out[id] = entry
	for link in s.get("from", []):
		var from := StringName(link[0])
		if out.has(from) and from != id:
			out[from][String(link[1])] = id
	var new_first := id if bool(s.get("first", false)) else first
	return {"stages": out, "first": new_first, "cut": cut}


## What's wrong with a graph: [{"level": "error" / "warning", "text"}]. Errors
## (a link to a stage that isn't on the route, or a stage with no scene) stop
## it being written; warnings (a stage you can't reach) don't. `has_scene`
## takes a stage id; by default it looks for res://levels/<id>.tscn. `id` is
## the stage being placed, whose scene is about to be written.
static func check(stages: Dictionary, first: StringName, id: StringName, has_scene := Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not has_scene.is_valid():
		has_scene = func(stage: StringName) -> bool: return ResourceLoader.exists(StageGraph.SCENE_TEMPLATE % stage)
	if not stages.has(first):
		out.append({"level": "error", "text": "The route starts at '%s', which isn't on it." % first})
	for stage in stages:
		if stage != id and not has_scene.call(stage):
			out.append({"level": "error", "text": "%s has no scene (levels/%s.tscn)." % [String(stages[stage].get("name", stage)), stage]})
		for code in CODES:
			var to := StringName(stages[stage].get(code, &""))
			if to != &"" and not stages.has(to):
				out.append({"level": "error", "text": "%s's %s outcome leads to '%s', which isn't on the route." % [
					String(stages[stage].get("name", stage)), CODE_NAMES[code].to_lower(), to]})
	var reach := reachable(stages, first)
	for stage in stages:
		if not reach.has(stage):
			out.append({"level": "warning", "text": "Nothing leads to %s: no run can reach it." % String(stages[stage].get("name", stage))})
	return out


## The stages a run can reach from `first`.
static func reachable(stages: Dictionary, first: StringName) -> Dictionary:
	var seen := {}
	var queue: Array[StringName] = [first]
	while not queue.is_empty():
		var s: StringName = queue.pop_front()
		if seen.has(s) or not stages.has(s):
			continue
		seen[s] = true
		for code in CODES:
			var to := StringName(stages[s].get(code, &""))
			if to != &"":
				queue.append(to)
	return seen


## How far along the route each stage is (0 for the first): the longest way
## there, so every arrow points onward. Stages no run reaches go one column
## past the last.
static func columns(stages: Dictionary, first: StringName) -> Dictionary:
	var depth := {}
	if stages.has(first):
		depth[first] = 0
	# Longest paths by relaxing; a loop back can't push a stage past the count.
	for _i in stages.size():
		var moved := false
		for s in depth.keys():
			for code in CODES:
				var to := StringName(stages.get(s, {}).get(code, &""))
				if to == &"" or to == s or to == first or not stages.has(to):
					continue
				var d: int = mini(depth[s] + 1, stages.size())
				if not depth.has(to) or depth[to] < d:
					depth[to] = d
					moved = true
		if not moved:
			break
	var last := 0
	for s in depth:
		last = maxi(last, depth[s])
	for s in stages:
		if not depth.has(s):
			depth[s] = last + 1
	return depth


## A way through the route that arrives at `id` on outcome `code`: the stages
## before it and how each was finished, as GameState keeps them in
## path_stages / path_history. {} when no stage's `code` outcome leads there.
## The first stage is arrived at with nothing behind it.
static func path_to(stages: Dictionary, first: StringName, id: StringName, code: String) -> Dictionary:
	if id == first:
		return {"stages": [], "history": []}
	# Breadth first over the route, remembering how each stage was reached.
	var back := {first: null}
	var queue: Array[StringName] = [first]
	while not queue.is_empty():
		var s: StringName = queue.pop_front()
		if StringName(stages.get(s, {}).get(code, &"")) == id:
			var path_stages: Array[StringName] = [s]
			var history: Array[String] = [code]
			var at: StringName = s
			while back[at] != null:
				var step: Array = back[at]
				path_stages.push_front(step[0])
				history.push_front(step[1])
				at = step[0]
			return {"stages": path_stages, "history": history}
		for c in CODES:
			var to := StringName(stages.get(s, {}).get(c, &""))
			if to != &"" and stages.has(to) and not back.has(to) and to != id:
				back[to] = [s, c]
				queue.append(to)
	return {}


## Outro cutscenes the stage's goal can play: [[path, label]], "" first for none.
static func outro_options() -> Array:
	var out := [["", "None"]]
	var dir := DirAccess.open(CUTSCENE_DIR)
	if dir == null:
		return out
	var names: Array[String] = []
	for file in dir.get_files():
		var name := file.trim_suffix(".remap")
		if name.ends_with(".tscn") and name.contains("outro") and not names.has(name):
			names.append(name)
	names.sort()
	for name in names:
		out.append(["%s/%s" % [CUTSCENE_DIR, name], name.get_basename().capitalize()])
	return out


## A stage id is a lower case file name: letters, digits, underscores.
static func id_problem(id: String) -> String:
	if id == "" or id == "untitled":
		return "Give the stage an id."
	if EditorLevel.sanitize_id(id) != id:
		return "Ids are lower case letters, digits and underscores."
	return ""


## Writes a graph with this level placed in it. Refuses (and returns the
## errors) when the graph would be left broken. Also brings GameState's loaded
## graph up to date, if it's the same file. `has_scene` as in check().
static func save(level: EditorLevel, s: Dictionary, has_scene := Callable()) -> Array[Dictionary]:
	var key := String(s.get("graph", "prototype"))
	var graph := load_graph(key)
	if graph == null:
		return [{"level": "error", "text": "There's no stage graph at %s." % graph_path(key)}]
	var id := StringName(level.id)
	var placed := apply(graph.stages, graph.first_stage, id, s)
	var problems := check(placed["stages"], placed["first"], id, has_scene)
	var errors: Array[Dictionary] = []
	for p in problems:
		if p["level"] == "error":
			errors.append(p)
	if not errors.is_empty():
		return errors
	graph.stages = placed["stages"]
	graph.first_stage = placed["first"]
	var err := ResourceSaver.save(graph, graph_path(key))
	if err != OK:
		return [{"level": "error", "text": "Couldn't write %s: %s" % [graph_path(key), error_string(err)]}]
	var state := (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"GameState")
	if state and state.graph and state.graph.resource_path == graph_path(key):
		state.graph.stages = graph.stages.duplicate(true)
		state.graph.first_stage = graph.first_stage
	return []
