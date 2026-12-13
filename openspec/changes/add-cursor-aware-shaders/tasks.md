## 1. Watchful Eyes

- [x] 1.1 Create `watchful-eyes.glsl` with centered, aspect-correct ovals, muted outlines, and round highlighted pupils. Blend the artwork into the background and preserve input alpha.
- [x] 1.2 Aim each pupil independently at the caret center, bound its travel and handle zero distance, startup and cursor blinks.
- [x] 1.3 Load the shader in Ghostty and check all four corners, a line wrap, convergence in the gap, one eye center, and a narrow split.

## 2. Night Watch

- [x] 2.1 Create standalone `night-watch.glsl` with the same gaze behavior, wider spacing, fixed half-lids, lower-lid crescents and dim amber irises.
- [x] 2.2 Verify that a small caret move changes the gaze, steep angles remain visible and the lids hold still during a pause.

## 3. Companion shaders

- [x] 3.1 Create `iron-filings.glsl` and verify that nearby anchored strokes turn as the caret passes.
- [x] 3.2 Create `pond-skater.glsl` and compare typing with a long jump. Check that one destination ring expands and fades after the jump.
- [x] 3.3 Create `reading-lamp.glsl` and verify horizontal falloff and tracking across a row change.
- [x] 3.4 Create `binary-star.glsl` and verify that both anchored stars connect to the caret as it crosses the pane.
- [x] 3.5 Create `comet-tail.glsl` and check a one-cell tick, a long jump, and a complete fade at rest.

## 4. Gallery and final checks

- [x] 4.1 Load each shader independently and check text, selections and the caret against the artwork on light, dark and transparent backgrounds.
- [x] 4.2 Record seven matching GIFs under `shader_previews/` with caret motion visible during capture. Show the wrap and inward gaze in the eye previews and a jump followed by a pause for each transient effect.
- [x] 4.3 Add the seven filenames and previews to the README gallery and verify that each image link resolves.
