> **⚠️ NOTICE (`video/tnt-nuke` branch only):** The TNT block, Hydrogen Bomb, scorched crater block, textures/SFX, explosion/mushroom-cloud logic, and video controls on this branch are **AI-generated without my supervision**. I currently see no real use case for this in the game itself and was too lazy to spend more time manually building/polishing something that is only used for a few seconds in a video. This branch will **not** be merged into `main`. See [`VIDEO_ONLY_NOTE.md`](VIDEO_ONLY_NOTE.md) for details.

# FLUX

***FLUX*** is a multiplayer, physics-driven, procedurally generated crafting and survival sandbox inspired by Minecraft, but built around physics and emergent interactions. I wanted to make something that doesn't just copy Minecraft 1:1, but its core sandbox principles are simply really good. So FLUX takes some of those ideas and pushes them in a more physics-driven direction, because.... idk. I really like to enjoy physics. This decision (wich lowk is the whole game) is gonna bring me so much pain 😭🙏.

You can find the current [GDD](https://docs.google.com/document/d/11Ip6rSM0H4UV5j_N1TI8Ph-VdHjWmD1HTLgHJ_OqXRI/edit?tab=t.0) here, or a potentially outdated version in `/docs/FLUX GDD.md`.
### Tech

*Currently using:*
* Godot 4.8 (if this is not updated, I use Godot over Steam so it SHOULD be always the newest one)
* Zylann.Voxel
* Netfox
* Netfox.Noray

### TODOs / Performance
- [ ] **FastNoise2_3D (SIMD):** Recompile the addon with `fastnoise2=yes` and switch to `FastNoise2_3D` in the biome graphs (`Bifrost_desert` / `Bifrost_meadow`) to squeeze out the final 10–15% performance when flying fast through the voxel world.
- [ ] **Texture Atlas / Texture Array:** Convert individual block materials to a unified texture atlas using `VoxelBlockyModelCube`'s native tile mapping (`atlas_size_in_tiles`, `tile_top`, etc.). This will merge chunk meshes into a single surface and reduce draw calls down to 1 per chunk for lower-end hardware.

### TODOs / Physics & Destruction
- [x] **Block Aimbot:** Steer falling blocks mid-air so they land centered inside free voxel grid slots instead of sliding on edges.
- [x] **Adaptive Block Alignment (`VPhysics`):** Implemented adaptive up-axis snapping (`fancy_spin = false`, `_nearest_axis(current_basis.y)`, and `.dot()`-based `target_right` projection in `velocity_physics.gd`) so blocks settle onto whichever face is closest instead of twisting back to their original top face.
- [ ] **Uniform Block Textures:** Rethink block textures toward uniform all-sided materials (e.g., all-green grass blocks instead of a Minecraft-style 3-pixel top rim) so any landing orientation looks seamless.
- [x] **Floating Block Collapse (Flood-Fill):** Detect disconnected blocks when supports are broken and convert them into falling physics blocks.
- [ ] **Structural Weight & Overhang Stress:** Add per-material weight and support limits so over-extended overhangs collapse.
- [ ] ~~**Combined Falling Chunks:** Simulate disconnected multi-block structures as single rotating/tilting compound rigid bodies.~~ *(Deferred — out of scope for now due to dynamic meshing, center-of-mass, grid-resnap, and multiplayer cluster sync complexity.)*

### TODOs / Building & Placement
- [ ] **Prevent Placing Blocks Inside Players:** Check the target voxel's world-space `AABB` (accounting for `VoxelTerrain` scale `0.5`) against player collision bounds (`CharacterBody3D` under `World`, with a slight `.grow(-0.01)` tolerance) in `block_interactor.gd` before placing so blocks can't be placed inside/under your or another player's feet unless there is enough clearance (Minecraft-style jumping/pillaring).

### TODOs / World Generation
- [ ] **Smooth Biome Blending (Lerp Transitions):** Replace the hard chunk-level cutoff (`noise_val < 0.0`) in `bifrost_dispatcher.gd` between `desert_generator` and `meadow_generator` with smooth per-column / per-voxel blending across a transition zone (e.g., lerping terrain height and surface block selection from `biome_noise`) so biomes transition smoothly instead of forming hard chunk walls.



# CONTRIBUTING

Thank you for contributing to FLUX. By contributing you confirm you have the right to submit the code/assets and agree they may be used under the project's license.

### Please:
- Keep PRs focused and well‑documented.
- Include license references for any third‑party code or assets you add and confirm you have the right to contribute them.
- Add a Signed‑off‑by line in commits or the PR description (DCO‑style).
- Do not submit AI‑generated code. I may use AI tools for pair‑programming or, but I only commit code that I personally wrote, fully reviewed, and understand. If you use AI assistance, do not paste raw AI output into a PR: adapt and verify it yourself, and disclose the use of AI clearly in the PR description. Contributors must follow the same practice.

# THIRD-PARTY / NOTICE

This repository includes third-party components. Known third-party items:
- addons/zylann.voxel — MIT (see addons/zylann.voxel/LICENSE.md)
- addons/netfox — MIT (see addons/netfox/LICENSE.md)
- addons/netfox.noray — MIT (see addons/netfox.noray/README.md or LICENSE)
- addons/netfox.internals - MIT (see addons/netfox/README.md or LICENSE)
# Licensed under the FLUX Source Available License — see LICENSE.md
Copyright (c) 2026 DasFletchi
