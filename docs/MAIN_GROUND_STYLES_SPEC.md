# Main Island Ground Styles — Locked Specification

Status: **Approved design contract; implementation is not yet complete.**

This document is the single source of truth for the four selectable main-island ground styles. A style is not considered complete because its color, tint, or decorative patch distribution differs. Each style must have a distinct ground-surface geometry and a coherent material/detail treatment.

## Shared constraints

- Preserve the existing island footprint, walkable area, plateau placement, river clearance, and object-ground height reconciliation.
- Keep style switching atomic: the currently visible ground remains until the replacement is fully loaded, built, and validated.
- Keep cached source GLBs immutable. Per-style geometry/material changes must use private instances.
- Do not reload shared environment assets when switching ground style.
- Batch procedural details into a small number of meshes; avoid one scene object/draw call per tuft, patch, root, or rock.
- Use bounded geometry displacement and preserve walkability. No uncontrolled vertex growth or dense high-frequency noise.
- Maintain a mobile-conscious geometry/material budget and test the production WebGL build.
- Do not change the island's overall composition or use color-only variants as substitutes for geometry.

## Style 1 — Natural Meadow

**Identity:** An organic, softly rolling meadow.

Required:
- A genuinely deformed walkable meadow surface with broad, smooth, irregular landforms.
- Subtle secondary undulation; no obvious repeating sine-wave pattern.
- Natural grass palette variation and restrained ground-cover breakup.
- Earth paths that follow the terrain, blend into the meadow edges, and remain walkable.
- A continuous transition from the top surface into the island rim, without visible gaps or floating edges.

Reject if:
- The only difference from another style is tint or decorative patches.
- The ground reads as a flat reference mesh with a few raised decals.

## Style 2 — Original Forest

**Identity:** A woodland floor retaining the source assets' original visual character.

Required:
- Preserve and use the original forest ground assets and their intended source materials.
- Retain recognizable source texture/color character; do not apply the meadow recolor treatment.
- Add restrained, batched woodland-floor elements (e.g. roots, moss/leaf-litter forms) only where they fit the source style.
- Integrate forest paths and the surface-to-rim transition without obscuring the original asset identity.
- Keep the walkable collision/height sampling aligned with the final ground geometry.

Reject if:
- It is merely the untouched original mesh with no considered ground treatment, or merely the meadow with its original tint.
- Added forest details obscure source textures or create excessive draw calls.

## Style 3 — Emerald Meadow

**Identity:** A lush, full, smooth emerald-green ground plane with a clean premium finish.

Required:
- A distinct, fuller and smoother terrain profile than Natural Meadow; broad low-relief forms, not simply a lower-amplitude copy of the same wave field.
- Dense-looking but lightweight grass coverage, achieved through instancing/batching and material variation rather than thousands of independent objects.
- A coherent emerald palette with controlled tonal variation and readable path separation.
- Stable, continuous walkable surface and integrated paths/rim.

Reject if:
- It is only a cooler/darker green tint on the Natural mesh.
- Density is achieved by excessive individual meshes or high-cost transparency.

## Style 4 — Layered Earth

**Identity:** A geological island surface with readable soil/rock strata.

Required:
- A visibly different terrain construction with terraces, exposed soil bands, ledges, and controlled height transitions.
- Clear material separation between grass cap, soil, and rock; strata must read in geometry and silhouette, not color alone.
- Paths that appear embedded/cut into the ground where appropriate, not floating strips.
- A coherent connection between the top ground layers and the island cliff/rim.
- No thin, z-fighting, detached, or intersecting strata.

Reject if:
- It is only elongated brown patches or stronger noise on the meadow.
- Layering is represented only by texture/tint without geometric relief.

## Acceptance gates — required for every style

1. **Geometry identity:** each style has a distinct, inspectable geometry treatment. Natural, Emerald, and Layered must not share the same displacement field with only different scalar amplitudes. Original must retain its source forest asset identity.
2. **Visual identity:** all four styles are visibly distinguishable in the same camera, lighting, scale, and scene composition.
3. **Walkability:** surface sampling, planting/object placement, paths, plateau, and shoreline clearances remain correct after each switch.
4. **Atomic switching:** no blank frame, missing ground, partial replacement, or stale sampler after switching in either direction.
5. **Resource lifecycle:** no geometry/material leaks across repeated switching; cached source assets remain unchanged.
6. **Performance:** procedural detail is batched; vertex and draw-call budgets are measured and documented; no unbounded per-frame work.
7. **Production validation:** Dart analysis, geometry/terrain tests, asset-integrity checks, Flutter web build, and Pages deployment all pass.
8. **Visual evidence:** provide same-camera captures of all four styles. A green CI run alone is not visual acceptance.

## Current implementation audit (2026-12-15)

- Four style selectors exist.
- Natural, Emerald, and Layered currently use the same family of reference meadow GLBs.
- Original Forest selects the original textured mesh family.
- Batched micro-relief profiles exist for Natural, Emerald, and Layered.
- A low-amplitude sinusoidal vertex offset was added for Natural, Emerald, and Layered; Original is not sculpted.
- The current offsets are bounded (0.065–0.145 base amplitude; path receives 24%) but do **not** yet satisfy the distinct geometry requirements above.
- The current Layered Earth treatment does **not** yet implement actual soil strata/terraces.
- The current Original Forest treatment does **not** yet implement the required woodland-floor detail system.
- Therefore, **none of the four styles should be marked fully complete against this specification yet**. The current code is a working prototype foundation, not final acceptance.

## Implementation order

1. Lock this contract and preserve the four style names/selectors.
2. Audit the source GLB geometry/materials and the island rim/cliff interfaces.
3. Implement distinct geometry profiles, starting with Natural Meadow.
4. Implement Emerald Meadow as its own smooth/full profile, not a tint-only derivative.
5. Implement Layered Earth with actual stratified geometry and integrated cliff transition.
6. Complete Original Forest with source-faithful ground treatment and batched woodland details.
7. Validate switching, surface sampling, object placement, resource disposal, and mobile budgets.
8. Capture and compare all four styles under identical scene conditions before declaring completion.
