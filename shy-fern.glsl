// Shy Fern — a living Mimosa pudica whose articulated leaflets fold away from
// the typing caret, recoil in a cascading wave on a line wrap, and slowly
// unfurl back open during a pause.
//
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
    return mix(srgb / 12.92, pow(max((srgb + 0.055) / 1.055, vec3(0.0)), vec3(2.4)),
               step(vec3(0.04045), srgb));
}

float nearbyInk(vec2 pixel, vec3 background) {
    vec2 uv = clamp(pixel, vec2(0.5), iResolution.xy - 0.5) / iResolution.xy;
    vec4 source = textureLod(iChannel0, uv, 0.0);
    return smoothstep(0.025, 0.16, distance(source.rgb, background * source.a));
}

vec3 blendBackground(vec4 terminal, vec2 pixel, vec3 tint, float opacity) {
    if (hasCaret(iCurrentCursor) &&
        all(lessThan(abs(pixel - caretCenter(iCurrentCursor)), 0.5 * iCurrentCursor.zw)))
        return terminal.rgb;
    vec3 sampleRGB = terminal.rgb / max(terminal.a, 0.001);
    float nativeError = distance(sampleRGB, iBackgroundColor);
    float linearError = distance(sampleRGB, toLinear(iBackgroundColor));
    bool linear = linearError <= nativeError;
    float error = linear ? linearError : nativeError;
    float mask = 1.0 - smoothstep(0.001, 0.025, error);
    // Preserve a soft margin of the original background around antialiased glyphs.
    vec3 background = linear ? toLinear(iBackgroundColor) : iBackgroundColor;
    vec2 gap = vec2(1.6, 0.0);
    float ink = max(max(nearbyInk(pixel + gap, background), nearbyInk(pixel - gap, background)),
                    max(nearbyInk(pixel + gap.yx, background), nearbyInk(pixel - gap.yx, background)));
    mask *= 1.0 - 0.84 * ink;
    vec3 paint = linear ? toLinear(tint) : tint;
    return mix(terminal.rgb, paint * terminal.a, opacity * mask);
}

// Map Ghostty Metal screen pixels (y = 0 at top) to centered Y-up scene space.
vec2 toScene(vec2 px, float unit) {
    return vec2(px.x - 0.5 * iResolution.x, 0.5 * iResolution.y - px.y) / unit;
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 bezierPos(vec2 a, vec2 b, vec2 c, float t) {
    float u = 1.0 - t;
    return u * u * a + 2.0 * u * t * b + t * t * c;
}

vec2 bezierTan(vec2 a, vec2 b, vec2 c, float t) {
    return 2.0 * (1.0 - t) * (b - a) + 2.0 * t * (c - b);
}

// Analytical closest parameter t in [0, 1] on a quadratic Bezier curve.
// Returns vec2(distance, t).
vec2 sdBezier(vec2 pos, vec2 A, vec2 B, vec2 C) {
    vec2 a = B - A;
    vec2 b = A - 2.0 * B + C;
    vec2 c = a * 2.0;
    vec2 d = A - pos;

    float bb = dot(b, b);
    if (bb < 1e-6) {
        vec2 ab = C - A;
        float t = clamp(dot(pos - A, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
        return vec2(length(pos - mix(A, C, t)), t);
    }

    float kk = 1.0 / bb;
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(d, b)) / 3.0;
    float kz = kk * dot(d, a);

    float p = ky - kx * kx;
    float p3 = p * p * p;
    float q = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h = q * q + 4.0 * p3;

    float bestD2 = 1e9;
    float bestT = 0.0;

    if (h >= 0.0) {
        h = sqrt(h);
        vec2 x = (vec2(h, -h) - q) * 0.5;
        vec2 uv = sign(x) * pow(abs(x), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        vec2 qv = d + (c + b * t) * t;
        bestD2 = dot(qv, qv);
        bestT = t;
    } else {
        float z = sqrt(-p);
        float v = acos(clamp(q / (p * z * 2.0), -1.0, 1.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.732050808;
        vec3 t3 = clamp(vec3(m + m, -n - m, n - m) * z - kx, 0.0, 1.0);
        vec2 q0 = d + (c + b * t3.x) * t3.x;
        vec2 q1 = d + (c + b * t3.y) * t3.y;
        vec2 q2 = d + (c + b * t3.z) * t3.z;
        float d0 = dot(q0, q0);
        float d1 = dot(q1, q1);
        float d2 = dot(q2, q2);
        bestD2 = d0;
        bestT = t3.x;
        if (d1 < bestD2) { bestD2 = d1; bestT = t3.y; }
        if (d2 < bestD2) { bestD2 = d2; bestT = t3.z; }
    }
    return vec2(sqrt(bestD2), bestT);
}

// Closest point info between a point p and a line segment a->b:
// returns vec2(distance, along in [0, 1]).
vec2 distToSeg(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    float l2 = dot(ab, ab);
    float t = l2 > 1e-6 ? clamp(dot(p - a, ab) / l2, 0.0, 1.0) : 0.0;
    return vec2(length(p - mix(a, b, t)), t);
}

// Compute signed distance and UV of one articulated Mimosa leaflet.
// Local coordinates: u along blade [0..L], v perpendicular (+v toward tip side).
// Returns vec4(sdf, uNorm, vNorm, midribOffset).
vec4 leafletField(vec2 p, vec2 hinge, vec2 axis, float side, float len, float wid, float fold) {
    vec2 d = p - hinge;
    vec2 perp = vec2(-axis.y, axis.x) * side;
    float u = dot(d, axis);
    float v = dot(d, perp);

    float t = clamp(u / max(len, 1e-4), 0.0, 1.0);
    // Gentle organic sickle curve of a real Mimosa blade, straightening as it folds shut.
    float camber = 0.10 * len * sin(3.14159265 * t) * (1.0 - 0.68 * fold);
    float vc = v - camber;

    // Tapered botanical blade profile: narrow at pulvinus, lush mid-body, soft pointed tip.
    float arch = sin(3.14159265 * pow(max(t, 0.0001), 0.72));
    float halfW = wid * (0.14 + 0.86 * pow(max(arch, 0.0), 0.76));
    float asym = vc < 0.0 ? 1.12 : 0.90;
    float effW = halfW * asym;

    float dx = max(-u, u - len);
    float dy = abs(vc) - effW;
    float sdf = length(max(vec2(dx, dy), 0.0)) + min(max(dx, dy), 0.0);
    sdf = max(sdf, (length(vec2((u - 0.5 * len) / (0.52 * len), vc / max(effW * 1.18, 0.002))) - 1.0) * 0.42 * wid);

    return vec4(sdf, t, vc / max(effW, 0.001), vc);
}

struct FrondMotion {
    vec2 P0;
    vec2 P1;
    vec2 P2;
    float hitT;
    float hitAlong;
    float hitStrength;
};

FrondMotion computeFrondMotion(
    int id,
    vec2 r0, vec2 r1, vec2 r2,
    float omega, float damp, float phase,
    vec2 curr, vec2 prev, float hasCurr, float hasPrev,
    float age, float moveLen, float bigJump, float smallStep
) {
    FrondMotion fm;
    vec2 mid = bezierPos(r0, r1, r2, 0.56);
    vec2 chord = r2 - r0;
    float chordLen = max(length(chord), 0.001);
    vec2 dir = chord / chordLen;
    vec2 ortho = vec2(-dir.y, dir.x);

    // Gentle ambient botanical breathing sway.
    float breath = (0.013 * sin(0.84 * iTime + phase)
                  + 0.005 * sin(1.68 * iTime + 2.1 * phase)) * chordLen;

    // Smooth tactile lean away from the caret (blended from prev->curr for zero pops).
    float leanCurr = 0.0;
    float leanPrev = 0.0;
    if (hasCurr > 0.5) {
        vec2 bc = sdBezier(curr, r0, r1, r2);
        vec2 onC = bezierPos(r0, r1, r2, bc.y);
        float sgn = sign(dot(curr - onC, ortho) + 1e-4);
        leanCurr = -sgn * 0.052 * exp(-8.5 * bc.x * bc.x) * (0.35 + 0.65 * bc.y);
    }
    if (hasPrev > 0.5) {
        vec2 bp = sdBezier(prev, r0, r1, r2);
        vec2 onP = bezierPos(r0, r1, r2, bp.y);
        float sgn = sign(dot(prev - onP, ortho) + 1e-4);
        leanPrev = -sgn * 0.052 * exp(-8.5 * bp.x * bp.x) * (0.35 + 0.65 * bp.y);
    }
    float arrive = 1.0 - exp(-9.5 * age);
    float lean = mix(leanPrev, leanCurr, arrive);

    // Measure where and when along the jump segment the caret swept past this frond.
    float bestSegD = 1e9;
    float hitT = 0.5;
    float hitAlong = 0.5;
    if (hasCurr > 0.5 && hasPrev > 0.5) {
        for (int s = 1; s <= 6; ++s) {
            float st = float(s) / 6.5;
            vec2 sp = bezierPos(r0, r1, r2, st);
            vec2 ds = distToSeg(sp, prev, curr);
            if (ds.x < bestSegD) {
                bestSegD = ds.x;
                hitT = st;
                hitAlong = ds.y;
            }
        }
    }
    float hitStrength = (hasCurr > 0.5 && hasPrev > 0.5)
        ? exp(-11.0 * bestSegD * bestSegD) : 0.0;

    // Weighted cascading recoil on a sudden line wrap: staggered by hitAlong so each
    // branch bows right as the sweep reaches it (sin(0) = 0 -> zero pop!).
    float stemDelay = 0.36 * hitAlong * bigJump;
    float tStem = max(0.0, age - stemDelay);
    vec2 jumpDir = moveLen > 1e-4 ? (curr - prev) / moveLen : vec2(0.0);
    float lateralKick = dot(jumpDir, ortho);
    float impulse = bigJump * (0.38 + 0.96 * hitStrength) * sin(omega * tStem) * exp(-damp * tStem);
    // Weighted gravity bow that dips briefly as the leaflets clamp shut, then lifts back up.
    float droop = bigJump * (0.30 + 0.90 * hitStrength)
                * smoothstep(0.0, 0.22, tStem) * exp(-1.65 * tStem);

    // Crisp micro-shiver on a single arrow-key press when close to this frond.
    float nearCurr = hasCurr > 0.5 ? exp(-7.5 * dot(curr - mid, curr - mid)) : 0.0;
    float microQuiver = smallStep * (0.25 + 0.75 * nearCurr) * 0.018
                      * sin(17.5 * age + phase) * exp(-7.0 * age);

    vec2 tipShift = ortho * (breath + lean + microQuiver + 0.165 * impulse * (0.68 * lateralKick + 0.32 * sign(ortho.x + 1e-3)))
                  + vec2(0.0, -0.095 * droop + 0.042 * impulse * jumpDir.y);

    fm.P0 = r0;
    fm.P1 = r1 + 0.50 * tipShift;
    fm.P2 = r2 + tipShift;
    fm.hitT = hitT;
    fm.hitAlong = hitAlong;
    fm.hitStrength = hitStrength;
    return fm;
}

float computeLeafletFold(
    vec2 leafPos, float tStem, float side,
    float hitT, float hitAlong, float hitStrength, float frondSeed, float kIdx,
    vec2 curr, vec2 prev, float hasCurr, float hasPrev,
    float age, float moveLen, float wakeAmp,
    vec2 budPos, float bloom
) {
    float R = 0.205;

    // 1. Tactile closure at the current caret (fast organic snap-in, zero pop).
    float touchCurr = hasCurr > 0.5 ? (1.0 - smoothstep(0.025, R, length(leafPos - curr))) : 0.0;
    float onset = 1.0 - exp(-12.5 * age);
    float foldCurr = touchCurr * onset;

    // 2. Old pocket recovery: leaves touched at `prev` stay closed at age=0, then
    //    slowly unfurl pair-by-pair during a pause.
    float touchPrev = hasPrev > 0.5 ? (1.0 - smoothstep(0.025, R, length(leafPos - prev))) : 0.0;
    float pairNoise = hash12(vec2(kIdx, frondSeed));
    float stagger = 0.36 * tStem + 0.12 * pairNoise;
    float holdPrev = 1.0 - smoothstep(0.24 + stagger, 1.85 + stagger * 1.20, age);
    float foldPrev = touchPrev * holdPrev;

    // 3. Sudden line wrap: sweeping domino wave across branches + botanical nerve cascade
    //    zipping outward along each struck frond, then unfurling base-to-tip on pause!
    float foldWake = 0.0;
    if (wakeAmp > 0.001 && hasCurr > 0.5 && hasPrev > 0.5) {
        vec2 ds = distToSeg(leafPos, prev, curr);
        float segMask = 1.0 - smoothstep(0.030, 0.23, ds.x);
        float branchSpread = hitStrength * (1.0 - smoothstep(0.0, 0.72, abs(tStem - hitT)));
        float hitMask = max(segMask, 0.92 * branchSpread);

        // Distinct readable cascade timing across the pane and outward along each rachis.
        float sweepTime = mix(ds.y, hitAlong, 0.45);
        float delay = 0.52 * sweepTime + 0.44 * abs(tStem - hitT) + 0.04 * (side > 0.0 ? 1.0 : 0.0);
        float tw = max(0.0, age - delay);
        float zipShut = smoothstep(0.0, 0.14, tw);
        // Unfurl cleanly base-to-tip during a ~2s pause so the full recovery reads in motion.
        float slowUnfurl = 1.0 - smoothstep(0.42 + 0.52 * tStem + 0.12 * pairNoise,
                                            1.78 + 0.68 * tStem + 0.16 * pairNoise, tw);
        foldWake = wakeAmp * hitMask * zipShut * slowUnfurl;
    }

    float fold = clamp(max(foldCurr, max(foldPrev, foldWake)), 0.0, 1.0);

    // When the central flower blooms, nearby leaflets gently relax slightly
    // so they frame the open blossom cleanly.
    float nearBud = 1.0 - smoothstep(0.04, 0.22, length(leafPos - budPos));
    fold *= 1.0 - 0.55 * bloom * nearBud;

    return fold;
}

void renderFrond(
    inout vec3 scene,
    vec2 p, float aa, float lightTheme,
    int id, int numPairs, float depthTone,
    vec2 r0, vec2 r1, vec2 r2,
    float omega, float damp, float phase,
    vec2 curr, vec2 prev, float hasCurr, float hasPrev,
    float age, float moveLen, float bigJump, float smallStep, float wakeAmp,
    vec2 budPos, float bloom
) {
    FrondMotion fm = computeFrondMotion(
        id, r0, r1, r2, omega, damp, phase,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep
    );

    // Quick bounding cull around the bent frond.
    vec2 bMin = min(fm.P0, min(fm.P1, fm.P2)) - vec2(0.18);
    vec2 bMax = max(fm.P0, max(fm.P1, fm.P2)) + vec2(0.18);
    if (p.x < bMin.x || p.x > bMax.x || p.y < bMin.y || p.y > bMax.y) return;

    vec2 stemInfo = sdBezier(p, fm.P0, fm.P1, fm.P2);
    float stemDist = stemInfo.x;
    float stemT = stemInfo.y;

    // Botanical palette adapted gracefully for dark and light themes.
    float frondSeed = float(id) * 7.13 + 1.3;
    vec3 deepLeaf   = mix(vec3(0.055, 0.155, 0.115), vec3(0.11, 0.27, 0.19), lightTheme);
    vec3 midLeaf    = mix(vec3(0.105, 0.285, 0.195), vec3(0.18, 0.40, 0.27), lightTheme);
    vec3 litLeaf    = mix(vec3(0.230, 0.445, 0.280), vec3(0.32, 0.54, 0.36), lightTheme);
    vec3 veinCol    = mix(vec3(0.35, 0.54, 0.35), vec3(0.46, 0.64, 0.43), lightTheme);
    vec3 underBase  = mix(vec3(0.25, 0.39, 0.33), vec3(0.40, 0.50, 0.44), lightTheme);
    vec3 underRim   = mix(vec3(0.54, 0.67, 0.55), vec3(0.65, 0.73, 0.64), lightTheme);
    vec3 blushEdge  = mix(vec3(0.37, 0.24, 0.22), vec3(0.48, 0.34, 0.30), lightTheme);
    vec3 shadowCol  = mix(vec3(0.025, 0.045, 0.055), vec3(0.42, 0.45, 0.43), lightTheme);

    // Depth layering: back fronds sit slightly cooler & dimmer than hero front fronds.
    deepLeaf  = mix(deepLeaf * 0.76, deepLeaf, depthTone);
    midLeaf   = mix(midLeaf * 0.78, midLeaf, depthTone);
    litLeaf   = mix(litLeaf * 0.78, litLeaf, depthTone);
    underBase = mix(underBase * 0.80, underBase, depthTone);
    underRim  = mix(underRim * 0.80, underRim, depthTone);

    float sStart = 0.18;
    float sEnd = 0.965;
    float fPairs = float(numPairs - 1);
    float uIdx = (stemT - sStart) / (sEnd - sStart) * fPairs;
    int centerK = int(clamp(floor(uIdx + 0.5), 0.0, fPairs));

    // Pass 1: Soft cast shadow of the stem underneath (sun from top-left -> shadow down-right).
    vec2 shOff = vec2(0.011, -0.015);
    vec2 stemSh = sdBezier(p - shOff, fm.P0, fm.P1, fm.P2);
    float stemRadSh = mix(0.0085, 0.0022, stemSh.y);
    float shadowMask = 0.34 * (1.0 - smoothstep(stemRadSh, stemRadSh + 0.018, stemSh.x));

    // Pass 2: Draw the curved woody-green rachis (stem) behind the overlapping folded blades.
    float stemRad = mix(0.0086, 0.0020, stemT);
    vec2 stPos = bezierPos(fm.P0, fm.P1, fm.P2, stemT);
    vec2 stTan = normalize(bezierTan(fm.P0, fm.P1, fm.P2, stemT));
    vec2 stNorm = vec2(-stTan.y, stTan.x);
    float stemAcross = dot(p - stPos, stNorm) / max(stemRad, 0.001);

    vec3 woodyBase = mix(vec3(0.25, 0.18, 0.13), vec3(0.32, 0.25, 0.18), lightTheme);
    vec3 freshStem = mix(vec3(0.16, 0.31, 0.20), vec3(0.24, 0.42, 0.27), lightTheme);
    vec3 stemCol = mix(woodyBase, freshStem, smoothstep(0.0, 0.45, stemT));
    float stemLight = clamp(0.50 + 0.50 * dot(stNorm * sign(stemAcross + 1e-4), vec2(-0.6, 0.8)), 0.0, 1.0);
    stemCol *= 0.72 + 0.55 * stemLight * (1.0 - 0.35 * abs(stemAcross));
    stemCol = mix(stemCol * 0.80, stemCol, depthTone);

    scene = mix(scene, shadowCol, shadowMask * (lightTheme > 0.5 ? 0.38 : 0.75));
    float stemAlpha = 1.0 - smoothstep(stemRad - aa, stemRad + aa, stemDist);
    scene = mix(scene, stemCol, stemAlpha);

    // Pass 3: Articulated leaflet pairs from base to tip so forward-folded leaves
    // overlap the next pair naturally with crisp occlusion creases.
    int kMin = max(0, centerK - 2);
    int kMax = min(numPairs - 1, centerK + 2);

    for (int k = kMin; k <= kMax; ++k) {
        float fk = float(k);
        float tNorm = fk / max(fPairs, 1.0);
        float tk = mix(sStart, sEnd, tNorm);
        vec2 hinge = bezierPos(fm.P0, fm.P1, fm.P2, tk);
        vec2 tanDir = normalize(bezierTan(fm.P0, fm.P1, fm.P2, tk));
        vec2 normDir = vec2(-tanDir.y, tanDir.x);

        float sizeEnv = sin(3.14159265 * pow(0.09 + 0.86 * tNorm, 0.78));
        float baseLen = (0.044 + 0.070 * sizeEnv) * (0.94 + 0.12 * hash12(vec2(fk, frondSeed + 3.1)));
        float baseWid = (0.013 + 0.0145 * sizeEnv);

        if (length(p - hinge) > baseLen + 0.045) continue;

        // Swollen olive-ochre pulvinus hinge bead right where the pair meets the stem.
        float pulDist = length(p - hinge);
        float pulRad = 0.0052 + 0.0022 * sizeEnv;
        float pulMask = 1.0 - smoothstep(pulRad - aa, pulRad + aa, pulDist);
        vec3 pulCol = mix(vec3(0.28, 0.29, 0.17), vec3(0.45, 0.46, 0.28),
                          clamp(0.5 + 0.5 * dot(normalize(p - hinge + 1e-4), vec2(-0.6, 0.8)), 0.0, 1.0));
        pulCol = mix(pulCol * 0.78, pulCol, depthTone);
        scene = mix(scene, pulCol, pulMask);

        for (int si = 0; si < 2; ++si) {
            float side = si == 0 ? -1.0 : 1.0;

            float openAngle = 1.16 - 0.16 * tNorm;
            vec2 openAxis = cos(openAngle) * tanDir + sin(openAngle) * side * normDir;
            vec2 samplePos = hinge + openAxis * (0.55 * baseLen);

            float fold = computeLeafletFold(
                samplePos, tk, side,
                fm.hitT, fm.hitAlong, fm.hitStrength, frondSeed, fk,
                curr, prev, hasCurr, hasPrev,
                age, moveLen, wakeAmp,
                budPos, bloom
            );

            float flutter = 0.032 * (1.0 - 0.7 * fold) * sin(2.1 * iTime + fk * 0.7 + frondSeed + side);
            float angle = mix(openAngle, 0.18 + 0.03 * side, fold) + flutter;
            vec2 axis = cos(angle) * tanDir + sin(angle) * side * normDir;

            float effLen = baseLen * mix(1.0, 0.90, fold);
            float effWid = baseWid * mix(1.0, 0.43, fold);
            vec2 leafHinge = hinge + side * normDir * (0.45 * stemRad);

            // Soft drop shadow beneath each leaflet (lifts slightly when folded upward).
            vec2 lShOff = vec2(0.008, -0.011) * (1.0 + 0.45 * fold);
            vec4 shField = leafletField(p - lShOff, leafHinge, axis, side, effLen, effWid, fold);
            float leafShadow = 0.28 * (1.0 - smoothstep(-0.002, 0.015, shField.x));
            scene = mix(scene, shadowCol, leafShadow * (lightTheme > 0.5 ? 0.35 : 0.70));

            vec4 lf = leafletField(p, leafHinge, axis, side, effLen, effWid, fold);
            float sdf = lf.x;
            if (sdf < 0.008 + aa) {
                float uN = lf.y;
                float vN = lf.z;
                float vc = lf.w;

                vec2 bladeNormal2D = normalize(axis * 0.35 + vec2(-axis.y, axis.x) * side * vN + 1e-4);
                float sun = clamp(0.45 + 0.55 * dot(bladeNormal2D, vec2(-0.55, 0.83)), 0.0, 1.0);

                // Upper velvety green surface with midrib and delicate pinnate veinlets.
                vec3 upper = mix(deepLeaf, midLeaf, smoothstep(0.05, 0.85, uN) * 0.75 + 0.25 * sun);
                upper = mix(upper, litLeaf, 0.58 * sun * smoothstep(-0.2, 0.8, vN));

                float midrib = exp(-abs(vc) / max(0.0014 + 0.0008 * (1.0 - uN), 0.0008)) * (1.0 - smoothstep(0.75, 0.98, uN));
                float latPhase = abs(fract((uN * 6.5 - abs(vN) * 0.85)) - 0.5);
                float latVein = (1.0 - smoothstep(0.0, 0.14, latPhase)) * (1.0 - abs(vN)) * 0.22 * (1.0 - fold);
                upper = mix(upper, veinCol, clamp(0.46 * midrib + latVein, 0.0, 0.7));

                float rimMask = smoothstep(-0.0045, -0.0004, sdf);
                upper = mix(upper, blushEdge, 0.35 * rimMask);

                // Silvery dusty-sage underside + sunlit folding sheen as the pair claps shut!
                float foldFlash = sin(3.14159265 * clamp(fold, 0.0, 1.0)) * 0.22;
                vec3 under = mix(underBase, underRim, 0.42 + 0.58 * smoothstep(-0.4, 0.7, vN) * sun);
                under = mix(under, underRim, 0.55 * midrib + 0.52 * rimMask);
                under += vec3(0.09, 0.12, 0.09) * foldFlash;

                vec3 col = mix(upper, under, smoothstep(0.18, 0.82, fold));
                col *= 0.74 + 0.26 * smoothstep(0.0, 0.26, uN);

                // Crisp contact crease shadow just outside the folded edge onto underlying leaves.
                float crease = 0.34 * fold * (1.0 - smoothstep(0.0, 0.006, sdf)) * smoothstep(-0.001, 0.002, sdf);
                scene = mix(scene, shadowCol, crease);

                float alpha = 1.0 - smoothstep(-aa, aa, sdf);
                scene = mix(scene, col, alpha);
            }
        }
    }
}

void renderPlanterCrown(inout vec3 scene, vec2 p, float aa, float lightTheme) {
    // Low sculptural stoneware rim & mossy root crown anchoring the fronds at bottom center.
    vec2 c = p - vec2(0.0, -0.525);
    float rimEllipse = length(c / vec2(0.23, 0.078)) - 1.0;
    float outerMask = 1.0 - smoothstep(-aa * 4.0, aa * 4.0, rimEllipse);

    if (outerMask > 0.001) {
        float xN = clamp(c.x / 0.23, -1.0, 1.0);
        float cyl = sqrt(max(0.0, 1.0 - xN * xN));
        float shade = clamp(0.45 - 0.55 * xN + 0.35 * cyl, 0.0, 1.0);
        float flute = 0.5 + 0.5 * cos(xN * 28.0);
        vec3 ceramicDark = mix(vec3(0.095, 0.09, 0.095), vec3(0.23, 0.21, 0.21), lightTheme);
        vec3 ceramicLip  = mix(vec3(0.36, 0.24, 0.19), vec3(0.50, 0.37, 0.31), lightTheme);
        vec3 potCol = mix(ceramicDark, ceramicLip, 0.18 + 0.56 * shade + 0.08 * flute * cyl);
        float lipBand = exp(-pow((c.y - 0.052) / 0.011, 2.0));
        potCol = mix(potCol, ceramicLip * 1.24, 0.62 * lipBand * (0.35 + 0.65 * shade));
        scene = mix(scene, potCol, outerMask);
    }

    // Dark mossy soil cushion tucked cleanly inside the stoneware lip.
    vec2 soilC = p - vec2(0.0, -0.456);
    float soilD = length(soilC / vec2(0.17, 0.025)) - 1.0;
    float soilMask = 1.0 - smoothstep(-aa * 6.0, aa * 6.0, soilD);
    float mossTex = 0.5 + 0.5 * sin(p.x * 95.0) * cos(p.y * 120.0);
    vec3 mossCol = mix(vec3(0.065, 0.125, 0.085), vec3(0.14, 0.23, 0.15), 0.35 * mossTex + 0.65 * lightTheme);
    scene = mix(scene, mossCol, 0.94 * soilMask);
}

void renderFlowerBud(
    inout vec3 scene, vec2 p, float aa, float lightTheme,
    vec2 basePos, vec2 budPos, float bloom, float sway
) {
    // Slender curved flower peduncle rising cleanly from the central root crown.
    vec2 ctrl = mix(basePos, budPos, 0.52) + vec2(-0.042 + 0.5 * sway, 0.02);
    vec2 st = sdBezier(p, basePos, ctrl, budPos);
    float stemR = mix(0.0046, 0.0024, st.y);
    vec3 pedCol = mix(vec3(0.24, 0.19, 0.15), vec3(0.32, 0.29, 0.20), st.y);
    if (lightTheme > 0.5) pedCol += vec3(0.08);
    scene = mix(scene, pedCol, 1.0 - smoothstep(stemR - aa, stemR + aa, st.x));

    vec2 d = p - budPos;
    float dist = length(d);
    if (dist > 0.17) return;

    // Gentle warm ambient blush halo ONLY when blooming.
    if (bloom > 0.01) {
        vec3 haloCol = mix(vec3(0.68, 0.34, 0.48), vec3(0.76, 0.46, 0.56), lightTheme);
        float halo = bloom * exp(-dist * dist * 120.0) * (lightTheme > 0.5 ? 0.14 : 0.24);
        scene = mix(scene, haloCol, halo);
    }

    // Radiating silky pink-lilac Mimosa puffball filaments unfurling when blooming!
    if (bloom > 0.02) {
        float ang = atan(d.y, d.x + 1e-6);
        float slowSpin = 0.08 * sin(0.9 * iTime);

        for (int ring = 0; ring < 2; ++ring) {
            float count = ring == 0 ? 24.0 : 18.0;
            float offset = ring == 0 ? 0.0 : 0.5;
            float sector = (ang + slowSpin * (ring == 0 ? 1.0 : -1.3)) / 6.2831853 * count + offset;
            float idx = floor(sector + 0.5);
            float fAng = (idx - offset) / count * 6.2831853 - slowSpin * (ring == 0 ? 1.0 : -1.3);
            float jitter = hash12(vec2(idx, float(ring) * 11.7));

            float localBloom = smoothstep(0.08 * jitter, 0.78 + 0.22 * jitter, bloom);
            float maxLen = (ring == 0 ? 0.088 : 0.066) * (0.86 + 0.26 * jitter);
            float curLen = mix(0.014, maxLen, localBloom);

            vec2 fDir = vec2(cos(fAng), sin(fAng));
            vec2 tip = fDir * curLen;
            vec2 seg = distToSeg(d, fDir * 0.012, tip);

            float strandMask = (1.0 - smoothstep(0.0012, 0.0022 + aa, seg.x)) * localBloom;
            vec3 pinkBase = vec3(0.58, 0.26, 0.42);
            vec3 pinkTip  = vec3(0.86, 0.56, 0.70);
            vec3 strandCol = mix(pinkBase, pinkTip, smoothstep(0.15, 0.95, seg.y));
            scene = mix(scene, strandCol, strandMask * (ring == 0 ? 0.90 : 0.75));

            // Tiny luminous pale-gold pollen anther bead at the tip of each filament.
            float beadD = length(d - tip);
            float beadR = (0.0034 + 0.0011 * jitter) * localBloom;
            float beadMask = 1.0 - smoothstep(beadR - aa, beadR + aa, beadD);
            vec3 goldPollen = vec3(0.96, 0.84, 0.54);
            scene = mix(scene, goldPollen, beadMask * (0.82 + 0.18 * localBloom));
        }
    }

    // Cupped dark-emerald calyx sepals at the base of the bud (peeling open on bloom).
    for (int s = -1; s <= 1; ++s) {
        float fs = float(s);
        float sAng = 1.570796 + fs * mix(0.38, 0.85, bloom);
        vec2 sDir = vec2(cos(sAng), sin(sAng));
        vec2 sBase = vec2(0.0, -0.020);
        vec2 sTip = sBase + sDir * 0.028;
        vec2 sSeg = distToSeg(d, sBase, sTip);
        float sRad = 0.0052 * (1.0 - 0.55 * sSeg.y);
        float sMask = 1.0 - smoothstep(sRad - aa, sRad + aa, sSeg.x);
        vec3 sepCol = mix(vec3(0.09, 0.23, 0.14), vec3(0.19, 0.36, 0.23), 0.5 - 0.5 * fs);
        scene = mix(scene, sepCol, sMask);
    }

    // Velvet rosebud core (compact sculpted teardrop bud when closed, plush warm dome when open).
    vec2 coreScale = mix(vec2(0.019, 0.026), vec2(0.031, 0.031), bloom);
    float coreD = (length((d - vec2(0.0, mix(0.004, 0.0, bloom))) / coreScale) - 1.0) * 0.022;
    float coreMask = 1.0 - smoothstep(-aa, aa, coreD);
    if (coreMask > 0.001) {
        float hi = exp(-length((d - vec2(-0.008, 0.010)) / coreScale) * 2.1);
        float foldLine = (1.0 - bloom) * exp(-abs(d.x - 0.003 * sin(d.y * 80.0)) * 220.0) * 0.25;
        vec3 budDark = vec3(0.34, 0.14, 0.22);
        vec3 budMid  = mix(vec3(0.56, 0.26, 0.38), vec3(0.78, 0.40, 0.54), bloom);
        vec3 budHi   = vec3(0.90, 0.65, 0.75);
        vec3 coreCol = mix(budDark, budMid, clamp(0.45 + 0.55 * (d.y / coreScale.y * 0.5 + 0.5), 0.0, 1.0));
        coreCol *= 1.0 - foldLine;
        coreCol = mix(coreCol, budHi, 0.58 * hi);
        scene = mix(scene, coreCol, coreMask);
    }
}

void renderShakenSpores(
    inout vec3 scene, vec2 p, float aa,
    vec2 curr, vec2 prev, float hasCurr, float hasPrev,
    float age, float bigJump
) {
    // Crisp, tiny dew/spore glints shaken loose right as a sudden line wrap sweeps through.
    if (bigJump < 0.12 || hasCurr < 0.5 || hasPrev < 0.5 || age > 1.45) return;

    vec3 sporeCol = vec3(0.84, 0.89, 0.66);
    for (int i = 0; i < 5; ++i) {
        float fi = float(i);
        float along = (fi + 0.35) / 5.0;
        float tSpore = age - 0.42 * along;
        if (tSpore <= 0.0 || tSpore > 0.95) continue;

        float env = bigJump * smoothstep(0.0, 0.08, tSpore) * (1.0 - smoothstep(0.32, 0.92, tSpore));
        float r1 = hash12(vec2(fi, 3.7)) - 0.5;
        float r2 = hash12(vec2(fi, 9.2)) - 0.5;
        vec2 origin = mix(prev, curr, along) + vec2(r1 * 0.08, r2 * 0.05);
        vec2 vel = vec2(r1 * 0.12, 0.065 + 0.04 * r2);
        vec2 pos = origin + vel * tSpore + vec2(0.012 * sin(5.0 * tSpore + fi * 2.1), -0.095 * tSpore * tSpore);
        float d = length(p - pos);
        float core = 1.0 - smoothstep(0.0018, 0.0036 + aa, d);
        scene = mix(scene, sporeCol, env * 0.62 * core);
    }
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 terminal = texture(iChannel0, fragCoord / iResolution.xy);
    fragColor = terminal;

    float unit = min(iResolution.x, iResolution.y);
    float aa = 1.25 / unit;
    vec2 p = toScene(fragCoord, unit);

    float hasCurr = hasCaret(iCurrentCursor) ? 1.0 : 0.0;
    float hasPrev = hasCaret(iPreviousCursor) ? 1.0 : 0.0;
    vec2 curr = hasCurr > 0.5 ? toScene(caretCenter(iCurrentCursor), unit) : vec2(9.0);
    vec2 prev = hasPrev > 0.5 ? toScene(caretCenter(iPreviousCursor), unit) : curr;

    float age = max(0.0, iTime - iTimeCursorChange);
    float moveLen = (hasCurr > 0.5 && hasPrev > 0.5) ? length(curr - prev) : 0.0;
    float bigJump = smoothstep(0.07, 0.34, moveLen);
    float wakeAmp = smoothstep(0.04, 0.24, moveLen);
    float smallStep = smoothstep(0.002, 0.018, moveLen) * (1.0 - 0.65 * bigJump);

    float lightTheme = smoothstep(0.32, 0.76, dot(iBackgroundColor, vec3(0.21, 0.72, 0.07)));
    vec3 scene = iBackgroundColor;

    // Central hidden flower bud position (gently swaying on its slender stalk).
    float budSway = 0.010 * sin(0.95 * iTime + 1.4);
    float budKick = bigJump * 0.032 * sin(6.5 * age) * exp(-2.6 * age);
    vec2 budBase = vec2(0.0, -0.455);
    vec2 budPos = vec2(0.01 + budSway + budKick, -0.085 - 0.015 * abs(budKick));

    // Secret discoverable interaction: linger gently on the central rosebud and it blooms!
    float nearBudCurr = hasCurr > 0.5 ? (1.0 - smoothstep(0.055, 0.145, length(curr - budPos))) : 0.0;
    float nearBudPrev = hasPrev > 0.5 ? (1.0 - smoothstep(0.055, 0.145, length(prev - budPos))) : 0.0;
    float bloomGrow = nearBudCurr * smoothstep(0.14, 1.38, age);
    float bloomHold = nearBudCurr * nearBudPrev;
    float bloomFade = nearBudPrev * (1.0 - smoothstep(0.06, 1.30, age));
    float bloom = clamp(max(bloomGrow, max(bloomHold, bloomFade)), 0.0, 1.0);

    // Render 6 gracefully arching Mimosa fronds back-to-front in a natural fountain silhouette.
    // 1. Back-left high arching frond
    renderFrond(scene, p, aa, lightTheme,
        0, 12, 0.44,
        vec2(-0.045, -0.46), vec2(-0.34, 0.12), vec2(-0.71, 0.29),
        5.0, 1.95, 0.4,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep, wakeAmp,
        budPos, bloom);

    // 2. Back-right high arching frond
    renderFrond(scene, p, aa, lightTheme,
        1, 12, 0.46,
        vec2(0.045, -0.46), vec2(0.36, 0.10), vec2(0.72, 0.27),
        5.2, 2.00, 2.1,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep, wakeAmp,
        budPos, bloom);

    // 3. Lower-left sweeping bough
    renderFrond(scene, p, aa, lightTheme,
        2, 10, 0.74,
        vec2(-0.065, -0.47), vec2(-0.42, -0.08), vec2(-0.79, -0.10),
        6.4, 2.35, 4.0,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep, wakeAmp,
        budPos, bloom);

    // 4. Lower-right sweeping bough
    renderFrond(scene, p, aa, lightTheme,
        3, 10, 0.78,
        vec2(0.065, -0.47), vec2(0.43, -0.10), vec2(0.80, -0.12),
        6.6, 2.40, 5.4,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep, wakeAmp,
        budPos, bloom);

    // 5. Front-left tall hero fountain plume (graceful outward arch!)
    renderFrond(scene, p, aa, lightTheme,
        4, 13, 1.0,
        vec2(-0.018, -0.46), vec2(-0.14, 0.14), vec2(-0.31, 0.41),
        4.6, 1.80, 1.2,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep, wakeAmp,
        budPos, bloom);

    // 6. Front-right tall hero fountain plume (graceful outward arch!)
    renderFrond(scene, p, aa, lightTheme,
        5, 13, 1.0,
        vec2(0.022, -0.46), vec2(0.16, 0.12), vec2(0.34, 0.39),
        4.8, 1.85, 3.3,
        curr, prev, hasCurr, hasPrev, age, moveLen, bigJump, smallStep, wakeAmp,
        budPos, bloom);

    // Grounding stoneware planter rim & mossy root crown.
    renderPlanterCrown(scene, p, aa, lightTheme);

    // The shy rosebud nestled cleanly at the V-heart of the fronds.
    renderFlowerBud(scene, p, aa, lightTheme, budBase, budPos, bloom, budSway + budKick);

    // Crisp micro spores shaken loose along a sudden line wrap.
    renderShakenSpores(scene, p, aa, curr, prev, hasCurr, hasPrev, age, bigJump);

    fragColor = vec4(blendBackground(terminal, fragCoord, scene, 1.0), terminal.a);
}
