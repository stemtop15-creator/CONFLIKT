Sound effects (.wav), ambience loops and music (.ogg) in this folder are rendered by
tools/gen_sfx.py (python3 tools/gen_sfx.py). If a file is missing, the game falls back to
the sound synthesiser in scripts/systems/audio_manager.gd, so nothing ever breaks.

To replace a sound, put your own file with the same name here (.ogg, .wav or .mp3).
Variations: name them <id>_1, <id>_2, ... (e.g. step_sand_1..4) - one is picked at random.
Examples: shoot_blaster.wav, step_metal_2.wav, amb_harbor.ogg, music_game.ogg
