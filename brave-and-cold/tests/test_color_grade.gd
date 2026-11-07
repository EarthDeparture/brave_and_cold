extends SceneTree
## P2 grade: the LUT is on the world Environment and does what the art direction says.
var failures := 0
const G := preload("res://world/color_grade.gd")
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
static func sat(c: Vector3) -> float:
	var mx := maxf(c.x, maxf(c.y, c.z)); var mn := minf(c.x, minf(c.y, c.z))
	return 0.0 if mx <= 0.0 else (mx - mn) / mx
func run() -> void:
	var sky := Vector3(0.34, 0.52, 0.80)
	check(sat(G.grade(sky)) < sat(sky) * 0.85, "a digital-blue sky is desaturated")
	var snow := Vector3(0.93, 0.95, 0.98)
	var gs := G.grade(snow)
	check(gs.x - gs.z > snow.x - snow.z + 0.02, "sunlit snow turns warmer (cream), not page-blue")
	check(gs.y < 0.95, "bright snow rolls off below clipping (keeps texture)")
	var hi := G.grade(Vector3(0.97, 0.97, 0.97)).y - G.grade(Vector3(0.93, 0.93, 0.93)).y
	check(hi > 0.025, "W6: the sunlit-snow band (ACES 0.93-0.97) keeps its gradation (%.3f)" % hi)
	var black := G.grade(Vector3.ZERO)
	check(black.length() > 0.01 and black.length() < 0.06 and absf(black.x - black.z) < 0.02, "blacks lift slightly, with no magenta cast")
	var shade := Vector3(0.52, 0.62, 0.74)
	var gsh := G.grade(shade)
	check(gsh.z > gsh.x + 0.08, "snow in shade keeps its blue-lavender")
	var mono := true; var prev := -1.0
	for i in 33:
		var v := float(i) / 32.0; var l := G.grade(Vector3(v, v, v)).dot(Vector3(0.2126, 0.7152, 0.0722))
		mono = mono and l >= prev - 0.0005; prev = l
	check(mono, "grey ramp stays monotonic (no banding inversions)")
	var env := Environment.new(); G.apply(env)
	check(env.adjustment_enabled and env.adjustment_color_correction is ImageTexture3D, "Environment carries the 3D LUT")
	G.apply(env, 0.0)
	check(not env.adjustment_enabled, "grade can be switched off (A/B 'nograde')")
	print("COLOR_GRADE_TEST failures=", failures)
	quit(1 if failures else 0)
