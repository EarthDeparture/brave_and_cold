# Audio credits & licence

The sounds in the table below come from the **Sonniss GDC 2026 Game Audio Bundle** (free, royalty-free,
no attribution required, unlimited projects, commercial use allowed; licence PDF is inside each bundle zip:
"License - GDC Game Audio.pdf"). Credit is still given here as courtesy.

Clips are cut, mono-mixed, resampled to 44.1 kHz, loudness-normalised and (for loops) crossfaded by
`tools/audio/sonniss_import.py`; the level report is `tools/audio/sonniss_report.txt`.
Do not re-distribute the raw packs; only the processed clips in `brave-and-cold/assets/audio/` ship.

| Game use | Source pack (vendor) |
|---|---|
| wolf growl / attack (Werewolf Growl), bear growl (pitched down) | Epic Stock Media - Halloween Game Haunted House and Horror Audio Scare Kit |
| wolf hurt (dog grunt) | 344 Audio - Dog Vocalisations Vol. 1 |
| bear roar | 344 Audio - Dinosaurs Vol. 2 |
| bear attack | 344 Audio - Dinosaurs Vol. 1 |
| zombie attack / death / hurt / idle | Epic Stock Media - Humanoid Creatures Vol 4 (Monstrous and Undead Creature Vocalization) |
| zombie idle (exhale) | SoundBits - Vox Bestiae Source Elements |
| zombie idle (panting) | SoundBits - Vox Hominis Human Effort Voices |
| wind loop | 344 Audio - Extreme Winds Vol. 1 |
| campfire loop | Ivo Vicic - Campfire / Bonfire FX |
| cloth rustle | InMotionAudio - Foley T-Shirt |
| thud (body hit) | 344 Audio - Cinematic Fight Vol. 1 |
| chop (wood impact) | 344 Audio - Historical Weapons Vol. 2 |
| hammer (metal tap) | Epic Stock Media - HD Game Materials |

The rifle report kit in `assets/audio/weapons/` combines synthesized reports and reflections with edited Sonniss
mechanism recordings. `tools/audio/gen_gunshots.py` builds that kit. Some other effects still use `systems/sfx.gd`.

## Recorded door and gate mechanisms

`tools/audio/import_recorded_doors.py` now replaces the former oscillator-based gate foley and supplies
`door_open`, `door_swing`, `door_shut`, `gate_hinge`, `gate_latch` and `gate_stop`.
The source recordings are from the same project-owned Sonniss GDC 2026 library:

- InMotionAudio — USA Hotel: `DOORMetl_StairWellDoor01_InMotionAudio_USAHotel.wav`.
- Epic Stock Media — HD Lock And Mechanism Sound Design Kit:
  `MECHLtch_Click Deep Mechanism Latch Button Nearfield Thunk 02_ESM_HDLM.wav`.

Edits retain the original pitch, fold to mono, resample to 44.1 kHz PCM16, remove DC, apply a restrained
65 Hz–10.5 kHz band limit and short edge fades, and cap the peak at −6 dBFS. Source slices and hashes are
recorded in `assets/audio/sfx/recorded_doors.json`. Opening handling lasts 0.65 s to match the paired-door
animation. The final impact is a separate event emitted only when the closed leaf reaches its frame.
`gen_route_foley.py` remains a compatibility entry point for the recorded-source importer.

## Bunker computer music

The computer in B2 Sleeping A plays the user-supplied `C:/Users/parst/Development/dnb_theme.wav`.
The source is preserved unchanged as `assets/audio/music/bunker_dnb_theme.wav`: 138.94 seconds,
48 kHz stereo PCM16. No composer or additional license is inferred from the supplied filename.
`bunker_dnb_theme.json` records its SHA-256 and source. Godot imports it with QOA compression;
one looping positional source between the speakers preserves the original pitch and timing.
Music-volume settings, world hearing effects, doorway attenuation and room/floor isolation apply.

| Supplied recording | Project asset | Use and processing |
|---|---|---|
| `Silencer Rifle.wav` | `brave-and-cold/assets/audio/weapons/suppressed/rifle.wav` | Complete firing report for the Ridge Varmint Rifle with a fitted moderator. Kept 0.235–1.190 s of the source, folded to mono, resampled to 44.1 kHz PCM 16-bit, faded over 2 ms in and 25 ms out, and peak matched to −1 dBFS. |
| `Silencer Pistol.wav` | `brave-and-cold/assets/audio/weapons/suppressed/pistol.wav` | Service 9 with its fitted suppressor. Kept 0.154–0.831 s of the source, folded to mono, resampled to 44.1 kHz PCM 16-bit and peak matched to −1 dBFS. Original at `tools/audio/sources/suppressed/pistol.wav`. |

Both recordings were supplied by 7Grim. Their original license was not specified with the files.
The three open Service 9 variants use the synthesized pistol report class in `tools/audio/gen_gunshots.py` with seeds 9017–9019.
