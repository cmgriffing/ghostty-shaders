## ADDED Requirements

### Requirement: Selectable background shaders

Each of the seven effects SHALL load independently through Ghostty’s custom shader option, respond to the terminal caret and preserve readable terminal content and input alpha.

#### Scenario: Foreground content over an effect

- **WHEN** the user types through the artwork, selects text and moves the caret across it
- **THEN** glyphs, selection and caret remain legible and the terminal retains its configured transparency

#### Scenario: Gallery discovery

- **WHEN** the user browses the README gallery
- **THEN** each of the seven shader filenames has a corresponding preview showing how that effect responds to caret movement

### Requirement: Independent gaze

Both eye shaders SHALL render a large pair centered as a group behind the text. Each pupil SHALL aim from its own eye center toward the current caret, remain inside its eye, and respond on the first frame showing the new position.

#### Scenario: Line wrap and convergence

- **WHEN** typing wraps from the right edge to the left and the user then moves the caret into the gap between the eyes
- **THEN** both pupils turn left on the wrap and point inward toward the caret in the gap

#### Scenario: Caret at one eye center

- **WHEN** the caret reaches the center of one eye
- **THEN** that pupil sits at its center and the other pupil continues to point toward it

#### Scenario: Resize and blink

- **WHEN** the pane becomes a narrow split and the stationary caret blinks
- **THEN** the eyes fit as a centered pair, retain their proportions and hold their gaze through the blink

### Requirement: Watchful Eyes

Watchful Eyes SHALL depict friendly, tall, close-set ovals with soft outlines, muted theme coloring, and highlighted round pupils.

#### Scenario: Gaze across a full pane

- **WHEN** the user moves the caret from one upper corner to the other
- **THEN** the oval outlines stay fixed and the highlighted pupils visibly turn toward the new corner

### Requirement: Night Watch

Night Watch SHALL be a separate shader with wider-set, half-lidded eyes, thin lower-lid crescents, dark pupils and dim amber irises. The lids SHALL remain still.

#### Scenario: A small movement near the eyes

- **WHEN** the user moves the caret one column through the space between the eyes and pauses
- **THEN** the gaze follows within its travel limits, the amber irises remain visible, and the eyes hold still during the pause

### Requirement: Iron Filings

Iron Filings SHALL draw a faint field of short strokes whose orientations respond to the caret.

#### Scenario: Crossing the field

- **WHEN** the caret moves across a group of strokes
- **THEN** nearby strokes turn around the caret while distant strokes change less

### Requirement: Pond Skater

Pond Skater SHALL produce a single expanding, fading ripple at the landing position of a long move. Ordinary one-cell typing SHALL produce at most a faint disturbance.

#### Scenario: Jump and pause

- **WHEN** the caret jumps across the pane and stays there with shader animation enabled
- **THEN** one ring expands from the destination, disappears, and leaves the water still

### Requirement: Reading Lamp

Reading Lamp SHALL softly illuminate the active row with a warm pool brightest near the caret.

#### Scenario: Changing lines

- **WHEN** the caret moves down one row
- **THEN** the brightest point follows it and the light extends farther along the new row than across adjacent rows

### Requirement: Binary Star

Binary Star SHALL connect two dim stars on opposite sides of the pane to the caret with fine lines.

#### Scenario: Editing under the constellation

- **WHEN** the user moves the caret diagonally across the pane
- **THEN** the stars stay anchored and the two lines meet at the new caret position

### Requirement: Comet Tail

Comet Tail SHALL draw a fading stroke between the previous and current caret positions, with a length corresponding to the move.

#### Scenario: Single step followed by a jump

- **WHEN** the user presses an arrow key once, jumps across the pane and pauses with shader animation enabled
- **THEN** the short tick gives way to a longer stroke connecting the endpoints of the jump, and the stroke fades away
