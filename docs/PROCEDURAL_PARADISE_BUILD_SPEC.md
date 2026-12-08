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
