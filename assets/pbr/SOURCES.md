# PBR texture sources (CC0)

Downloaded and processed 2026-12-20. All sources are CC0 (public domain dedication):
Poly Haven assets are CC0; ambientCG assets are CC0. No attribution required; recorded here for provenance.
Raw downloads: `../pbr_cc0_raw/` (incl. `process_pbr.py`, the exact processing script; Poly Haven `*.json` are the API file listings).
Procedural predecessors backed up in `../../backup/pbr-procedural/`.

| Output (`assets/pbr/<name>_*.jpg`) | Source | Source URL |
|---|---|---|
| painted_metal | Poly Haven `green_metal_rust` 1k | https://polyhaven.com/a/green_metal_rust |
| bare_steel | Poly Haven `metal_plate_02` 1k | https://polyhaven.com/a/metal_plate_02 |
| leather | Poly Haven `fabric_leather_01` 1k | https://polyhaven.com/a/fabric_leather_01 |
| fabric | Poly Haven `denmin_fabric_02` 1k (spelling as on Poly Haven) | https://polyhaven.com/a/denmin_fabric_02 |
| concrete | Poly Haven `concrete` 1k | https://polyhaven.com/a/concrete |
| concrete_layers | Poly Haven `concrete_layers` 1k | https://polyhaven.com/a/concrete_layers |
| rusty_metal | Poly Haven `rusty_metal_02` 1k | https://polyhaven.com/a/rusty_metal_02 |
| shutter_rust | Poly Haven `rusty_metal` 1k (horizontal slats) | https://polyhaven.com/a/rusty_metal |
| worn_asphalt | Poly Haven `worn_asphalt` 1k | https://polyhaven.com/a/worn_asphalt |
| wood | Poly Haven `wood_planks_grey` 1k | https://polyhaven.com/a/wood_planks_grey |
| rubber | ambientCG `Rubber001` 1K-JPG | https://ambientcg.com/view?id=Rubber001 |

Poly Haven files fetched via `https://api.polyhaven.com/files/{id}` -> 1k jpg Diffuse / nor_gl / Rough / arm
(arm = AO/Rough/Metal packed; AO taken from arm R, metal from arm B). MD5s verified against API for the first batch.
ambientCG fetched via `https://ambientcg.com/get?file={id}_1K-JPG.zip`, NormalGL variant used (OpenGL).

## Downloaded but NOT used (kept in pbr_cc0_raw)
- ambientCG `PaintedMetal015` (originally specified for painted_metal): diffuse contains large
  black/white camo blotches and the text "SECTOR 4B" — repeats visibly when tiled on armor.
  Replaced with Poly Haven `green_metal_rust`.
- ambientCG `MetalPlates001` (originally specified for bare_steel): regular dot-grid pattern,
  reads as perforated sci-fi panel rather than bare steel. Replaced with Poly Haven `metal_plate_02`.
- Also previewed/downloaded as candidates, unused: Poly Haven `rusty_painted_metal`, `blue_metal_plate`,
  `metal_plate` (diamond plate), `painted_metal_shutter`, `wood_planks`.

## Processing (process_pbr.py, deterministic seed)
- Sizes: diffuse + normal 1024x1024 JPG q85 (normal 4:4:4, diffuse 4:2:0); rough/ao/metal 512x512 grayscale JPG q85.
  Normal maps are OpenGL orientation, unmodified apart from re-encode.
- Colour grade per material: desaturate + darken + grey-green/grey-brown tint to remove pastel/plastic look.
  Denim fabric de-blued to grey-olive; rust oranges pulled to brown-grey; painted metal kept muted military green.
- Tileable overlays only (wrap-blurred periodic noise, so tiling stays seamless; verified with 2x2 tile sheet):
  armour chipped-paint/edge wear synthesised from normal-gradient + roughness + speckle masks, blended to bare
  steel colour and written into the metal map (painted_metal metal = wear mask); grime blotches and rust speckle
  on metals; vertical rain streaks + rust weep + crack/seam darkening on concrete; sun-fade + dirt on fabric;
  dark pits on rust; oil stains/dust on asphalt; dust film on rubber.
- Roughness floors raised on paint/leather/fabric/concrete/rubber/asphalt/wood so nothing reads glossy-plastic;
  bare steel roughness pulled down (mean ~108/255). AO softened (lifted floor) to avoid double-darkening.
  Non-metals metal=0; rust metal only slight (<=0.35) in low-roughness exposed spots; bare_steel metal ~0.92.
- Rubber001 has no AO/metalness in source: metal=0, AO derived from its displacement map.
- Known traits: leather diffuse has a stitched seam near the left edge (repeats per tile, reads as panel stitching);
  bare_steel has a plate-seam grid (scale depends on UV); concrete has vertical formwork ribs.
- `rubber_*` and `wood_*` are new names: no `.import` files yet, Godot will generate them on next import.
