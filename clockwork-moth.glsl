// Clockwork Moth — a brass automaton banks toward the typing caret.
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

mat2 turn(float a) {
    return mat2(cos(a), sin(a), -sin(a), cos(a));
}

float rod(vec2 p, vec2 a, vec2 b) {
    vec2 v = b - a;
    return length(p - a - v * clamp(dot(p-a,v) / max(dot(v,v), 0.00001), 0.0, 1.0));
}

float wingEdge(vec2 p) {
    float t = clamp(p.x / 1.09, 0.0, 1.0);
    float chord = sin(3.14159 * pow(t, 0.79));
    float upper = 0.19 + 0.37 * t + 0.22 * chord;
    float lower = 0.12 + 0.42 * t - 0.40 * chord + 0.032 * sin(21.0*t) * chord;
    float fore = max(max(-p.x, p.x-1.09), max(p.y-upper, lower-p.y));
    vec2 hind = turn(0.51) * (p - vec2(0.34,-0.17));
    float back = (length(hind / vec2(0.37,0.24)) - 1.0) * 0.24;
    float tail = rod(p, vec2(0.44,-0.31), vec2(0.53,-0.59)) - 0.026;
    return min(fore, min(back,tail));
}

vec3 cog(vec3 base, vec2 p, float radius, float angle, float aa) {
    float a = atan(p.y, p.x + 0.00001);
    float r = length(p) / radius;
    float teeth = 0.90 + 0.10 * smoothstep(-0.38, 0.38, cos(12.0 * (a-angle)));
    float band = max(r-teeth, 0.62-r);
    float spokes = max(r-0.70, abs(sin(3.0*(a-angle)))*r - 0.10);
    float metal = min(min(band,spokes), r-0.22);
    vec3 gold = mix(vec3(0.53,0.31,0.11),vec3(0.97,0.78,0.44),0.5+0.5*cos(a-1.0));
    return mix(base, gold, 1.0 - smoothstep(0.0, aa/radius, metal));
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 terminal = texture(iChannel0, fragCoord / iResolution.xy);
    float scale = min(iResolution.x * 0.37, iResolution.y * 0.48);
    vec2 p = (fragCoord - 0.5*iResolution.xy) / scale;
    vec2 target = caretCenter(iCurrentCursor);
    vec2 aim = hasCaret(iCurrentCursor) ? (target/iResolution.xy - 0.5) * 2.0 : vec2(0.0);
    vec2 jump = hasCaret(iPreviousCursor) && hasCaret(iCurrentCursor)
              ? (target-caretCenter(iPreviousCursor))/iResolution.xy : vec2(0.0);
    float age = max(0.0, iTime-iTimeCursorChange);
    float bank = 0.49*aim.x + 1.06*jump.x*exp(-2.55*age)*cos(6.8*age);
    float breath = 0.5 + 0.5*sin(1.32*iTime);
    p = turn(0.22*aim.x) * (p - vec2(0.035*aim.x, 0.012*sin(iTime)));
    float side = p.x < 0.0 ? -1.0 : 1.0;
    float fold = clamp(0.29 + 0.41*breath + side*bank, -0.24, 1.34);
    float span = cos(fold);
    vec2 wing = vec2(abs(p.x)/span, p.y - 0.16*abs(p.x)*tan(fold));
    float aa = 1.0/(scale*span);
    float edge = wingEdge(wing);
    float shadow = wingEdge(wing + vec2(0.035,-0.045 - 0.09*sin(fold)));
    vec3 art = mix(iBackgroundColor, vec3(0.045,0.055,0.064), 0.46*(1.0-smoothstep(-0.018,0.055,shadow)));
    float foil = 0.50 + 0.50*cos(4.4*wing.x - 3.0*wing.y + 2.9*fold + side*0.5);
    vec3 plate = mix(vec3(0.12,0.28,0.35),vec3(0.28,0.70,0.62),foil);
    plate = mix(plate, vec3(0.43,0.29,0.57), 0.47*(1.0-foil));
    float fan = atan(wing.y-0.12, wing.x+0.016);
    float veins = abs(sin(12.0*fan + 1.8*wing.x)) * (0.09+length(wing-vec2(0.0,0.12)));
    plate = mix(plate, vec3(0.69,0.49,0.26), 0.85*(1.0-smoothstep(0.004,0.013+aa,veins)));
    vec2 jewel = (wing-vec2(0.65,0.29)) / vec2(0.096,0.072);
    float r = length(jewel);
    plate = mix(plate,vec3(0.89,0.70,0.38),1.0-smoothstep(0.96,1.02,r));
    plate = mix(plate,mix(vec3(0.045,0.12,0.16),vec3(0.60,0.91,0.81),exp(-5.0*length(jewel-vec2(-0.26,0.29)))),1.0-smoothstep(0.72,0.80,r));
    plate = mix(plate,vec3(0.79,0.59,0.35),0.92*smoothstep(-0.019,-0.004,edge));
    art = mix(art,plate,1.0-smoothstep(0.0,aa,edge));

    vec2 body = vec2(p.x, p.y+0.10);
    float hull = length(body / vec2(0.097,0.34));
    float ridge = 0.5+0.5*cos(body.y*86.0);
    vec3 brass = mix(vec3(0.23,0.15,0.10),vec3(0.84,0.63,0.30),
                     (0.35+0.65*ridge)*exp(-11.0*abs(body.x+0.029)));
    art = mix(art,brass,1.0-smoothstep(0.97,1.04,hull));
    art = cog(art,p-vec2(0.0,0.124),0.083,0.62*iTime,aa);
    art = cog(art,p-vec2(0.0,-0.019),0.062,-0.83*iTime,aa);
    vec2 head = turn(0.60*aim.x) * (p-vec2(0.0,0.24));
    float antennaSide = head.x < 0.0 ? -1.0 : 1.0;
    vec2 antenna = vec2(abs(head.x),head.y);
    float h = clamp((antenna.y-0.04)/0.39,0.0,1.0);
    float stem = 0.040 + 0.18*h*h + (0.032*sin(2.4*iTime+antennaSide)+0.03*aim.y)*h;
    float wire = rod(antenna,vec2(stem,0.04),vec2(stem,0.43));
    float barbs = abs(fract(antenna.y*33.0-4.5*(antenna.x-stem))-0.5);
    float feather = smoothstep(0.03,0.17,h)*(1.0-smoothstep(0.74,1.0,h))
                  * (1.0-smoothstep(0.025,0.043,abs(antenna.x-stem)))*(1.0-smoothstep(0.10,0.24,barbs));
    art = mix(art,vec3(0.85,0.67,0.38),max(feather,1.0-smoothstep(0.005,0.005+aa,wire)));
    float face = length(head / vec2(0.078,0.090));
    art = mix(art,vec3(0.55,0.37,0.18),1.0-smoothstep(0.96,1.03,face));
    float eye = length((antenna-vec2(0.052,0.022))/vec2(0.029,0.038));
    art = mix(art,vec3(0.28,0.72,0.68),1.0-smoothstep(0.9,1.05,eye));
    fragColor = vec4(blendBackground(terminal,fragCoord,art,1.0),terminal.a);
}
