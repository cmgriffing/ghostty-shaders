// Reading Lamp — A jointed brass reading lamp swivels its green shade toward the caret and casts a warm beam across the active row.
// Ghostty reports the -X, +Y corner and positive dimensions in pane pixels.
vec2 caretCenter(vec4 rect) {
    return rect.xy + 0.5 * vec2(rect.z, -rect.w);
}

bool hasCaret(vec4 rect) {
    return all(greaterThan(rect.zw, vec2(0.0)));
}

// Ghostty themes use sRGB. The sampled texture can be linear or native,
// depending on the renderer and blending mode.
vec3 toLinear(vec3 srgb) {
    return mix(srgb / 12.92, pow((srgb + 0.055) / 1.055, vec3(2.4)),
               step(vec3(0.04045), srgb));
}

vec3 blendBackground(vec4 terminal, vec2 pixel, vec3 tint, float opacity) {
    if (all(lessThan(abs(pixel - caretCenter(iCurrentCursor)), 0.5 * iCurrentCursor.zw)))
        return terminal.rgb;
    vec3 sampleRGB = terminal.rgb / max(terminal.a, 0.001);
    float nativeError = distance(sampleRGB, iBackgroundColor);
    float linearError = distance(sampleRGB, toLinear(iBackgroundColor));
    bool linear = linearError <= nativeError;
    float error = linear ? linearError : nativeError;
    float mask = 1.0 - smoothstep(0.001, 0.025, error);
    vec3 paint = linear ? toLinear(tint) : tint;
    return mix(terminal.rgb, paint * terminal.a, opacity * mask);
}

float rod(vec2 p, vec2 a, vec2 b) {
    vec2 v = b - a;
    return length(p - a - clamp(dot(p - a, v) / max(dot(v, v), 0.00001), 0.0, 1.0) * v);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 terminal = texture(iChannel0, fragCoord / iResolution.xy);
    fragColor = terminal;
    if (!hasCaret(iCurrentCursor)) return;
    float unit = min(iResolution.x, iResolution.y);
    float aa = 1.0 / unit;
    vec2 pane = iResolution.xy / unit;
    vec2 p = fragCoord / unit;
    vec2 target = caretCenter(iCurrentCursor) / unit;
    vec2 base = vec2(0.045, 0.52 * pane.y);
    vec2 elbow = vec2(0.105 + 0.055 * target.x / pane.x, 0.76 * pane.y);
    vec2 hinge = elbow + vec2(0.16 + 0.09 * target.x / pane.x, -0.06 + 0.13 * (target.y / pane.y - 0.5));
    vec2 aim = target - hinge;
    float reach = max(length(aim), 0.001);
    vec2 axis = reach > 0.001 ? aim / reach : vec2(1.0, 0.0);
    vec2 normal = vec2(-axis.y, axis.x);
    vec2 lens = vec2(dot(p - hinge, axis), dot(p - hinge, normal));
    vec2 lightPos = p - target;

    float width = 0.052 + 0.15 * max(lens.x - 0.08, 0.0);
    float beam = (1.0 - smoothstep(0.68, 1.05, abs(lens.y) / width))
               * smoothstep(0.076, 0.087, lens.x) * (1.0 - smoothstep(reach, reach + 0.24, lens.x));
    float shaft = 0.75 + 0.25 * cos(13.0 * lens.y / width);
    float cell = max(iCurrentCursor.z, 0.48 * iCurrentCursor.w) / unit;
    vec2 spot = lightPos / vec2(min(18.0 * cell, 0.36 * pane.x), 1.6 * cell);
    float pool = exp(-dot(spot, spot));
    vec3 art = mix(iBackgroundColor, vec3(0.84, 0.56, 0.28), 0.23 * beam * shaft);
    art = mix(art, vec3(0.99, 0.73, 0.35), 0.70 * pool);

    // A wall bracket, paired brass linkages and three pinned joints.
    float bracket = max(abs(p.x - base.x * 0.50) - base.x * 0.50, abs(p.y - base.y) - 0.028);
    vec2 upper = normalize(hinge - elbow);
    vec2 rail = 0.008 * vec2(-upper.y, upper.x);
    float arms = min(rod(p, base, elbow), min(rod(p, elbow + rail, hinge + rail), rod(p, elbow - rail, hinge - rail)));
    art = mix(art, vec3(0.65, 0.43, 0.22), 1.0 - smoothstep(0.004, 0.004 + aa, min(arms, bracket)));
    float pin = min(length(p - base), min(length(p - hinge), length(p - elbow)));
    art = mix(art, vec3(0.29, 0.23, 0.15), 1.0 - smoothstep(0.016, 0.016 + aa, pin));
    art = mix(art, vec3(0.90, 0.72, 0.43), 1.0 - smoothstep(0.008, 0.008 + aa, pin));

    float flare = smoothstep(0.006, 0.077, lens.x);
    float edge = max(max(-lens.x, lens.x - 0.081), abs(lens.y) - mix(0.014, 0.057, flare));
    vec3 enamel = mix(vec3(0.06, 0.24, 0.21), vec3(0.30, 0.64, 0.51),
                      exp(-abs(lens.y + 0.012) * 60.0));
    art = mix(art, enamel, 1.0 - smoothstep(0.0, aa, edge));
    float bulb = length((lens - vec2(0.081, 0.0)) / vec2(0.012, 0.057));
    art = mix(art, vec3(0.94, 0.72, 0.37), 1.0 - smoothstep(0.91, 1.06, bulb));
    art = mix(art, vec3(1.0, 0.88, 0.62), 1.0 - smoothstep(0.18, 0.76, bulb));
    fragColor.rgb = blendBackground(terminal, fragCoord, art, 1.0);
}
