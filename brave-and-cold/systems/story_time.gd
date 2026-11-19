class_name StoryTime
extends RefCounted
## W20 one-day collapse. The town's authored history (residents, clinic notices, ledgers, dialogue) was written
## against a three-day lead-in: quiet Monday / Tuesday, the turn on Wednesday. It now plays out inside day 1.
## legacy_h() maps the real calendar to that authored ("legacy") calendar, so per-day content keeps its order and
## its relative spacing without every caller being re-timed by hand. Anchors are the broadcast pairs
## (new day-1 time -> the legacy slot that broadcast used to occupy). Day 2+ is the old day 4+ (shift of 48 h).
## Routines (who sleeps / works at what hour) keep the REAL hour; only phases and texts use the legacy calendar.
const ANCHORS := [   # [real hour on day 1, legacy hours since day-1 midnight]
	[0.0, 0.0], [6.0, 6.0], [6.583, 8.0], [7.667, 12.0], [8.5, 14.0], [9.25, 17.0], [9.917, 20.0],
	[10.583, 24.0], [11.833, 30.0], [13.083, 36.0], [13.667, 41.0], [14.25, 44.0], [14.833, 48.0],
	[15.417, 54.0], [16.0, 56.0], [16.583, 60.0], [17.167, 62.0], [18.333, 65.0], [20.417, 68.0], [24.0, 72.0],
]
const LATER_SHIFT_H := 48.0
## Tests of the per-hour routines (Lin's evening at home etc.) switch the compression off to exercise them on the
## authored calendar they were written for.
static var compressed := true

## Legacy hours since day-1 midnight for a real calendar position.
static func legacy_h(day: int, hour: float) -> float:
	if not compressed: return float(day - 1) * 24.0 + hour
	if day >= 2: return float(day - 1) * 24.0 + hour + LATER_SHIFT_H
	if day < 1: return hour
	var h := clampf(hour, 0.0, 24.0)
	for i in range(1, ANCHORS.size()):
		var a: Array = ANCHORS[i - 1]; var b: Array = ANCHORS[i]
		if h <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-6))
	return 72.0

static func legacy_day(day: int, hour: float) -> int:
	return int(floor(legacy_h(day, hour) / 24.0)) + 1

static func legacy_hour(day: int, hour: float) -> float:
	return fposmod(legacy_h(day, hour), 24.0)

## Same, from absolute calendar seconds (LookoutAssignment.last_s + calendar_origin_s).
static func legacy_day_from_s(abs_s: float) -> int:
	var day := int(floor(abs_s / 86400.0)) + 1
	return legacy_day(day, fposmod(abs_s, 86400.0) / 3600.0)
