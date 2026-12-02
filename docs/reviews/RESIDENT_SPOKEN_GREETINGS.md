# Resident spoken greetings

Opening a conversation now plays one short greeting from that resident's head
position, alongside the existing acknowledgement gesture. A separate written
caption uses the same authored text as the audio; the original story greeting
and topic choices remain available immediately. Choosing a topic, closing,
walking away, taking damage, or a resident changing phase interrupts the voice.
The game continues running throughout the exchange.

There are 17 original lines across Rowan, Lin and Sam. First meetings exclude
reunion lines; subsequent audible greetings avoid immediate repetition.
Rowan's worried and ill phases use separate pools. Late supporting-worker lines
follow the existing `StoryTime` legacy calendar rather than introducing another
timeline. Dead, infected, departed and unresponsive residents never greet.

Each resident has a 30-second real-time cooldown in the current session. Rapid
reopening still opens the dialogue but does not replay a voice. A live handset
broadcast suppresses or interrupts greeting audio, leaving the caption available;
greetings are never queued to play later. This presentation state is not saved,
so it cannot alter story history, inventory, schedules, or finite stock.

## Audio and replacement

The user selected local synthesized voices for this pass. These are development
performances using Windows System.Speech: David for Rowan and Sam at different
rates, Zira for Lin. They are not final actor performances. There is no runtime
speech synthesis, pitch shifting, network request, or lip-sync claim.

`data/resident_greetings.json` owns stable clip IDs, scripts, and context pools.
Run `tools/audio/gen_resident_greetings.ps1` with Windows PowerShell, then
`tools/audio/publish_resident_greetings.py` with the terrain Python environment,
then Godot's audio import. Raw speech stays in `tools/audio/generated`; the
published 22050 Hz mono PCM16 clips and provenance manifest are in
`assets/audio/resident_greetings`. Publication verifies exact script agreement,
duration, non-silence, and peak headroom; it trims silence, applies bounded level
normalization, and adds short edge fades. Future recorded performances can
replace the same IDs and update provenance without changing conversation code.

Only the selected short clip is loaded when a conversation opens. Each exchange
has at most one spatial player, freed on completion or interruption. Playback
respects the existing master-volume control. The conversation panel adds space
for the caption while preserving the existing 110-pixel story reading area.

Validation: `tests/test_resident_greetings.gd` checks all 17 actual voice resources,
selection rules, cooldowns and repetition, then opens real world conversations
to check captions, topic selection, damage, phase changes and handset priority.
`tests/test_town_life.gd` retains the existing story and save regression coverage.
