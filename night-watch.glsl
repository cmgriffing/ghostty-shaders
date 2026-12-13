// Night Watch — amber eyes peer through still, hooded lids.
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

// Compress long gaze vectors along their original ray. The travel ellipse
// leaves room for the entire iris, even at diagonal extremes.
vec2 gaze(vec2 eye, vec2 travel) {
    if (!hasCaret(iCurrentCursor)) return vec2(0.0);
    vec2 delta = caretCenter(iCurrentCursor) - eye;
    vec2 scaled = delta / travel;
    return delta * inversesqrt(1.0 + dot(scaled, scaled));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 terminal = texture(iChannel0, fragCoord / iResolution.xy);
    float scale = min(0.117 * iResolution.x, 0.32 * iResolution.y);
    vec2 middle = iResolution.xy * 0.5;
    float side = fragCoord.x < middle.x ? -1.0 : 1.0;
    vec2 eye = middle + vec2(side * 1.35 * scale, 0.0);
    vec2 p = (fragCoord - eye) / scale;
    float aa = 1.0 / scale;

    // Fixed lid arcs narrow the aperture towards each corner. The fine
    // crescent outside each lid reads upright in either renderer orientation.
    float arch = max(0.0, 1.0 - p.x * p.x);
    float opening = 0.33 * arch;
    float edge = abs(p.y) - opening;
    float span = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, abs(p.x));
    float aperture = span * (1.0 - smoothstep(-aa, aa, edge));
    float crease = span * arch * (1.0 - smoothstep(0.012, 0.012 + aa,
                                                   abs(edge - 0.10 * arch)));

    vec2 pupil = p - gaze(eye, scale * vec2(0.67, 0.145)) / scale;
    float iris = 1.0 - smoothstep(0.145 - aa, 0.145 + aa, length(pupil));
    float core = 1.0 - smoothstep(0.092 - aa, 0.092 + aa, length(pupil));

    vec3 lid = mix(iBackgroundColor, iForegroundColor, 0.22);
    vec3 art = mix(iBackgroundColor, iForegroundColor, 0.15);
    art = mix(art, vec3(0.62, 0.43, 0.22), 0.88 * iris);
    art = mix(art, vec3(0.045, 0.035, 0.035), core);
    vec3 tint = mix(lid, art, aperture);
    fragColor = vec4(blendBackground(terminal, fragCoord, tint, max(crease, aperture)), terminal.a);
}
