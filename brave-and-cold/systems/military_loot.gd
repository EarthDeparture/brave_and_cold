class_name MilitaryLoot
extends RefCounted

static func profile(point: Vector3, outfit: String) -> Dictionary:
	var seed_value := int(round(point.x * 1000)) * 73856093 ^ int(round(point.z * 1000)) * 19349663
	return {"outfit":outfit, "seed":seed_value, "pack":outfit == "soldier" and posmod(seed_value,17) == 0}

static func contents(profile: Dictionary) -> Dictionary:
	if String(profile.get("outfit","")) == "": return Carcass.body_loot(int(profile.get("seed",0)))
	var rng := RandomNumberGenerator.new(); rng.seed = int(profile.get("seed",0))
	var out := {}
	if rng.randf() < .6: out["ammo_9mm" if rng.randf() < .3 else "ammo"] = rng.randi_range(2,7)
	if rng.randf() < .2: out["military_boots"] = 1
	if rng.randf() < .15: out["military_parka"] = 1
	if rng.randf() < .12: out["military_trousers"] = 1
	if profile.get("pack",false): out["military_backpack"] = 1
	if profile.get("outfit","") == "medic":
		out["bandage"] = rng.randi_range(1,2)
		if rng.randf() < .4: out["fever_tablets"] = 1
		if rng.randf() < .2: out["antibiotics"] = 1
	return out
