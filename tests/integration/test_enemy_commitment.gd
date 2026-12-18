extends SceneTree

var failures := 0
var checks := 0
var player: CharacterBody2D
var level: Node
const GROUND := Vector2(2300, 0)

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)

func spawn(script: String, offset: Vector2) -> Area2D:
	var enemy: Area2D = load("res://" + script + ".gd").new()
	enemy.position = GROUND + offset
	level.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy

func tick(enemy: Area2D, frames: int) -> void:
	for i in frames:
		enemy._physics_process(1.0 / 60.0)

func _run() -> void:
	level = load("res://main.tscn").instantiate()
	root.add_child(level)
	await physics_frame
	player = get_first_node_in_group(&"player")
	player.position = GROUND
	var chaser := spawn("chaser_dummy", Vector2(-190, 0))
	tick(chaser, 1)
	check(chaser.warning_label.visible, "avisa antes del zarpazo")
	player.position = GROUND + Vector2(-240, 0)
	tick(chaser, 38)
	check(chaser.facing == 1 and absf(chaser.position.x - GROUND.x + 70) < 1, "no gira ni recalcula la zancada al cruzarlo")
	check(chaser.state == chaser.State.RECOVER and chaser.state_timer > chaser.recover_time, "fallar prolonga la apertura")
	var guard := spawn("shield_bearer", Vector2(120, 0))
	player.position = GROUND + Vector2(0, -95)
	tick(guard, 1)
	check(not guard.warning_label.visible, "no gasta la maza contra un salto fuera de alcance")
	player.position = GROUND
	tick(guard, 1)
	check(guard.warning_label.visible and guard.guard_up(), "protege la preparación de la maza")
	tick(guard, 29)
	check(not guard.try_block(player.position), "al alzar la maza deja el frente abierto antes del impacto")
	guard.take_hit(player.position, 1, 1)
	check(guard.state == guard.State.STAGGER and not guard.warning_label.visible, "interrumpir la maza limpia el aviso")
	var hawk := spawn("hawk", Vector2(-140, -260))
	tick(hawk, 74)
	check(hawk.warning_label.visible, "avisa la picada")
	player.position = GROUND + Vector2(-300, 0)
	tick(hawk, 20)
	check(hawk.state == hawk.State.DIVE and hawk.dive_direction.x > 0, "no corrige la picada al esquivar durante el aviso final")
	tick(hawk, 22)
	check(hawk.state == hawk.State.STAGGER and not hawk.dive_hit_done, "tras esquivar queda expuesto en el suelo")
	var wall := StaticBody2D.new()
	wall.collision_layer = 2
	var collider := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(8, 100)
	collider.shape = box
	wall.add_child(collider)
	wall.position = GROUND + Vector2(-30, -50)
	level.add_child(wall)
	player.position = GROUND
	var blocked := spawn("chaser_dummy", Vector2(-65, 0))
	tick(blocked, 1)
	check(not blocked.warning_label.visible, "no inicia zarpazos detrás del muro")
	blocked.state = blocked.State.SWING
	blocked.facing = 1
	blocked._check_swing_hit(player)
	check(not blocked.swing_hit_done, "el muro también corta un golpe en curso")
	for audio in root.find_children("*", "AudioStreamPlayer", true, false):
		audio.stop()
	level.queue_free()
	print("RESULTADO: %d comprobaciones, %d fallos" % [checks, failures])
	await create_timer(1.0).timeout
	quit(int(failures > 0))
