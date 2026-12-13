## Context

Each shader in this collection is a standalone file loaded by path. Ghostty supplies a rendered terminal texture, the current and previous caret rectangles, and the timestamp of the last cursor change. The texture already contains the glyphs, selections and caret. [Ghostty custom shader reference](https://ghostty.org/docs/config/reference#custom-shader)

## Goals and scope

Ship Watchful Eyes first and reuse its gaze geometry for Night Watch. Ship the five companions as independent choices. Keep every shader usable by copying one file. Mouse tracking, a shader loader and persistent motion history are outside this change.

## Decisions

**Coordinate space.** Work in pane pixels for distances and directions. Convert the reported corner and size into the caret rectangle’s center, accounting for the vertical axis of the active shader coordinate system. Verify the mapping at all four corners. A valid position remains a target through the invisible phase of a cursor blink. Before valid cursor geometry arrives, use a neutral gaze and suppress position-dependent companion effects.

**Eye geometry.** Place the pair symmetrically around the pane midpoint. Start with a combined width of roughly half the pane, then cap the scale by available height. For each eye, measure the vector from its own center to the target. Use that displacement directly for a nearby target and shorten it along the same ray at the limit of pupil travel. Constrain the whole pupil inside the eye. Zero displacement yields a centered pupil. This keeps nearby motion continuous and makes a line wrap change the gaze on the next frame.

**Eye treatment.** Give Watchful Eyes tall, close-set ovals, a soft theme tint and a small pupil highlight. For Night Watch, widen the gap, lower the fixed upper lids and draw a thin lower-lid crescent. Tune the vertical pupil travel so the dim amber iris still shows gaze direction at steep angles. Both designs can render from caret position alone.

**Background compositing.** Sample `iChannel0` at the original pixel. Use distance from the configured background color to limit where the low-contrast artwork blends in. Protect the actual caret rectangle and preserve input alpha. This is an approximation because the terminal texture combines foreground and background. Inspect dim and antialiased text, colored selections and transparent themes before settling the blend strength.

**Companion geometry.** Give each Iron Filings stroke a fixed center and let its direction bend around the caret with influence falling off over distance. Stretch Reading Lamp’s warm falloff horizontally along the row. Anchor Binary Star’s two dim stars on opposite sides of the pane and draw a fine segment from each star to the caret.

**Motion events.** For Pond Skater and Comet Tail, derive displacement from the two valid cursor positions and age from `iTime - iTimeCursorChange`. Check that the caret moved before drawing a transient, since color changes also update the timestamp. Scale the ripple strength by travel distance, with at most a faint disturbance for typing. Draw the comet as a fading segment from origin to destination. Only the latest movement needs to be represented. Smooth fading between terminal updates uses Ghostty’s animation loop. [Ghostty animation settings](https://ghostty.org/docs/config/reference#custom-shader-animation)

## Risks and verification

A reversed vertical axis can still look plausible during horizontal typing. Jump directly between the top-left and bottom-right corners. A saturated gaze can conceal one-cell movement, so also move the caret through the space between the eyes. Watch the pupils through a blink in each position.

The gallery script records after it issues its sample command and regenerates the entire gallery. Capture these seven previews with caret movement during recording in an isolated terminal. For the transient effects, show both the jump and the fade.
