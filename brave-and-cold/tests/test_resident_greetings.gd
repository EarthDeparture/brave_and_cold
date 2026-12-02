extends "res://tests/test_town_life.gd"

func run() -> void:
	create_timer(180).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var bank := ResidentGreetings.new()
	for id: String in TownResidentState.IDS:
		var first := bank.select(id, 0, 1, false, 100000)
		check(not first.is_empty() and not bool(first.get("returning",false)), "first meeting is not a reunion: " + id)
		check(bank.select(id, 0, 1, true, 100001).is_empty(), "rapid reopen is silent: " + id)
		var second := bank.select(id, 0, 1, true, 131000)
		check(second.id != first.id, "consecutive audible greetings vary: " + id)
		for pool: Array in bank.entries[id].lines.values():
			for line: Dictionary in pool:
				var stream := bank.stream(line)
				check(stream != null and stream.get_length() > .5 and stream.get_length() < 6, "real short voice clip: " + String(line.id))
	for phase in [3,4,5,6]:
		check(bank.select("rowan",phase,3,true,999999).is_empty(), "nonresponsive resident cannot greet: %d" % phase)
	check(bank.select("missing",0,1,false,999999).is_empty(), "unknown resident is silent")
	var ill := bank.select("rowan",2,3,true,999999)
	check(ill.id in ["rowan_distance","rowan_rest"], "ill Rowan never gives a cheerful shop greeting")
	var urgent := bank.select("sam",0,3,true,999999)
	check(urgent.id in ["sam_hurt","sam_quick"], "late clinic greeting fits the collapse")
	StoryTime.compressed = false
	var world: Node3D = await build()
	var life: TownLife = world.town_life
	var actor: TownResident = life.actors.rowan
	var conversation := life.conversation
	world.opening.walkie.stop()
	world.player.position = actor.global_position + Vector3(0,world.player.eye_h,2)
	conversation.open(actor)
	check(conversation.is_open and conversation._voice != null and conversation._voice.playing, "opening the real conversation starts a spatial greeting")
	check(conversation._voice.get_parent() == actor and conversation._greeting.text != "", "voice comes from the resident with matching written caption")
	check(conversation._line.text == life.line_for(actor,"greeting") and conversation._line.size.y == 110, "existing story text retains its full reading area")
	conversation.choose("relay")
	check(conversation._voice == null and conversation._greeting.text == "" and conversation._line.text == life.line_for(actor,"relay"), "choosing a topic cuts the greeting immediately and preserves the response")
	conversation.close(); conversation.open(actor)
	check(conversation._voice == null and conversation.is_open, "reopening within cooldown still permits silent conversation")
	conversation.close(); conversation.greetings._last_ms.clear()
	conversation.open(actor)
	world.opening.walkie.stream = bank.stream(bank.entries.rowan.lines.ordinary[0]); world.opening.walkie.play()
	conversation._process(.01)
	check(conversation._voice == null and conversation.is_open and conversation._greeting.text != "", "a dispatch starting mid-greeting interrupts its voice without closing conversation")
	world.opening.walkie.stop(); conversation.close(); conversation.greetings._last_ms.clear()
	conversation.open(actor); world.player.health -= 1; conversation._process(.01)
	check(not conversation.is_open and conversation._voice == null and not world.player.ui_open, "damage interrupts voice and restores controls")
	world.player.health += 1; conversation.greetings._last_ms.clear()
	conversation.open(actor); when(world,3,18)
	check(not conversation.is_open and conversation._voice == null, "deterioration interrupts a spoken greeting")
	when(world,1,10); conversation.greetings._last_ms.clear()
	world.opening.walkie.stream = bank.stream(bank.entries.rowan.lines.ordinary[0]); world.opening.walkie.play()
	conversation.open(actor)
	check(conversation.is_open and conversation._voice == null and conversation._greeting.text != "", "live handset speech keeps priority without losing the greeting caption")
	conversation.close()
	world.queue_free(); await process_frame; await process_frame
	print("RESIDENT_GREETINGS_TEST checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
