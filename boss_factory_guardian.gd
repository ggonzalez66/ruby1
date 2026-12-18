extends "res://boss_base.gd"

# Guardianes de los recintos: cada chasis anuncia y ejecuta su propio patrón.
enum Pattern { DRILL, RELAY, PRESS }
enum State { IDLE, WARNING, STRIKE, RECOVERY }
const TINTS := [Color("ef9f59"), Color("79dcff"), Color("de82ed")]
const TELEGRAPH := [0.55, 0.82, 0.68]
const RECOVERY := [0.9, 1.05, 1.2]
var pattern := Pattern.DRILL
var state := State.IDLE
var clock := 0.65
var aim_x := 0.0
var attack_dir := 1
var lanes: Array[Vector2] = []
var lane_index := 0
var did_hit := false

func _configure() -> void:
	body_size = [Vector2(82, 104), Vector2(68, 134), Vector2(110, 114)][pattern]
	impact_offset = Vector2(0, -body_size.y * 0.5)

func _build_body() -> void:
	var tint: Color = TINTS[pattern]
	var w := body_size.x * 0.5
	var h := body_size.y
	visual.add_child(_add_flash_poly(_poly([Vector2(-w, -17), Vector2(-w, -h * 0.72), Vector2(-w * 0.58, -h), Vector2(w * 0.52, -h), Vector2(w, -h * 0.73), Vector2(w, -17)], Color("344350").lerp(tint, 0.23))))
	visual.add_child(_poly([Vector2(-w, -17), Vector2(w, -17), Vector2(w + 8, -3), Vector2(-w - 8, -3)], Color("17252f")))
	for i in range(3):
		var y := -h + 19.0 + i * 11.0
		visual.add_child(_poly([Vector2(-12, y), Vector2(24, y - 3), Vector2(24, y + 1), Vector2(-12, y + 4)], tint))
	match pattern:
		Pattern.DRILL:
			visual.add_child(_poly([Vector2(15, -72), Vector2(78, -67), Vector2(129, -49), Vector2(78, -30), Vector2(15, -26)], tint))
			for i in range(4):
				var x := 46.0 + 15.0 * i
				visual.add_child(_poly([Vector2(x, -69 + i * 4), Vector2(x + 8, -65 + i * 4), Vector2(x - 12, -29 - i * 4), Vector2(x - 20, -29 - i * 4)], Color("322131")))
		Pattern.RELAY:
			for x in [-28.0, 28.0]:
				visual.add_child(_poly([Vector2(x - 5, -85), Vector2(x - 9, -158), Vector2(x + 2, -171), Vector2(x + 7, -157), Vector2(x + 6, -85)], tint))
		Pattern.PRESS:
			visual.add_child(_poly([Vector2(18, -104), Vector2(103, -104), Vector2(111, -92), Vector2(111, -56), Vector2(92, -46), Vector2(55, -52), Vector2(53, -78), Vector2(18, -78)], tint))

func is_warning() -> bool:
	return state == State.WARNING

func _boss_process(delta: float, player: Node2D) -> void:
	queue_redraw()
	if not combat_started or player == null:
		return
	clock -= delta
	match state:
		State.IDLE:
			_face(player)
			if pattern != Pattern.RELAY and _distance_to(player) > (250.0 if pattern == Pattern.PRESS else 400.0):
				position.x = clampf(position.x + facing * (132.0 if pattern == Pattern.PRESS else 195.0) * delta, min_x, max_x)
				return
			if clock <= 0.0:
				_start_warning(player)
		State.WARNING:
			if clock <= 0.0:
				warning_label.hide()
				state = State.STRIKE
				clock = 0.4 if pattern == Pattern.DRILL else 0.12
		State.STRIKE:
			if pattern == Pattern.DRILL:
				var old_x := global_position.x
				global_position.x = move_toward(old_x, aim_x, 1030.0 * delta)
				_try_lane(player, Vector2(old_x, global_position.y - 35), Vector2(global_position.x + attack_dir * 90, global_position.y - 35), 26, 22)
			elif pattern == Pattern.RELAY:
				var x := lanes[lane_index].x
				_try_lane(player, Vector2(x, aim_x - 215), Vector2(x, aim_x - 8), 24, 16)
			else:
				var lane := lanes[lane_index]
				var y := global_position.y - 11.0
				_try_lane(player, Vector2(lane.x, y), Vector2(lane.y, y), 17, 23)
			if state != State.STRIKE or clock > 0.0:
				return
			lane_index += 1
			if pattern != Pattern.DRILL and lane_index < lanes.size():
				clock = 0.12
			else:
				_recover()
		State.RECOVERY:
			if clock <= 0.0:
				state = State.IDLE
				clock = 0.35

func _start_warning(player: Node2D) -> void:
	parry_serial += 1
	attack_dir = facing
	lanes.clear()
	lane_index = 0
	did_hit = false
	match pattern:
		Pattern.DRILL:
			aim_x = clampf(player.global_position.x + attack_dir * 100.0, min_x, max_x)
		Pattern.RELAY:
			aim_x = player.global_position.y
			for offset in [0.0, -108.0, 108.0]:
				lanes.append(Vector2(player.global_position.x + offset, 0.0))
		Pattern.PRESS:
			aim_x = global_position.x
			for i in range(3):
				lanes.append(Vector2(aim_x + attack_dir * (25 + i * 90), aim_x + attack_dir * (112 + i * 90)))
	state = State.WARNING
	clock = TELEGRAPH[pattern]
	warning_label.show()

func _try_lane(player: Node2D, start: Vector2, end: Vector2, radius: float, damage: int) -> void:
	if not did_hit and _segment_hits_player(player, start, end, radius):
		did_hit = true
		_hit_player(player, damage)

func _recover() -> void:
	state = State.RECOVERY
	clock = RECOVERY[pattern]
	warning_label.hide()
	queue_redraw()

func on_deflected(by: Node) -> void:
	super.on_deflected(by)
	_recover()

func _on_posture_broken() -> void:
	_recover()

func _on_defeat() -> void:
	_recover()

func _on_reset() -> void:
	state = State.IDLE
	clock = 0.65
	lanes.clear()
	queue_redraw()

func _draw() -> void:
	if state != State.WARNING and state != State.STRIKE:
		return
	var hot := state == State.STRIKE
	var tint: Color = TINTS[pattern]
	if pattern == Pattern.DRILL:
		_lane(Vector2(0, -35), to_local(Vector2(aim_x + attack_dir * 90, global_position.y - 35)), 26, tint, hot)
		return
	for i in range(lanes.size()):
		var lane := lanes[i]
		if hot and i != lane_index:
			continue
		if pattern == Pattern.RELAY:
			_lane(to_local(Vector2(lane.x, aim_x - 215)), to_local(Vector2(lane.x, aim_x - 8)), 24, tint, hot)
		else:
			_lane(to_local(Vector2(lane.x, global_position.y - 11)), to_local(Vector2(lane.y, global_position.y - 11)), 17, tint, hot)

func _lane(start: Vector2, end: Vector2, radius: float, tint: Color, hot: bool) -> void:
	draw_line(start, end, Color(tint, 0.47 if hot else 0.19), radius * 2.0, true)
	draw_line(start, end, Color(tint.lerp(Color.WHITE, 0.6 if hot else 0.0), 0.93), 4.0 if hot else 2.0, true)
