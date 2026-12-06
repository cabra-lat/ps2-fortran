# Art Direction — Underwater Fantasy (`ps2-fortran`)

## Vision & Era Reference
A serene, mysterious 2004–2005 PlayStation 2 underwater world inspired by *Shadow of the Colossus*, *ICO*, and *Okami*: expressive silhouettes, glowing atmospheric shafts, painterly brushwork textures, depth-driven exponential/linear ocean haze, and fluid living motion over photographic realism.

## Color Palette
Pure black (`#000000`) and pure white (`#FFFFFF`) are avoided everywhere in favor of tinted deep indigo-navy shadows and warm cream highlights:
- **Abyss Backdrop / Lower Water Gradient**: Deep Navy `(6, 14, 34)` transitioning to Mid Ocean Blue `(12, 46, 92)`.
- **Shallow / Sunlit Canopy**: Shallow Cyan `(34, 146, 178)` modulating `GS_REG_FOGCOL` between Deep Navy `(10, 40, 78)` and Shallow Cyan `(28, 128, 162)`.
- **Warm Sun & God Rays**: Amber `(242, 184, 88)` and Gold `(246, 214, 104)` with Cream highlights `(244, 238, 222)`.
- **Bioluminescence**: Magenta `(224, 78, 174)`, Violet `(148, 86, 216)`, and Biolum Cyan `(68, 236, 232)`.

## Painterly Style & Texturing
- **Brushwork Surfaces (`PSMT8` + CSM1 CLUT)**: Multi-octave tiled value noise, directional sand/wood/stone brush strokes, and crevice ambient occlusion baked directly into vertex colors (`cr, cg, cb`).
- **Animated Iridescent CLUTs**: Coral sponges, staghorn branches, brain corals, and sea anemones cycle through 256-entry 32-bit palettes uploaded per frame via GIF `IMAGE` DMA reference transfers without touching vertex buffers.
- **Hardware Dithering (`DTHE=1`, `DIMX` 4×4 Bayer)**: Eliminates 16-bit (`PSMCT16`) ocean gradient banding while preserving **24-bit Z (`PSMZ24`)** precision and 100% resident textures in 4 MB GS eDRAM.

## Composition & Environmental Storytelling
- **Focal Monument**: A ~800-triangle carved basalt **Stone Whale-Fluke Sculpture** (`(0, -5.6, -24)`) ringed by pulsing spiral runes, coral clusters, rising bubbles, and a circling school of reef fish.
- **Sunken Shipwreck**: A ~2,000-triangle tilted wooden hull (`(12, -7.2, 8)`) breached mid-ships with alpha-cutout damaged planks (`TEX_SHIP_DAMAGE`), hanging animated algae, swaying anchor chains, and volumetric god rays pouring into its interior.
- **Natural Canyon & Arches**: Stepped strata canyon walls with moss overlays and two stone arches spanning the corridor, framed by 72 swaying multi-LOD kelp columns and 12 slow-turning floating boulders.
- **Living Motion**: 172 Boids-steered reef/angelfish with COP2 tail beats, 4 six-bone skinned Manta Rays gliding overhead, 720 drifting twinkling plankton specs, and 140 wobbling refraction bubbles popping near the rippling waterbox canopy.

## Lighting & Fog Discipline
- **3-Directional + Ambient + Crevice AO**: Warm sunlit top-right key, cool cyan bounce fill, subtle bioluminescent canyon rim light, and height/normal vertex ambient occlusion.
- **GS `FOGCOL` & `XYZF2.F` Linear Haze**: Starts at `20.0` units (`F=255`) and reaches full water haze at `100.0` units (`F=0`), masking world boundaries and kelp LOD transitions seamlessly.
