class_name ColorGrade
extends RefCounted
## P2 / R2: TLD-style painterly grade as a 3D LUT on the Environment (applied after tonemapping, display space).
## Desaturated, cool shadows, lifted blacks, a soft shoulder so sunlit snow stops clipping to page-white.
## W25: snow is CYAN-white, not cream. Measured on TLD daylight refs (ref03 overcast, ref04 bright day, tld_06 Mystery
## Lake): lit snow h188-210 s.07-.30, mid h190-211 s.11-.33, shade h197-212 s.19-.35. P2's warm-cream highlights put
## ours at h49-147 s.01-.06 (neutral / cream). Warmth now only where a pixel is already warm (wood, fire, skin):
## interiors, dusk and night are unchanged (tools/gradesim.py is the offline twin used to tune this).
const SIZE := 33
const SAT := 0.80
const LIFT := 0.025
const SHADOW_TINT := Vector3(0.008, -0.002, 0.026)    # lavender (more red read magenta in night blacks)
const HIGHLIGHT_TINT := Vector3(-0.016, 0.004, 0.024) # cool cyan-white (was warm cream: wrong vs the refs)
const WARM := Vector3(1.035, 1.0, 0.955)              # warm materials stay warm (only already-warm pixels)
const COOL_SHADE := Vector3(-0.016, 0.0, 0.050)       # snow in shade: TLD cyan-blue (was lavender 0.012/-0.004/0.030)
const SNOW_CYAN := Vector3(-0.050, -0.008, 0.026)     # near-neutral mid / bright pixels (snow) lean cyan
const CONTRAST := 0.18
const SHOULDER := 0.70                                 # first knee (see the two-knee shoulder in grade())

static func grade(c: Vector3, k := 1.0) -> Vector3:
	var l := c.dot(Vector3(0.2126, 0.7152, 0.0722))
	var mx0 := maxf(c.x, maxf(c.y, c.z))
	var sat0 := (mx0 - minf(c.x, minf(c.y, c.z))) / maxf(mx0, 0.001)
	# strongly saturated colours (the clear sky) lose more: TLD's sky is a pale, dusty blue
	var g := Vector3(l, l, l).lerp(c, SAT * (1.0 - 0.22 * smoothstep(0.35, 0.7, sat0)))
	var ws := smoothstep(0.0, 0.12, l) * (1.0 - smoothstep(0.12, 0.5, l))   # mid shadows, not the blacks
	var wh := smoothstep(0.50, 1.0, l)
	g += SHADOW_TINT * ws + HIGHLIGHT_TINT * wh
	# warm only what is tinted (sunlit, sky-blue): a grey overcast went yellow-grey with a flat shift
	var chroma := maxf(c.x, maxf(c.y, c.z)) - minf(c.x, minf(c.y, c.z))
	g = g.lerp(g * WARM, smoothstep(0.25, 0.8, l) * smoothstep(0.03, 0.14, chroma) * smoothstep(-0.01, 0.04, c.x - c.z))
	# snow in shade (mid values, blue-dominant) keeps TLD's lavender-blue instead of greying out with the desat
	var cool := clampf((c.z - c.x) * 4.0, 0.0, 1.0)
	var wm := smoothstep(0.35, 0.55, l) * (1.0 - smoothstep(0.72, 0.88, l))
	var csat := chroma / maxf(maxf(c.x, maxf(c.y, c.z)), 0.001)
	g += COOL_SHADE * wm * cool * (1.0 - smoothstep(0.25, 0.45, csat))   # not the sky
	g += SNOW_CYAN * smoothstep(0.35, 0.65, l) * (1.0 - smoothstep(0.04, 0.16, csat))
	# a gentle S back: desat + lift + shoulder flattened the trunks against the snow
	g = g.lerp(g * g * (Vector3(3.0, 3.0, 3.0) - 2.0 * g), CONTRAST)
	g = g * (1.0 - LIFT) + Vector3(0.90, 0.95, 1.0) * LIFT
	# W6 two-knee shoulder: ACES already squeezes sunlit snow into the top ~4 % (0.95-0.99), and the old
	# 0.86 knee x0.38 flattened that to +-1 level - noon snow was one flat white. Now the 0.70-0.90 band gives
	# way (x0.70) so the top band can keep a x0.90 slope: snow gradation survives, max stays 0.93 (not page-white).
	for i in 3:
		if g[i] > 0.90: g[i] = 0.84 + (g[i] - 0.90) * 0.90
		elif g[i] > SHOULDER: g[i] = SHOULDER + (g[i] - SHOULDER) * 0.70
	g = c.lerp(g, k)
	return g.clamp(Vector3.ZERO, Vector3.ONE)

static func lut(k := 1.0) -> ImageTexture3D:
	var imgs: Array[Image] = []
	for b in SIZE:
		var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for gi in SIZE:
			for r in SIZE:
				var c := grade(Vector3(r, gi, b) / float(SIZE - 1), k)
				img.set_pixel(r, gi, Color(c.x, c.y, c.z))
		imgs.append(img)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, SIZE, SIZE, SIZE, false, imgs)
	return t

static func apply(env: Environment, k := 1.0) -> void:
	env.adjustment_enabled = k > 0.0
	env.adjustment_brightness = 1.0; env.adjustment_contrast = 1.0; env.adjustment_saturation = 1.0
	env.adjustment_color_correction = lut(k) if k > 0.0 else null
