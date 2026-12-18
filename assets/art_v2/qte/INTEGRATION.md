# Runtime integration, Dec 13

Packaged with the supplied package-assets.cjs into this directory. All 39 export PNG hashes match the approved out/qte-art manifest. Original sources and packaging metadata are retained here; no artwork was redesigned.

scripts/qte_art.gd selects family/physical position using the existing input tracker. Keyboard sprites follow the current key label, not the slot number. Current defaults are Z/C/V/B (X is reserved by existing controls); Z/C/V use approved textures and B retains its drawn letter. An actual X binding uses keyboard_x. Unknown/rebound keys also retain truthful drawn labels. No binding change.

attack_timing_prompt.gd uses the selected glyph above grade flashes, with nearest-neighbour filtering. Normal and four-ring ultimate commands share the renderer. Outer/target ring visible stroke radii were measured as 71/72 pixels in their 192-pixel canvases; scaling aligns those strokes at the original impact time. Missing textures use drawn rings, glyphs and feedback. Real critical strikes alone show flash_crit; ultimates never crit.

The gold ultimate rim and four dots are drawn on top of the common art. Static flashes animate by fading. Sources, 128-pixel glyph exports and alternate critical size are retained alongside the runtime exports.
