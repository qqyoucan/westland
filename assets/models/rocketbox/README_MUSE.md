# Westland ready-rigged character candidate kit
Source: Microsoft Rocketbox (MIT; copyright 2020 Microsoft); source repository https://github.com/microsoft/Microsoft-Rocketbox . Converted-source release: https://github.com/ch-bas/rocketbox-threejs/releases/tag/v0.1.5 ; see included LICENSE-ROCKETBOX.md and CREDITS.md. Source previews show upstream characters before our changes (some carried weapon geometry may differ).
 
## Selection (actual GLB files)
- Police_Male_02: masked tactical lead candidate (9,787 triangles after removal of pistol material).
- Police_Female_01: armored female / guard (9,583 triangles after removing gun-material primitives).
- Military_Male_01 and Military_Female_01: faction guards.
- Male_Adult_04 and Male_Adult_18: civilian / scavenger bases.
- Female_Adult_04: civilian / trader boots and jacket.
- Medical_Male_01: clinic doctor.
- Construction_Male_01: scrap worker.
 
Preprocessing: downloaded the published mid LOD, decompressed EXT_meshopt_compression, dequantized attributes, removed facial blendshapes for overhead gameplay, converted textures into ordinary PNG and resized to 512px (selected male lead body/head color up to 1024px); removed separately material-labelled firearm primitives on police characters. Original skeletons, skins, UVs and rest pose retained; no new gameplay animations added. No claim of automatic compatibility with existing 45-bone retarget.
 
## Muse integration (do not replace gameplay)
1. Import Police_Male_02.glb as-is in a separate character comparison scene. Inspect Skeleton3D nodes and actual rest transforms, create bone-name map for original 3ds Max Biped names (Bip01 L/R ... Finger0 through Finger4, hand etc). Check whether two skin bindings share skeleton or need coordinated updates. No manual mesh stretching, no clothing weight transfer. Retarget only visual skeleton; keep legacy 48 move IDs, authoritative phase clock, input, hit logic, movement, collision and existing weapons.
2. First test one character with existing idle, walk, run, hit, block, single sword, big sword, sword/shield, dagger and death/respawn. Set per-model wrist grip/hand bone axes; do not infer valid gripping merely from IK wrist distance. Remove or hide any unwanted carried props/holster meshes as appropriate; no new weapons. No mesh/style mass modification until this one succeeds.
3. Compare in original actual main.tscn at game zoom, not just a T-pose showroom. Visual accept: shoulders/underarms clean, fingers close around handle, feet planted, no new clipping, shield orientation correct, weapon held naturally. Test actual input on iPad; distinguish software-render screenshot FPS from hardware. Use prior playable version as fallback. No change to buildings in this task.
4. Only after lead is approved, test female guard and remaining roles. Use armor texture tint selectively, not a whole-body flat tint. For many NPCs use LOD, shared materials and animation update throttling.
 
These are contemporary tactical and civilian models, NOT final cyber-wasteland art. Stylistic aging and limited additions can follow once deformation is good. Do not copy other games' assets.
