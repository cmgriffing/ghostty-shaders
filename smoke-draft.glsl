// Smoke Draft — stratified, side-lit smoke displaced by the typing caret.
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

float nearbyInk(vec2 pixel, vec3 background) {
    vec2 uv = clamp(pixel, vec2(0.5), iResolution.xy - 0.5) / iResolution.xy;
    vec4 source = textureLod(iChannel0, uv, 0.0);
    return smoothstep(0.025, 0.16, distance(source.rgb, background * source.a));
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
    // Leave a soft margin of the original background around antialiased type.
    vec3 background = linear ? toLinear(iBackgroundColor) : iBackgroundColor;
    vec2 gap = vec2(1.6, 0.0);
    float ink = max(max(nearbyInk(pixel + gap, background), nearbyInk(pixel - gap, background)),
                    max(nearbyInk(pixel + gap.yx, background), nearbyInk(pixel - gap.yx, background)));
    mask *= 1.0 - 0.84 * ink;
    vec3 paint = linear ? toLinear(tint) : tint;
    return mix(terminal.rgb, paint * terminal.a, opacity * mask);
}

// Value and analytic gradient share the same eight lattice samples.
vec4 hash4(vec4 n) {
    n = fract(n * 0.1031);
    n *= n + 33.33;
    return fract(n * (n + n));
}

vec4 noiseGradient(vec3 p) {
    vec3 cell = floor(p), f = fract(p);
    vec3 u = f * f * (3.0 - 2.0 * f);
    vec3 du = 6.0 * f * (1.0 - f);
    float id = dot(cell, vec3(1.0, 41.0, 173.0));
    vec4 a = hash4(id + vec4(0.0, 1.0, 41.0, 42.0));
    vec4 b = hash4(id + vec4(173.0, 174.0, 214.0, 215.0));
    vec4 plane = mix(a, b, u.z);
    vec2 rows = mix(plane.xz, plane.yw, u.x);
    vec4 dz = b - a;
    return vec4(mix(rows.x, rows.y, u.y),
                du.x * mix(plane.y - plane.x, plane.w - plane.z, u.y),
                du.y * (rows.y - rows.x),
                du.z * mix(mix(dz.x, dz.y, u.x), mix(dz.z, dz.w, u.x), u.y));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 terminal = texture(iChannel0, fragCoord / iResolution.xy);
    fragColor = terminal;
    float unit = min(iResolution.x, iResolution.y);
    vec2 p = (fragCoord - 0.5 * iResolution.xy) / unit;
    vec2 target = caretCenter(iCurrentCursor);
    vec2 current = (target - 0.5 * iResolution.xy) / unit;
    vec2 previous = hasCaret(iPreviousCursor)
        ? (caretCenter(iPreviousCursor) - 0.5 * iResolution.xy) / unit : current;
    vec2 move = current - previous;
    float along = clamp(dot(p - previous, move) / max(dot(move, move), 0.000001), 0.0, 1.0);
    float age = max(0.0, iTime - iTimeCursorChange);
    float radius = clamp(3.0 * max(iCurrentCursor.w, iCurrentCursor.z) / unit, 0.105, 0.185);
    float cursorWeight = hasCaret(iCurrentCursor) ? 1.0 : 0.0;
    float wake = cursorWeight * exp(-1.55 * age) * smoothstep(0.0, 0.015, length(move));
    vec2 trail = p - mix(previous, current, along);
    vec2 delta = p - current;
    float lightTheme = smoothstep(0.32, 0.76, dot(iBackgroundColor, vec3(0.21, 0.72, 0.07)));
    vec3 shadow = mix(vec3(0.073, 0.098, 0.135), vec3(0.18, 0.20, 0.23), lightTheme);
    vec3 lit = mix(vec3(0.77, 0.83, 0.85), vec3(0.54, 0.55, 0.54), lightTheme);
    float transmission = 1.0;
    vec3 scattered = vec3(0.0);
    // Sample a shallow volume front to back. Different depth slices see
    // different eddies and different edges of the same column of cleared air.
    for (int layer = 0; layer < 10; ++layer) {
        float z = (float(layer) + 0.5) / 10.0;
        vec2 flow = p + vec2(0.049 * z, -0.029 * z);
        vec3 advected = vec3(flow * vec2(2.25, 2.85) - vec2(0.10, 0.14) * iTime, 1.44 * z + iTime * 0.055);
        vec4 eddy = noiseGradient(advected * 0.81 + vec3(9.7, 3.8, 1.1));
        vec2 curl = vec2(eddy.z, -eddy.y);
        float boundary = radius * (0.88 + 0.20 * z + 0.23 * (eddy.x - 0.5));
        float d = length(delta) / boundary;
        float w = length(trail) / (boundary * (0.65 + 0.25 * along));
        float clearAir = max(cursorWeight * (1.0 - smoothstep(0.37, 1.24, d)),
                             wake * (1.0 - smoothstep(0.18, 1.25, w)));
        float rim = exp(-7.0 * (d - 1.16) * (d - 1.16)) * cursorWeight;
        vec2 push = rim * (delta + 0.42 * vec2(-delta.y, delta.x))
                  + wake * exp(-w * w) * (0.58 * trail + 0.06 * curl);
        // Advect a sheet of vapor through two scales of vortices. Preserve
        // the fine folds at a given depth before accumulating the next one.
        vec3 q = advected + vec3(0.39 * curl - 1.35 * push, 0.24 * eddy.x);
        vec4 billow = noiseGradient(1.68*q);
        vec3 fold = vec3(billow.z, -billow.y, billow.x);
        vec4 roll = noiseGradient(3.22*q + 0.63*fold + vec3(4.2,1.7,9.3));
        vec3 filamentFlow = 0.74*fold + 0.35*vec3(roll.z,-roll.y,roll.x);
        vec4 detail = noiseGradient(7.65*q + filamentFlow + vec3(2.0,8.2,3.4));
        float silk = noiseGradient(17.0*q + 2.25*filamentFlow).x;
        float density = dot(vec4(billow.x,roll.x,detail.x,silk),vec4(0.46,0.30,0.17,0.07));
        float sheet = density + 0.085*sin(4.8*q.y + 3.6*eddy.x + 1.5*roll.x);
        float filament = exp(-29.0*abs(sheet-0.50));
        float coarse = smoothstep(0.29,0.70,eddy.x + 0.19*sin(2.9*q.y-1.35*q.x));
        float mass = (0.055 + 1.42*smoothstep(0.39,0.73,sheet) + 0.44*filament)
                   * (0.13 + 0.87*coarse) * (1.0-clearAir) * (1.0+0.24*rim);
        vec3 gradient = 0.56*billow.yzw + 0.47*roll.yzw + 0.39*detail.yzw;
        float sideLight = clamp(0.48 + 0.72*dot(gradient,vec3(-0.63,0.57,0.53)),0.0,1.0);
        float lighting = clamp(0.19 + 0.72*sideLight + 0.34*filament - 0.15*coarse,0.01,1.0);
        float opacity = 1.0-exp(-0.33*mass);
        scattered += transmission * opacity * mix(shadow, lit, lighting);
        transmission *= 1.0 - opacity;
    }
    vec3 scene = iBackgroundColor * transmission + scattered;
    fragColor.rgb = blendBackground(terminal, fragCoord, scene, 1.0);
}
