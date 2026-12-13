## Why

A pair of eyes following the typing caret can give the terminal a character of its own. The same cursor data can also help someone find their place after a line wrap or editor jump.

## What Changes

- Start with **Watchful Eyes**, two large, friendly oval eyes centered behind the text. Each pupil follows the caret independently.
- Add **Night Watch** as a separate choice. Wide, half-lidded eyes hold still while dark pupils with dim amber irises track the caret.
- Add five companion shaders. **Iron Filings** bends a field of strokes around the caret. **Pond Skater** ripples at a jump destination. **Reading Lamp** lights the active row. **Binary Star** connects two stars to the caret. **Comet Tail** traces the latest move and fades.
- Give each effect its own selectable file and a gallery preview showing real caret movement.

## Capabilities

### New Capabilities

- `cursor-aware-shaders` covers caret tracking, the appearance and behavior of all seven backgrounds, and their gallery entries.

### Modified Capabilities

## Impact

The collection gains seven root-level GLSL files, matching GIFs in `shader_previews/`, and entries in `README.md`. Users select a shader through Ghostty’s existing `custom-shader` option. The designs use the terminal texture and Ghostty shader uniforms. [Ghostty custom shader reference](https://ghostty.org/docs/config/reference#custom-shader)
