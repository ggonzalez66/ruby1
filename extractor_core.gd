extends Node2D

# Núcleo ejecutable de un extractor (extractor.gd). Imita la interfaz de ruby_core.gd que usan las
# ejecuciones de Viridy (claim / claimed_by / release_claim / complete): cuando el tanque del extractor
# se vacía queda expuesto, y un ataque fuerte lo ejecuta como a un enemigo. Al completar la ejecución el
# extractor revienta (y la ejecución cura a Viridy como cualquier otra).

var extractor: Node2D
var boss := false
var open_time := 0.0
var dying := false
var final_open := false
var broken := false
var locked := false
var posture_toughness := 1.0
var claimant: WeakRef

func _ready() -> void:
	extractor = get_parent()
	position = extractor.impact_offset

func alive() -> bool:
	return is_instance_valid(extractor) and extractor.is_active()

func is_open() -> bool:
	return false

func is_executable() -> bool:
	return alive() and not locked and extractor.exposed

func holds_actor() -> bool:
	return locked

func claim(by: Node) -> bool:
	if not is_executable():
		return false
	locked = true
	claimant = weakref(by)
	extractor.on_execution_started()
	return true

func claimed_by(by: Node) -> bool:
	return locked and claimant != null and claimant.get_ref() == by and alive()

func release_claim(by: Node) -> void:
	if claimant != null and claimant.get_ref() == by:
		locked = false
		claimant = null

func complete(by: Node, _rush_hits := -1, _rush_lethal := false) -> bool:
	if not claimed_by(by):
		return false
	locked = false
	claimant = null
	broken = true
	extractor.execute_break(by)
	return true

func rush_strike(_by: Node, _index: int, _limit: int) -> Dictionary:
	return {"damage": 0, "lethal": false}

# Llamadas que otros sistemas hacen a cualquier núcleo: aquí no tienen efecto.
func stagger(_seconds: float) -> void:
	pass

func apply_spirit_burn(_damage: int) -> int:
	return 0

func apply_element_burn(_damage: int) -> void:
	pass

func register_parry(_token: int = -1) -> bool:
	return false
