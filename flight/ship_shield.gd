extends RefCounted

const CAPACITY := 100.0
const RECHARGE_DELAY := 4.0
const RECHARGE_RATE := 20.0
const EMP_DURATION := 3.0

var capacity := CAPACITY
var charge := CAPACITY:
	get: return capacity if unlimited else charge
var delay := 0.0
var emp_time := 0.0
var collapsed := false
var pulse := 0.0
var online := true
var damage_enabled := true
var unlimited := false:
	set(value):
		unlimited = value
		if unlimited:
			reset()
			online = true


func active() -> bool:
	return unlimited or (online and not collapsed and emp_time <= 0.0)


func reset() -> void:
	charge = capacity
	delay = 0.0
	emp_time = 0.0
	collapsed = false
	pulse = 0.0


func advance(delta: float, staffed := true, efficiency := 1.0) -> bool:
	if unlimited:
		staffed = true
	var elapsed := maxf(delay, emp_time)
	var updated := online != staffed or elapsed > 0.0 or pulse > 0.0 or (staffed and charge < capacity)
	online = staffed
	delay = move_toward(delay, 0.0, delta)
	emp_time = move_toward(emp_time, 0.0, delta)
	pulse = move_toward(pulse, 0.0, delta)
	if online:
		charge = minf(capacity, charge + maxf(0.0, delta - elapsed) * RECHARGE_RATE * efficiency)
	if charge == capacity:
		collapsed = false
	return updated


func absorb(amount: float) -> void:
	if not damage_enabled:
		return
	pulse = 0.28
	if unlimited:
		return
	charge = maxf(0.0, charge - amount)
	delay = RECHARGE_DELAY
	collapsed = charge == 0.0


func suppress() -> void:
	if unlimited or not damage_enabled:
		return
	absorb(capacity)
	emp_time = EMP_DURATION
