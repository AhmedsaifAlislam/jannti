# Procedural Paradise — Rebuild Specification

## Goal
Build a new, asset-free 3D paradise island prototype in isolation. Do not replace or modify the production Jannati3DScreen until the prototype passes visual and performance acceptance on the physical CPH2637 device.

## Current baseline
The production scene is built from many imported GLB assets and sidecar textures. The prototype must not depend on GLB, downloaded models, image textures, or external asset packs for environment geometry.

## Art direction
Stylized fantasy paradise: rich but controlled detail, coherent shapes, readable silhouettes, soft terrain transitions, a unified palette, and no visibly disconnected props. Avoid primitive-looking cubes and avoid photorealism.

## Build order
1. Continuous island terrain mesh with deterministic height field and shared shoreline perimeter.
2. Cliff skirt whose top boundary uses exactly the same perimeter samples as the terrain; no seam or floating ledge.
3. Procedural river ribbon sampled against terrain height, with a connected waterfall at the island edge. The river must not terminate abruptly.
4. Integrated paths and banks that conform to terrain rather than floating above it.
5. Procedural rocks, trees, grass and flowers. Use deterministic placement, slope/height checks, spacing and exclusion zones.
6. Cohesive lighting and day/night palette.
7. Camera controls with bounded pan, zoom and stable target.

## Engineering constraints
- Keep the prototype in its own module/screen; do not alter the production screen or user data.
- No external GLB models, external textures, network downloads, or image assets for the new environment.
- Prefer generated vertex colors/materials and shared geometry.
- Reuse geometry/materials; use instancing or merged geometry where supported by the current three_dart version.
- Do not disable frustum culling globally.
- Do not traverse the entire scene every animation frame for static setup.
- Avoid per-frame allocations; update only animated uniforms/transforms.
- Keep topology watertight where surfaces are intended to join. Shared boundaries must use identical sampled vertices.
- Use fixed random seed for reproducible layout.
- Keep existing planting, rewards, counters, persistence, audio, and HUD untouched.

## Validation gates
### Geometry
- No holes, cracks, floating props, z-fighting, or accidental intersections.
- River banks, water surface, waterfall and edge outlet read as one continuous watercourse.
- All meshes have valid bounds and normals.
- Camera orbit/zoom does not make required terrain disappear.

### Automated geometry regression tests
- The island terrain and cliff share identical shoreline vertex samples.
- Each river-bank vertex is sampled against the same deformed concentric terrain height field.
- The river outlet is projected onto the actual wobbled shoreline, not an approximate ellipse.
- The waterfall's upper edge reuses the final river-bank vertices and its sheet follows the final flow tangent.
- Generated terrain, cliff, river and waterfall positions and bounds are finite and valid.

### Rendering
- Test original materials on Android, not just a diagnostic flat material.
- Check shader compile/link logs, texture/material state and depth behaviour on device.
- Web preview is useful but is not Android acceptance.

### Performance
- Measure actual frame time/FPS, memory and draw calls on CPH2637.
- Profile at home view, close-up vegetation, river/waterfall and full camera orbit.
- Target stable 60 FPS where device capability permits; report measured median and 1% low rather than estimates.
- Compare prototype against production using the same device and camera framing.

## Deliverables
- Isolated prototype builder and preview entry point.
- Automated geometry/layout tests where practical.
- Screenshot/video from localhost and the physical CPH2637.
- Build command, APK version/code, APK SHA-256, analyze/test results, and measured performance.
- A clear go/no-go recommendation before any production integration.

## Explicitly out of scope
- No merge to main.
- No release publication.
- No replacement of the current Jannati3DScreen.
- No edits to rewards, storage, user counters, audio, or unrelated UI.


## Current prototype entry point
- The home screen quick selector includes **«الجنة الجديدة»**.
- It opens `Jannati3DScreen(prototypeMode: true)` as a separate route.
- Prototype mode skips production garden loading and does not read, expire, or write saved 3D garden entries.
- It uses the same Flutter GL / three_dart rendering path as the production scene, so Android rendering can be compared on-device.
- Prototype contents currently include continuous terrain, a perimeter cliff, a procedural river and waterfall sheet, a terrain-conforming path, and deterministic low-poly trees and rocks.
- The preview HUD provides back navigation and camera reset. One-finger pan and two-finger orbit/pinch are inherited from the existing scene controls.

## Immediate verification
Run on the project checkout:
```powershell
flutter analyze
flutter test
flutter run -d RWIFDAGUZDL7WWEI
```
Then verify the new button opens the preview, the production «جنتي» tab remains unchanged, and no production garden data changes after entering and leaving the prototype. Capture Android screenshots and measure frame pacing before expanding vegetation density or adding more geometry.


---

## Approved art direction — island and world composition

The prototype direction is **balanced fantasy**: magical but restrained, with nature as the primary visual language and architecture used only as supporting landmarks. The world is an archipelago of floating islands around one readable main island. Small open pavilions, gardens and modest landmarks are preferred over monumental palaces.

Three visual rules govern every addition:
1. Nature leads; architecture supports.
2. Every element must feel grounded and connected. Water must have a source, course and outlet; props must conform to terrain.
3. The scene must remain legible from the wide camera while rewarding close inspection.

### Main island visual specification

The main island is the first acceptance target and must be approved before the surrounding archipelago is populated.

- **Silhouette:** an irregular, softly rounded organic plateau, not a regular disc or pointed cone.
- **Top surface:** pale creamy meadow with a restrained warm-yellow edge tint; subtle rolling terrain, no high-frequency noisy bumps.
- **Underside:** visible warm beige/sand rock skirt with layered, irregular silhouette and soft lighting variation.
- **River:** a light cyan/turquoise winding ribbon integrated into terrain height, with a visible continuous outlet.
- **Path and bridge:** a light sandy diagonal path crossing the river over one low, simple bridge in the path material family.
- **Trees:** approximately eleven small conifers with varied scale and green crown tones; preserve open sightlines through the island centre.
- **Rocks:** small, sparse, pale grey/off-white stones; avoid clutter.
- **Lighting:** warm golden key light and soft shadows. Keep prototype materials independent of the production day/night palette.

The current geometry baseline remains radiusX 92, radiusZ 72, cliff depth 9, 96 perimeter segments and 36 terrain rings. Do not enlarge the main island merely to fit more props.

### Reference-to-implementation design matrix

| Reference | Transferable design principle | Prototype implementation | Acceptance evidence |
|---|---|---|---|
| Pocket World Terrarium | A self-contained miniature world with a coherent floating silhouette | Main island silhouette, connected terrain/cliff and restrained dressing | Shared shoreline vertices; no visible terrain/cliff seam; wide-view readability |
| GeminIsland | Distinct natural regions and recognizable landforms | Later archipelago and biome composition; islands vary in scale, height and silhouette | No duplicated island silhouettes; stable deterministic placement; clear region identity |
| Clockwork Sanctum | Deliberate landmark hierarchy and warm directional lighting | Small pavilions/landmarks and warm key-light pass, after terrain approval | Landmarks remain secondary to nature; no oversized palace dominates the frame |
| Courier Field | Legible paths, bridges and connected watercourses | Diagonal sandy path, low bridge, river banks and waterfall outlet | Path crosses the river at the bridge; water banks conform to terrain; waterfall starts at final river edge |
| Alpine Peak | Layered relief, cliffs, streams and waterfalls | Main cliff, northern highlands and later secondary cascades | Continuous cliff profile; no detached waterfall sheets; finite bounds and normals |
| Pelican Campus Quest | Readable exploration spaces and navigable landmarks | Later region layout and camera composition only within the prototype | Wide/medium/close views retain landmarks and readable routes without modifying production camera logic |

These are design principles, not permission to copy source code or assets. Review each reference project's license before any asset reuse.

### Region layout — directional, not coordinate-locked

- **North:** raised green ridges, pale rock outcrops and the main waterfall source.
- **East:** denser conifer woodland, with varied tree silhouettes and clear traversal gaps.
- **West:** quiet pools, garden clearings and sparse flowers.
- **Centre:** open meadow, the principal landmark and connected paths.
- **South:** welcoming entry path and the main approach.
- **Island rim:** layered cliffs, occasional hanging roots/plants and selected waterfall outlets.

The river is a terrain feature, not a decorative line. Its source, bank heights, outlet and waterfall must form one visually continuous watercourse.

### Floating archipelago specification

The archipelago is a later stage, not a reason to delay main-island approval:
- Two nearby islands should establish scale and depth.
- Three to five medium islands may define the middle distance.
- Small distant islands and atmospheric layers complete the horizon.
- Nearby islands begin around 18–30% of the main island's footprint; medium islands around 10–18%; distant islands around 4–10%. These are initial design ranges, not fixed geometry.
- Nearby island elevations begin around 25–45 world units above the main rim reference, then are tuned against the actual camera framing.
- Vary silhouette, orientation, elevation and dressing. Not every island gets a waterfall, bridge or tree cluster; keep some air gaps and do not connect every island with bridges.

### Palette intent

| Use | Reference colour |
|---|---|
| Meadow base | `#4F9854` |
| Forest canopy | `#245A3D` |
| Lit foliage | `#75A957` |
| Cliff / warm rock | `#98734F` |
| River / waterfall | `#27B9CC` / `#62D8DE` |
| Mist | `#B9DCCF` |
| Golden light | `#F2D49A` |
| Flower accent | `#D8C3E8` |

These are prototype art-direction references. Tune them from actual screenshots; do not treat them as production theme changes.

## Updated implementation sequence

1. **Main island foundation:** organic terrain and cliff, pale meadow and warm rock materials, eleven conifers, sparse pale rocks, diagonal path and low bridge.
2. **Watercourse completion:** terrain-conforming river, bank validation, bridge crossing, outlet and connected waterfall; add secondary pools/streams only after the primary course reads correctly.
3. **Archipelago blockout:** nearby, middle-distance and distant islands with distinct silhouettes and deterministic placement.
4. **Regional dressing:** northern highlands, eastern woodland, western gardens and southern entry.
5. **Small architecture and landmarks:** open pavilions, natural bridges and modest focal markers.
6. **Sky and lighting:** atmospheric depth, restrained clouds, warm light and soft shadows.
7. **Performance and device acceptance:** web visual review, then Android on CPH2637; measure frame time, FPS, memory and draw calls.
8. **Progression integration review:** visual mapping to the existing evolution source only; no parallel growth/reward system.

### New regression gates

- The main island contains eleven named conifer groups in the current layout.
- The bridge mesh is present at the path/river crossing and remains a low, static mesh.
- The meadow, river, waterfall, path and cliff materials stay within the approved palette family.
- The watercourse retains the existing geometry invariants: bank vertices sampled against terrain, outlet on the actual shoreline, waterfall upper edge shared with the final river cross-section, and finite geometry bounds.
- The archipelago must use a fixed seed and separate low-detail geometry for distant islands; it must not be added before the main-island visual gate passes.
- No acceptance claim is made from CI alone: a browser screenshot and an Android device capture are required for visual approval.

## Current implementation status

- Main terrain, cliff, river ribbon, waterfall sheet, path and low-poly dressing already exist in the isolated prototype.
- The current implementation pass updates the meadow, water, path and rock material family; reduces the main-island conifer layout to eleven; and adds a low sandy bridge at the path/river crossing.
- Geometry tests cover shoreline continuity, river bank heights, outlet projection, waterfall attachment, bridge placement and conifer count.
- The archipelago and region dressing remain the next implementation block after the main-island screenshot is reviewed.


## Island polish pass — 2026-12-09

The prototype's first visual polish pass restores a warm, verdant identity while
keeping the approved island geometry and deterministic layout unchanged.

- Meadow material: deeper natural green (`#4F9854`) with reduced emissive lift.
- Prototype lighting: ambient intensity reduced from 1.05 to 0.72, warm key
  reduced from 1.45 to 1.05, and cool fill reduced from 0.55 to 0.22.
- Main river and waterfall: deeper turquoise/cyan values with restrained
  emissive contribution and specular response.
- Path and bridge: warmer, darker sand values to restore a readable crossing.
- Cliff and rocks: warmer, darker earth/stone values to separate the island
  underside and scattered stones from the meadow.
- Tree count, tree positions, terrain dimensions, river topology, waterfall
  attachment, path topology and bridge placement are unchanged.

The pass remains pending visual acceptance. CI success is not a substitute for
reviewing a browser capture; the current execution environment does not provide
a local Flutter runtime or browser screenshot capability.

## Watercourse hardening pass — 2026-12-09

The next execution block is focused on closing the primary watercourse gate
before adding secondary pools or the floating archipelago.

- Added a section-by-section river-width guard: all 73 cross-sections must stay
  within a controlled width band, including the shoreline-clipped outlet.
- Added index-count and index-range checks for the complete river ribbon.
- Added a non-degenerate triangle-area check so a collapsed/folded water strip
  cannot pass merely because its vertices and bounds are finite.
- Existing checks continue to verify terrain-conforming banks, true shoreline
  outlet placement, and the waterfall's shared upper edge and downstream drift.

This is a geometry-regression hardening pass; it intentionally does not change
river placement, materials, waterfall dimensions, the bridge, or production
scene code. Secondary pools and additional cascades remain gated on visual
review of the primary river and waterfall. CI must pass, followed by browser
and CPH2637 captures; no visual acceptance is inferred from automated tests.

