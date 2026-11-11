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

| Supplied recording | Project asset | Use and processing |
|---|---|---|
| `Silencer Rifle.wav` | `brave-and-cold/assets/audio/weapons/suppressed/rifle.wav` | Complete firing report for the Ridge Varmint Rifle with a fitted moderator. Kept 0.235–1.190 s of the source, folded to mono, resampled to 44.1 kHz PCM 16-bit, faded over 2 ms in and 25 ms out, and peak matched to −1 dBFS. |
| `Silencer Pistol.wav` | `brave-and-cold/assets/audio/weapons/suppressed/pistol.wav` | Service 9 with its fitted suppressor. Kept 0.154–0.831 s of the source, folded to mono, resampled to 44.1 kHz PCM 16-bit and peak matched to −1 dBFS. Original at `tools/audio/sources/suppressed/pistol.wav`. |

Both recordings were supplied by 7Grim. Their original license was not specified with the files.
The three open Service 9 variants use the synthesized pistol report class in `tools/audio/gen_gunshots.py` with seeds 9017–9019.
