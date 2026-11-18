class_name RevolverCylinder
extends RefCounted
## Portable six-chamber state. The cursor is the chamber indexed by the next trigger pull.

const CAPACITY := 6
const EMPTY := 0
const LIVE := 1
const SPENT := 2


static func normalize(data: Variant, loaded := 0) -> Dictionary:
	var result := {"next": 0, "chambers": [0, 0, 0, 0, 0, 0]}
	if data is Dictionary and data.get("chambers") is Array and data.chambers.size() == CAPACITY:
		result.next = posmod(int(data.get("next", 0)), CAPACITY)
		for i in CAPACITY:
			if data.chambers[i] is int or data.chambers[i] is float:
				result.chambers[i] = clampi(int(data.chambers[i]), EMPTY, SPENT)
	else:
		for i in clampi(loaded, 0, CAPACITY):
			result.chambers[i] = LIVE
	return result


static func extract_spent(state: Dictionary) -> void:
	for i in CAPACITY:
		if state.chambers[i] == SPENT:
			state.chambers[i] = EMPTY


static func empty_chamber(state: Dictionary) -> int:
	for offset in CAPACITY:
		var index := (int(state.next) + offset) % CAPACITY
		if state.chambers[index] == EMPTY:
			return index
	return -1


static func pull(state: Dictionary, spend: bool) -> bool:
	var index := int(state.next)
	state.next = (index + 1) % CAPACITY
	if state.chambers[index] != LIVE:
		return false
	if spend:
		state.chambers[index] = SPENT
	return true
