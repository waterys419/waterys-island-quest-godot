# Timed-button artwork

22 original imagegen designs; 39 transparent export PNGs. All files stay outside the game for Bossy to integrate. Generic glyphs, no manufacturer logos. Style: chunky pixel art, navy/cobalt faces, icy pale-blue borders, coloured glyphs; sampled visually against the existing art_v2 character artwork and UI palette.

## Buttons

Each stem below has `_64.png` (64×64) and `_128.png` (128×128). Colours are the requested palette targets; generated shading varies around them. Every family has four distinct accent colours. Physical positions refer to the right-hand face-button diamond.

| File stem | Family / glyph / position | Accent |
| --- | --- | --- |
| `ps_cross` | PlayStation-style cross / south | Cyan `#78c9ff` |
| `ps_circle` | PlayStation-style circle / east | Coral `#ff8a8a` |
| `ps_square` | PlayStation-style square / west | Lavender `#d4a2f5` |
| `ps_triangle` | PlayStation-style triangle / north | Mint `#78e38a` |
| `xbox_a` | Xbox-style A / south | Mint |
| `xbox_b` | Xbox-style B / east | Coral |
| `xbox_x` | Xbox-style X / west | Cyan |
| `xbox_y` | Xbox-style Y / north | Gold `#f5d451` |
| `nintendo_south_b` | Nintendo-style B / south | Gold |
| `nintendo_east_a` | Nintendo-style A / east | Coral |
| `nintendo_west_y` | Nintendo-style Y / west | Mint |
| `nintendo_north_x` | Nintendo-style X / north | Cyan |
| `keyboard_z` | Keyboard Z | Cyan |
| `keyboard_x` | Keyboard X | Mint |
| `keyboard_c` | Keyboard C | Gold |
| `keyboard_v` | Keyboard V | Coral |

Nintendo colours are a custom position palette, not a claim about every controller model. Resolve the active binding/device before choosing art; do not substitute Xbox A for Nintendo's south button. Shapes/letters supplement colour.

## Rings and feedback

| File | Size | Appearance |
| --- | --- | --- |
| `ring_outer_192.png` | 192×192 | Chunky cyan luminous outline; scale inward for timing |
| `ring_target_192.png` | 192×192 | Thin gold target outline |
| `flash_miss_192.png` | 192×192 | Muted grey-blue puff/wobble halo (`#a5adc0` target) |
| `flash_good_192.png` | 192×192 | Mint star sparkles |
| `flash_perfect_192.png` | 192×192 | Gold rays and cream sparkles |
| `flash_crit_192.png` | 192×192 | Stronger gold/white/orange burst with cyan accents |
| `flash_crit_256.png` | 256×256 | Larger crit export |

These are static layers, not animation strips. Animate scale/fade in the game. Anchor each canvas at its centre; maintain aspect ratio. Rings have transparent centres. Keep the glyph visible above the flashes. The ordinary prompt needs only target ring + shrinking ring + glyph; no labels or outcome words are baked into any sprite. Use nearest-neighbour filtering for crisp pixels. Calibrate ring **visible stroke radii**, not PNG edges, against the existing timing logic; the files contain padding and glow. No timing or gameplay changes were made here.

## Preview and provenance

`preview.png` is 960×800 on a darkened copy of the existing grove battle background. Left rows: PlayStation, Xbox, Nintendo, keyboard; each row follows the table order. Right: approach / overlap / perfect compositions. Effects row: outer, target, Miss, Good, Perfect, Crit. Bottom: all sixteen glyphs reduced to 32×32. Preview is a contact sheet, not an in-game screenshot.

`sources/` retains all 22 full-size generated originals. `generation-manifest.json` records exact prompts and source paths; built-in imagegen was used, not the API fallback. `asset-manifest.json` records all 39 exports, dimensions, alpha extrema and SHA256 hashes. `package-assets.cjs` performs only mechanical trimming, nearest-neighbour sizing and contact-sheet assembly; it does not draw replacement artwork. Trim bounds use alpha >16 to discard faint outer noise; originals preserve full generated alpha. Packaging used Sharp installed separately in `/tmp/picky-qte-packaging`; that temporary dependency is not needed to integrate PNGs.

Checked: all exports decode, contain genuine transparent pixels and visible artwork; ring centres and canvas corners are transparent; preview inspected including small-size strip. In-game animation, input mapping and final-size testing remain for integration. No game folder or Windows test folder was edited.
