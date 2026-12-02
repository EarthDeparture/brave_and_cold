class_name ItemDropPlacement
extends RefCounted
## Bounded placement on the player's current support level, without rigid bodies.
## Ground samples validate the entire footprint, not just its centre over a ledge.

static func find(feet: Vector3, yaw: float, radius: float, occupied: Array, ground: Callable, clear: Callable) -> Dictionary:
	for ring in 3:
		var distance := .60 + radius + float(ring) * .35
		if distance > 2.25: continue
		for angle: float in [0.0, .55, -.55, 1.1, -1.1, 1.65, -1.65, 2.2, -2.2, PI]:
			var direction := Vector3(-sin(yaw + angle), 0, -cos(yaw + angle))
			var point := feet + direction * distance
			var height: float = ground.call(point.x, point.z)
			if not is_finite(height) or absf(height - feet.y) > .55: continue
			point.y = height
			var blocked := false
			for entry: Dictionary in occupied:
				var other: Vector3 = entry.position
				if absf(other.y - height) < .65 and Vector2(other.x, other.z).distance_to(Vector2(point.x, point.z)) < radius + float(entry.radius) + .035:
					blocked = true; break
			if blocked or not bool(clear.call(feet, point, radius)): continue
			var samples: Array[float] = []
			for offset in [Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
				samples.append(float(ground.call(point.x + offset.x, point.z + offset.y)))
			if samples.any(func(value: float) -> bool: return not is_finite(value) or absf(value - height) > .35): continue
			var dx := (samples[0] - samples[1]) / (radius * 2)
			var dz := (samples[2] - samples[3]) / (radius * 2)
			var normal := Vector3(-dx, 1, -dz).normalized()
			if normal.y < .92: continue
			var lift := maxf(0.0, maxf(maxf(samples[0] - height - dx * radius, samples[1] - height + dx * radius), maxf(samples[2] - height - dz * radius, samples[3] - height + dz * radius)))
			point.y += lift + .008
			var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, yaw + angle * .3)
			return {"transform": Transform3D(basis, point)}
	return {}
