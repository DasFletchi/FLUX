# Video-Only Branch Notice (`video/tnt-nuke`)

> **Disclaimer:** The changes on this branch (TNT block, Hydrogen Bomb, scorched crater block, procedural textures/SFX, explosion/mushroom-cloud effects, fly-cam, and minimal HUD) are **100% AI-generated without my supervision**.

I currently see **no real use case** for TNT or a Hydrogen Bomb in **FLUX**, and I didn't want to spend extra time manually coding and polishing something that only shows up for a few seconds in a video. This branch is kept strictly separate for transparency/archiving and is **not intended to be merged into `main`**.

## What's Added
- Block ID `8`: TNT (`scenes/blocks/materials/tnt.tres`, `assets/video_tnt/tnt_side.png`)
- Block ID `9`: Hydrogen Bomb (`scenes/blocks/materials/hbomb.tres`, `assets/video_tnt/hbomb_side.png`, `hbomb_emission.png`)
- Block ID `10`: Scorched crater ash (`scenes/blocks/materials/scorch.tres`, `assets/video_tnt/scorch.png`, `scorch_emission.png`)
- `scripts/explosion_manager.gd` + procedural WAV SFX under `assets/video_tnt/sfx/`
- `user://world_video_tnt.sqlite` save path override in `scenes/world.tscn` so the main save stays untouched

## Controls (Video Worktree)
- `1` / `2` / `3`: Grass / TNT / H-Bomb
- `RMB`: Place block
- `F`: Ignite targeted bomb (or throw primed TNT / drop primed H-Bomb)
- `G`: Detonate all placed TNT & H-Bombs
- `T`: H-Bomb Air-Drop onto target
- `V`: Toggle smoke / mushroom clouds on/off
- `B`: Toggle `0.35x` slow-mo
- `C`: Toggle fly mode (`Space` up, `Ctrl` down, `Shift` faster)
- `H`: Toggle mini HUD

## Highlights (Video-Only Build)
- Strict 1-to-1 voxel-to-rigidbody conversion (every destroyed voxel becomes a real `MultiMeshManager` RigidBody)
- Jolt limits raised in `project.godot` (`max_bodies = 65536`, `max_body_pairs = 262144`, `max_contact_constraints = 131072`)
- `static_update()` muted in `block_interactor.gd`'s `change_block()` to prevent landed rubble from triggering infinite `"Nuking overhang :)"` loops
