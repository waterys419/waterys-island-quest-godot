shader_type canvas_item;
uniform vec2 map_size;
uniform float water_time = 0.0;
float swell(vec2 p, float t) {
 return sin(p.x * .11 + sin(p.y * .07 + t * .22) * 2.0 + t * .37)
      * sin(p.y * .14 - p.x * .035 - t * .28);
}
void fragment() {
 // Interpolate depth only; retain the exact nearest-sampled shoreline alpha.
 vec4 mask = texture(TEXTURE, UV);
 vec2 texel = 1.0 / map_size;
 vec2 cell = UV * map_size - .5;
 vec2 base = (floor(cell) + .5) * texel;
 vec2 f = fract(cell);
 float d0 = mix(texture(TEXTURE, base).r, texture(TEXTURE, base + vec2(texel.x,0.)).r, f.x);
 float d1 = mix(texture(TEXTURE, base + vec2(0.,texel.y)).r, texture(TEXTURE, base + texel).r, f.x);
 mask.r = mix(d0, d1, f.y);
 // Continuous world coordinates: subpixel ripples instead of 2px stepping.
 vec2 p = UV * map_size;
 float t = water_time;
 float depth = mask.r * 32.0;
 float w = swell(p, t);
 float fine = swell(p * 1.9 + vec2(21., 8.), -t * .7);
 vec3 deep = vec3(.025,.105,.16);
 vec3 shallow = vec3(.13,.38,.39);
 vec3 col = mix(shallow, deep, smoothstep(0., 26., depth));
 col += vec3(.025,.055,.055) * w;
 // Broken, curved caustics and broad reflected light, not independent tile lines.
 float caustic = pow(max(0., 1.0 - abs(w + fine * .28)), 18.);
 col += vec3(.11,.24,.19) * caustic * (.18 + .55 * exp(-depth * .06));
 float light = exp(-pow((p.x - 125. - sin(p.y * .035 + t * .35) * 10.) / 48., 2.));
 col += vec3(.10,.17,.16) * light * (.55 + .45 * w);
 // The depth field follows every bank and bridge; reflected rim slowly breathes.
 float rim = exp(-depth * .75) * (.65 + .18 * sin(p.x * .18 + p.y * .13 - t * .8));
 col = mix(col, vec3(.36,.64,.60), rim * .55);
 col *= .80 + .20 * smoothstep(0., 1.4, depth);
 COLOR = vec4(col, mask.a);
}
