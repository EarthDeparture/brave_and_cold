"""W20: one-day collapse. Re-times and rewrites lookout_broadcasts.json in place (ids / audio paths kept).
Day-1 scripts: claude/w20-day1-collapse-radio-scripts-2026-11-18.md. Idempotent: run again = same result."""
from pathlib import Path
import json
R = Path(__file__).resolve().parents[2]
P = R / 'brave-and-cold/data/lookout_broadcasts.json'
d = json.loads(P.read_text(encoding='utf-8'))
H = lambda hh, mm: hh + mm / 60.0
NEW = {
 'public_d1_06': (1, H(6, 0), 'Morning weather', "Good morning. Elliot Ward, North Ridge Public Radio, six o'clock. A cold, clear start, with cloud building this afternoon. Fuel and grocery deliveries are due in town later today. Logging crews, the grader is on the junction this morning, so expect a short wait. In the city, a fast seasonal fever has emergency rooms busy; rest, fluids, and call ahead. Next bulletin around eight."),
 'dispatch_d1_08': (1, H(6, 35), 'Assignment', "Kestrel Seven, June at dispatch. Good signal. Short list today. Weather readings from the deck. Inspect the transfer cabinet, then collect the replacement relay; it's boxed on the counter at North Ridge Supply. Fit it and sign it off before dark. Mara set a dry trunk below the tower for your woodbox. The lookout's yours for the week. Read the desk log before you go."),
 'public_d1_12': (1, H(7, 40), 'Eight o\'clock', "Elliot Ward, a little early with the eight o'clock. Cold and calm across the valley. The clinic is open; Nurse Sam Roy is on house calls this morning and asks anyone with a fever to phone ahead before coming in. The grader is working the logging road. City rail is running, with some delays on the coast line. More around ten."),
 'dispatch_d1_14': (1, H(8, 30), 'Work check', "Kestrel Seven, June. Mara says the crew cache on the access track has water and dressings. It's a reserve, not a lunch stop. Take the logging track to the road for the relay, and leave yourself daylight for the climb back. Your handset picks up the public station too, so keep it on you. Rowan says the case is waiting."),
 'public_d1_17': (1, H(9, 15), 'Fever spreading', "Elliot Ward, quarter past nine. City hospitals are now asking people to stay home unless seriously ill. The fever is spreading faster than expected, and some clinics have stopped taking walk-ins. Officials say there is no cause for alarm. Here in North Ridge the logging road is clear after grading, and the community hall supper is still on for Friday."),
 'dispatch_d1_20': (1, H(9, 55), 'Head office wants it today', "Kestrel Seven, June. Mara made the junction and marked the timber pull-off for you. Odd one: head office wants the relay signed off today, not this week. They wouldn't say why. The supply truck is still booked for this afternoon. If you're still on the deck, it's time to get moving."),
 'public_d1_24': (1, H(10, 35), 'Traffic on the coast road', "This is Elliot Ward. We've had calls about heavy traffic on the coast road this morning. As far as we know, that's people heading north to family. It's a quiet day otherwise, cold and still on the ridges. If you're out working, keep warm and check in with someone. Fuel and grocery deliveries are still expected this afternoon."),
 'dispatch_d2_08': (1, H(11, 15), 'Grader and crew spur', "Kestrel Seven, June. If you're on the road, watch for the grader at the junction; the driver says he's running late and coughing his lungs out. Mara's crew is clearing deadfall near town. On your way back, isolate the labelled crew spur at Mara's markers. Every watt counts on the backup. Keep the stove going."),
 'public_d2_06': (1, H(11, 50), 'Coast line suspended', "Elliot Ward, ten to twelve. A correction to this morning: city rail has suspended the coast line, and phone lines to the city are slow. Nurse Roy reports several people at the clinic with high fevers. She asks families to keep the sick at home and keep them warm. The grader has finished on the logging road. Deliveries are now running late."),
 'dispatch_d2_14': (1, H(12, 30), 'Truck held', "Kestrel Seven, June. Bad news on the delivery. The truck's held at the depot. The driver called in sick, along with half the yard. Everybody has this fever. Mara's cache is there if you need it. Get the relay home and commission it, and don't wait around by the road."),
 'public_d2_12': (1, H(13, 5), 'Cars arriving', "Elliot Ward, just after one. More cars than usual are coming into North Ridge off the coast road, and some are asking for the clinic. Please keep the clinic road clear. City hospitals report very long waits, and officials repeat that this is a seasonal fever. Nothing else unusual to report in North Ridge."),
 'public_d2_17': (1, H(13, 40), 'City incidents', "Elliot Ward with an update. Police in the city are responding to violent incidents at two hospitals. Officials describe them as isolated and have not linked them to the fever. Several stations closed early. Here in North Ridge, the supply truck is being held at the depot. We'll bring you more as we get it."),
 'dispatch_d2_20': (1, H(14, 15), 'Head office quiet', "Kestrel Seven, June. Head office has gone quiet, and I can't get through to the city; the lines are jammed. Probably nothing. Mara's crew is staying in town tonight. Finish what you're doing and get back up to the lookout. If you have family in the city, try them while you still can."),
 'public_d2_24': (1, H(14, 50), 'City emergency', "Elliot Ward, still on the air. The incidents in the city have spread across several districts in the last hour. Hospitals have locked their doors, and police are asking residents to stay inside. Intercity trains are suspended. Officials still give no cause. Phone lines to the city are overloaded. From now on we'll come on every hour, or sooner."),
 'public_d3_06': (1, H(15, 25), 'Contact lost', "Elliot Ward. We've lost contact with our city newsroom. Cars have been arriving in North Ridge since about noon, many with injured passengers, and the clinic is treating them in its rear yard. The coast road is closed. Please stay home unless you must travel, and keep the clinic road clear."),
 'dispatch_d3_08': (1, H(16, 0), 'Stop work', "Kestrel Seven, June. You heard Elliot. Head office still isn't answering. The clinic is overwhelmed, so Mara's taken the crew over to help. Stop work. Forget the list. Get yourself back to the lookout, keep the handset on you, and stay out of town unless you have to be there."),
 'public_d3_12': (1, H(16, 35), 'Attacks in town', "This is not a scheduled bulletin. A short time ago, people at the clinic were attacked by patients who had arrived from the city. Several are badly hurt. Some witnesses say the attackers had already died. Stay away from the clinic and the town road. Lock your doors. Do not try to help anyone acting violently. I'll stay on as long as I can."),
 'dispatch_d3_14': (1, H(17, 10), 'Trouble at the clinic', "Kestrel Seven, June. Something has gone very wrong at the clinic. Mara called from the service yard. People were bitten, and one of the dead got up. Police aren't answering. She's moving the crew out to the western junction. Stay out of town. Lock the lookout door. Bring in water and firewood now, while there's light."),
 'public_d3_17': (1, H(18, 20), 'The dead are rising', "Elliot Ward. Emergency crews now confirm it. People who die from these attacks get up again, and they attack the living. They've been seen on the town road and at the western junction. Avoid them. Secure your shelter. The power network is failing across the region. Fill containers with water and bring in fuel while you still can."),
 'dispatch_d3_20': (1, H(20, 25), 'Crew silent', "Kestrel Seven, June. Mara's last call was from the western junction. Then the crew stopped answering. The mains are failing all over the district; switch off what you don't need and run on the backup. I tried the city exchange for your sister. Nothing gets through. Secure the lookout and keep the stove going. Don't go looking for anyone in the dark. I'll try you in the morning."),
 'public_d3_24': (1, H(23, 10), 'Mains failed', "Elliot Ward. Mains power has failed across North Ridge, and this station is on reserve. The infected are moving through town, along the roads and around the store. Nurse Roy and the clinic staff left on foot this afternoon. No relief convoy is coming tonight. Keep your door secured and your fire small. If you can hear me, stay where you are. I'll be back at first light."),
}
LATER = {  # old days 4-5 -> days 2-3 (Elliot goes back to regular hours on purpose)
 'public_d4_06': (2, 6.0), 'dispatch_d4_08': (2, H(8, 20)), 'public_d4_12': (2, 12.0), 'public_d4_17': (2, 17.0), 'public_d4_24': (2, 24.0),
 'public_d5_06': (3, 6.0), 'public_d5_12': (3, 12.0), 'public_d5_17': (3, 17.0), 'public_d5_24': (3, 24.0),
}
for e in d['broadcasts']:
    if e['id'] in NEW:
        e['day'], e['hour'], e['title'], e['text'] = NEW[e['id']]
    elif e['id'] in LATER:
        e['day'], e['hour'] = LATER[e['id']]
    else:
        raise SystemExit('unmapped broadcast ' + e['id'])
    e['window_game_s'] = 1740
for e in d['broadcasts']:
    if e['id'] == 'public_d4_24':
        e['text'] = e['text'].replace('I kept the regular times because', "I've gone back to the regular times because")
d['broadcasts'].sort(key=lambda e: (e['day'], e['hour']))
d['schema'] = max(int(d.get('schema', 1)), 2)
d['public_days'] = 3
d['public_hours'] = []   # W20: public windows come from the entries themselves, not fixed hours
d['public_window_game_s'] = 1740
d['story'] = {
 'note': 'W20 one-day collapse. Day 1: ordinary morning, cracks from ~09:15, the city falls 13:00-15:30, clinic attack 15:45, everyone infected by 23:30. Days 2-3: the radio dies. Calendar day/hour.',
 'disruption': {'day': 1, 'hour': 14.83},
 'grid_fail': {'from': {'day': 1, 'hour': 20.0}, 'to': {'day': 1, 'hour': 22.5}},
 'infected_cohorts': [
  {'day': 1, 'hour': 12.67, 'share': 0.05, 'anchor': 'roads'},    # early strays off the coast road
  {'day': 1, 'hour': 15.75, 'share': 0.12, 'anchor': 'clinic'},   # the clinic attack
  {'day': 1, 'hour': 17.0, 'share': 0.25, 'anchor': 'clinic'},
  {'day': 1, 'hour': 19.5, 'share': 0.6, 'anchor': 'roads'},
  {'day': 1, 'hour': 23.5, 'share': 1.0, 'anchor': 'roads'},
 ],
}
# guard: no two messages closer than 35 game minutes
times = [((e['day'] - 1) * 24 + e['hour']) for e in d['broadcasts']]
for a, b in zip(times, times[1:]):
    assert b - a >= 34.9 / 60, (a, b)
P.write_text(json.dumps(d, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
print('broadcasts', len(d['broadcasts']), 'day1', sum(1 for e in d['broadcasts'] if e['day'] == 1))
