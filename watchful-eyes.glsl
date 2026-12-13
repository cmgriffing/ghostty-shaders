// Watchful Eyes — expressive cartoon eyes that smoothly track the typing caret
// with synced vertical gaze, blink naturally, and look at the user or glance
// around when the caret sits idle.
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

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

// Snappy cartoon saccade curve: starts at 0 (zero pop), glides fast, and adds
// a subtle 3% settle overshoot on longer eye darts.
float saccade(float age, float jumpNorm) {
    float quick = 1.0 - exp(-23.0 * age);
    float k = 17.5;
    float w = 16.5;
    float spring = 1.0 - exp(-k * age) * (cos(w * age) + 0.78 * sin(w * age));
    return mix(quick, spring, smoothstep(0.06, 0.35, jumpNorm));
}

// Asymmetric organic blink envelope: fast snap shut, brief full-closed hold, cushioned open.
float singleBlink(float dt) {
    if (dt <= 0.0 || dt >= 0.25) return 0.0;
    float down = pow(smoothstep(0.0, 0.072, dt), 1.3);
    float up = 1.0 - smoothstep(0.112, 0.248, dt);
    return clamp(min(down, up), 0.0, 1.0);
}

float computeBlink(float t) {
    float period = 4.1;
    float cyc = floor(t / period);
    float ct = fract(t / period) * period;
    float start1 = 1.05 + 2.05 * hash11(cyc * 31.7 + 2.9);
    float b = singleBlink(ct - start1);
    // Occasional quick double-blink for natural cartoon charm.
    if (hash11(cyc * 13.1 + 7.4) > 0.68) {
        b = max(b, singleBlink(ct - (start1 + 0.28)));
    }
    return b;
}

// Pick an idle glance target for a beat slot relative to when the cursor went idle:
// Beat 0 looks straight ahead at the user; subsequent beats alternate between
// curious random glances around the room and looking back straight at you.
vec2 idlePose(float slot, float seed, out float directLook) {
    if (slot < 0.5) {
        directLook = 1.0;
        return vec2(0.0, 0.0);
    }
    // Every 3rd beat looks straight back at the user (with organic variation on later beats).
    float mod3 = mod(slot, 3.0);
    float roll = hash11(slot * 17.3 + seed * 11.7 + 4.1);
    if (mod3 < 0.5 || (slot > 2.5 && roll < 0.25)) {
        directLook = 1.0;
        return vec2(0.0, 0.0);
    }
    directLook = 0.0;
    // Spread glance angles cleanly so consecutive random glances feel distinct & lively.
    float baseAng = hash11(seed * 7.1 + 1.3) * 6.2831853 + slot * 2.3999632;
    float jitter = (hash11(slot * 29.7 + seed * 5.3) - 0.5) * 0.9;
    float ang = baseAng + jitter;
    float rad = 0.52 + 0.28 * hash11(slot * 41.1 + seed * 3.7);
    return vec2(cos(ang), sin(ang) * 0.74) * rad;
}

// Compute smooth animated idle gaze (100% synced across both eyes).
vec2 computeIdleGaze(float idleAge, float seed, float t, out float directLook) {
    float beat = 1.65;
    float slot = floor(idleAge / beat);
    float localT = fract(idleAge / beat) * beat;

    float dPrev, dCurr;
    vec2 pPrev = slot < 0.5 ? vec2(0.0) : idlePose(slot - 1.0, seed, dPrev);
    if (slot < 0.5) dPrev = 1.0;
    vec2 pCurr = idlePose(slot, seed, dCurr);
    float dist = length(pCurr - pPrev);
    float k = saccade(localT, max(dist, 0.25));

    directLook = mix(dPrev, dCurr, smoothstep(0.0, 0.22, localT));
    // Gentle micro-life drift so even a direct stare feels alive.
    vec2 micro = vec2(0.013 * sin(1.1 * t), 0.009 * cos(0.85 * t));
    return mix(pPrev, pCurr, k) + micro;
}

float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    float h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
    return length(p - a - ab * h);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 terminal = texture(iChannel0, fragCoord / iResolution.xy);
    vec2 middle = 0.5 * iResolution.xy;
    float scale = min(0.125 * iResolution.x, 0.265 * iResolution.y);
    float aa = 1.15 / scale;

    float side = fragCoord.x < middle.x ? -1.0 : 1.0;
    vec2 eye = middle + vec2(side * 1.10 * scale, 0.0);

    // Local Y-up eye coordinates (Ghostty Metal has fragCoord.y = 0 at top).
    vec2 p = vec2(fragCoord.x - eye.x, eye.y - fragCoord.y) / scale;

    // 1. Animated caret gaze target with synced Y and independent cross-eyed X.
    bool currValid = hasCaret(iCurrentCursor);
    bool prevValid = hasCaret(iPreviousCursor);
    vec2 currPx = currValid ? caretCenter(iCurrentCursor) : middle;
    vec2 prevPx = prevValid ? caretCenter(iPreviousCursor) : currPx;

    float age = max(0.0, iTime - iTimeCursorChange);
    float jumpNorm = length(currPx - prevPx) / max(min(iResolution.x, iResolution.y), 1.0);
    float moveProg = saccade(age, jumpNorm);
    vec2 animPx = mix(prevPx, currPx, moveProg);

    vec2 travel = scale * vec2(0.55, 0.74);

    // Shared vertical gaze from the eye horizon -> both pupils stay 100% Y-synced!
    float dy = middle.y - animPx.y;
    float yn = dy / travel.y;
    float sy = currValid ? (yn * inversesqrt(1.0 + yn * yn) * 0.90) : 0.0;

    // Independent horizontal convergence per eye -> still goes cross-eyed between the eyes!
    float dx = animPx.x - eye.x;
    float xn = dx / travel.x;
    float sxRaw = currValid ? (xn * inversesqrt(1.0 + xn * xn)) : 0.0;
    float maxX = sqrt(max(0.14, 1.0 - sy * sy));
    float sx = sxRaw * maxX;

    // Detect cross-eyed convergence (caret nestled near the bridge between the eyes).
    vec2 midDelta = vec2(animPx.x - middle.x, middle.y - animPx.y) / scale;
    float crossEyed = currValid ? exp(-dot(midDelta / vec2(0.85, 1.05), midDelta / vec2(0.85, 1.05))) : 0.0;

    // 2. Idle gaze: after ~2.2s without cursor movement, smoothly turn to look straight
    //    at the user, then alternate between curious random glances and eye contact.
    float idleStart = 2.2;
    float idleAge = max(0.0, age - idleStart);
    float idleSeed = floor(iTimeCursorChange * 5.0 + 1.0);
    float idleDirect = 0.0;
    vec2 idleGaze = computeIdleGaze(currValid ? idleAge : iTime, idleSeed, iTime, idleDirect);
    float idleBlend = currValid ? smoothstep(idleStart, idleStart + 0.32, age) : 1.0;

    vec2 gazeNorm = mix(vec2(sx, sy), idleGaze, idleBlend);
    vec2 pupilCenter = gazeNorm * (travel / scale);

    // Subtle startle widen on a sudden large caret jump.
    float startle = smoothstep(0.18, 0.55, jumpNorm) * sin(11.0 * min(age, 0.285)) * exp(-5.0 * age);
    float directContact = idleBlend * idleDirect;

    // 3. Organic blinking.
    float blink = computeBlink(iTime);

    // 4. Sculpted cartoon oval geometry.
    vec2 ovalRadii = vec2(1.0, 1.34);
    vec2 q = p / ovalRadii;
    float oval = length(q);

    // Hand-inked variable outline weight (slightly thicker across upper arch).
    float inkThick = mix(0.044, 0.062, smoothstep(-0.2, 0.85, q.y));
    float outerEdge = 1.0 + inkThick;
    float eyeMask = 1.0 - smoothstep(outerEdge - aa, outerEdge + aa, oval);
    float innerMask = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, oval);

    // Soft ambient socket drop-shadow behind the oval.
    vec2 shQ = (p - vec2(0.04, -0.06)) / (ovalRadii * 1.06);
    float dropShadow = 0.34 * (1.0 - smoothstep(0.88, 1.12, length(shQ)));

    // Palette harmonizes with both dark and light terminal themes while staying comfortable to read.
    float lightTheme = smoothstep(0.32, 0.76, dot(iBackgroundColor, vec3(0.21, 0.72, 0.07)));
    vec3 inkCol = mix(mix(iBackgroundColor * 0.38, vec3(0.035, 0.050, 0.065), 0.78),
                      vec3(0.12, 0.14, 0.16), lightTheme);
    vec3 scleraBright = mix(mix(iBackgroundColor, mix(iForegroundColor, vec3(0.82, 0.90, 0.90), 0.35), 0.52),
                            vec3(0.95, 0.96, 0.94), lightTheme);
    vec3 scleraShade  = mix(mix(iBackgroundColor, vec3(0.24, 0.33, 0.38), 0.42),
                            vec3(0.75, 0.79, 0.81), lightTheme);

    // Spherical 3D sclera shading (key light from upper-left).
    float dome = sqrt(max(0.0, 1.0 - dot(q, q)));
    vec3 nSclera = normalize(vec3(q.x * 0.85, q.y * 0.85, dome + 0.35));
    float lightSclera = clamp(0.55 + 0.45 * dot(nSclera, normalize(vec3(-0.35, 0.48, 0.80))), 0.0, 1.0);
    float rimAO = smoothstep(1.0, 0.62, oval);
    vec3 sclera = mix(scleraShade, scleraBright, 0.35 + 0.65 * lightSclera * (0.45 + 0.55 * rimAO));

    // 5. Layered cartoon iris & pupil with subtle 3D eyeball foreshortening.
    vec2 rel = p - pupilCenter;
    float gMag = length(gazeNorm);
    vec2 gDir = gMag > 1e-4 ? gazeNorm / gMag : vec2(1.0, 0.0);
    float squash = 1.0 / (1.0 - 0.16 * gMag * gMag);
    vec2 relForeshort = rel + gDir * (dot(rel, gDir) * (squash - 1.0));

    float irisR = 0.365;
    float rIris = length(relForeshort);
    float irisMask = 1.0 - smoothstep(irisR - aa, irisR + aa, rIris);

    if (irisMask > 0.001) {
        float rN = clamp(rIris / irisR, 0.0, 1.0);
        float ang = atan(relForeshort.y, relForeshort.x + 1e-5);

        // Rich cartoon iris: deep slate-teal upper arch, luminous aqua lower bounce crescent.
        vec3 irisDark = vec3(0.075, 0.19, 0.24);
        vec3 irisMid  = vec3(0.16, 0.42, 0.46);
        vec3 irisGlow = vec3(0.38, 0.72, 0.68);
        vec3 limbal   = vec3(0.04, 0.09, 0.12);

        float upperShade = smoothstep(0.55, -0.65, relForeshort.y / irisR);
        float streaks = 0.5 + 0.5 * cos(ang * 18.0 + 1.4 * sin(ang * 6.0));
        vec3 irisCol = mix(irisDark, irisMid, 0.30 + 0.70 * upperShade);
        irisCol = mix(irisCol, irisGlow, 0.58 * pow(upperShade, 2.2) * (0.65 + 0.35 * streaks) * smoothstep(0.35, 0.85, rN));
        irisCol *= 0.90 + 0.14 * streaks;

        // Crisp dark limbal ring around the outer edge of the iris.
        float limbalRing = smoothstep(0.76, 0.92, rN);
        irisCol = mix(irisCol, limbal, 0.88 * limbalRing);

        // Crisp jet-black pupil (subtly dilates on cross-eyed focus or direct eye contact!).
        float pupilR = 0.185 + 0.024 * clamp(crossEyed + directContact, 0.0, 1.0) - 0.015 * max(startle, 0.0);
        float pupilMask = 1.0 - smoothstep(pupilR - aa, pupilR + aa, rIris);
        irisCol = mix(irisCol, vec3(0.032, 0.045, 0.058), pupilMask);

        // Double cartoon catchlights (tilted primary bean + tiny crisp lower-right sparkle).
        vec2 g1 = rel - vec2(-0.115, 0.125);
        vec2 g1Rot = vec2(0.84 * g1.x - 0.54 * g1.y, 0.54 * g1.x + 0.84 * g1.y);
        float glint1 = 1.0 - smoothstep(0.088 - aa, 0.088 + aa, length(g1Rot / vec2(0.82, 1.16)));
        float glint2 = 1.0 - smoothstep(0.036 - aa, 0.036 + aa, length(rel - vec2(0.105, -0.105)));

        vec3 glintCol = mix(vec3(0.84, 0.93, 0.92), vec3(0.98, 0.99, 0.98), lightTheme);
        irisCol = mix(irisCol, glintCol, 0.86 * glint1);
        irisCol = mix(irisCol, glintCol, 0.65 * glint2);

        sclera = mix(sclera, irisCol, irisMask);
    }

    // 6. Eyelids & dynamic cast shadow across the upper eyeball.
    // Upper lid follows downward gaze slightly, widens slightly on startle, and meets
    // the lower lid seamlessly along a gentle curved lash seam when fully blinked.
    float lidFollow = 0.18 * max(0.0, -gazeNorm.y) + 0.04 * directContact - 0.08 * startle;
    float restTopY = 1.38 - lidFollow;
    float meetY = -0.32;
    float upperY = mix(restTopY, meetY, blink);
    float lowerY = mix(-1.44, meetY, blink);

    // Smooth cartoon eyelid curve: arches gently open at rest, curves into a soft
    // downward smile-arc as the lids meet!
    float domeCurve = 1.0 - q.x * q.x;
    float closedArc = -0.16 * domeCurve;
    float upperLidCurve = upperY + mix(0.14 * domeCurve, closedArc, smoothstep(0.25, 0.95, blink));
    float lowerLidCurve = lowerY + mix(-0.10 * domeCurve, closedArc, smoothstep(0.25, 0.95, blink));

    // Soft curved shadow cast by the upper lid onto the eyeball underneath.
    float lidShadowBand = smoothstep(upperLidCurve - 0.32, upperLidCurve + 0.04, p.y);
    sclera *= 1.0 - (0.24 + 0.10 * blink) * lidShadowBand;

    // Shaded cartoon eyelid dome.
    vec3 lidBase = mix(mix(iBackgroundColor, iForegroundColor, 0.17),
                       mix(iBackgroundColor, vec3(0.74, 0.73, 0.69), 0.75), lightTheme);
    vec3 lidHi   = mix(mix(iBackgroundColor, iForegroundColor, 0.30),
                       mix(iBackgroundColor, vec3(0.88, 0.86, 0.82), 0.80), lightTheme);
    vec3 lidCol  = mix(lidBase, lidHi, clamp(0.45 + 0.55 * lightSclera, 0.0, 1.0));

    float upperCover = smoothstep(upperLidCurve - aa, upperLidCurve + aa, p.y);
    float lowerCover = 1.0 - smoothstep(lowerLidCurve - aa, lowerLidCurve + aa, p.y);
    float lidMask = max(upperCover, lowerCover);

    // Hand-inked lash line along active eyelid edges; merges into one crisp seam when closed.
    float gapOpen = max(0.0, upperLidCurve - lowerLidCurve);
    float upperLash = (1.0 - smoothstep(0.0, 0.052 + aa, abs(p.y - upperLidCurve))) * smoothstep(0.01, 0.08, blink + lidFollow);
    float lowerLash = (1.0 - smoothstep(0.0, 0.032 + aa, abs(p.y - lowerLidCurve)))
                    * smoothstep(0.10, 0.28, blink) * smoothstep(0.04, 0.22, gapOpen);

    vec3 eyeInterior = mix(sclera, lidCol, lidMask);
    eyeInterior = mix(eyeInterior, inkCol, clamp(max(upperLash, lowerLash * 0.72), 0.0, 1.0));

    // Composite inked outer rim + eye interior.
    vec3 eyeArt = mix(inkCol, eyeInterior, innerMask);

    // 7. Expressive minimal cartoon eyebrow floating gently above each eye.
    float browLift = 0.14 * max(0.0, gazeNorm.y) + 0.10 * startle - 0.08 * crossEyed - 0.06 * blink;
    float browTilt = -0.10 * crossEyed + 0.04 * gazeNorm.x * side;
    vec2 bA = vec2(-0.56 * side, 1.56 + browLift + browTilt);
    vec2 bB = vec2( 0.58 * side, 1.50 + browLift - browTilt * 0.5);
    vec2 bp = p;
    float bx = clamp((bp.x - min(bA.x, bB.x)) / max(abs(bB.x - bA.x), 0.01), 0.0, 1.0);
    bp.y -= 0.09 * sin(3.14159265 * bx);
    float browD = sdSegment(bp, bA, bB);
    float browRad = 0.052 * (0.65 + 0.35 * sin(3.14159265 * bx));
    float browMask = 1.0 - smoothstep(browRad - aa, browRad + aa, browD);
    vec3 browCol = mix(mix(iBackgroundColor, iForegroundColor, 0.34),
                       vec3(0.24, 0.27, 0.30), lightTheme);

    // Final scene composition over terminal background.
    vec3 scene = iBackgroundColor;
    vec3 shCol = mix(vec3(0.02, 0.03, 0.04), vec3(0.55, 0.57, 0.58), lightTheme);
    scene = mix(scene, shCol, dropShadow * (lightTheme > 0.5 ? 0.32 : 0.70));
    scene = mix(scene, eyeArt, eyeMask);
    scene = mix(scene, browCol, browMask * 0.92);

    float totalOpacity = max(max(eyeMask, browMask * 0.92), dropShadow * 0.70);
    fragColor = vec4(blendBackground(terminal, fragCoord, scene, totalOpacity), terminal.a);
}
