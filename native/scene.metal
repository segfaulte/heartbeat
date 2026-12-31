// The look of every control. `kind` numbers match the K_ constants in src/scene.blood.
#include <metal_stdlib>
using namespace metal;
struct Inst { float4 rect; float4 color; float4 p; uint kind; uint state; uint2 pad; };
struct Env { float2 size; float scale; float time; float beat; float level; float2 mouse; float4 grey, r, g, b, party; };
struct V { float4 pos [[position]]; float2 px; float2 half_; float4 color [[flat]]; float4 p [[flat]]; uint kind [[flat]]; uint state [[flat]]; float2 at; float k [[flat]]; uint bits [[flat]]; };

static float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}
static float fbm(float2 p) { float a = .5, s = 0; for (int i = 0; i < 4; i++) { s += a * noise(p); p = p * 2.03 + 17.1; a *= .5; } return s; }
static float box(float2 p, float2 b, float r) { float2 q = abs(p) - b + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }
static float seg(float2 p, float2 a, float2 b) { float2 d = b - a; return length(p - a - d * saturate(dot(p - a, d) / dot(d, d))); }

vertex V vs(uint v [[vertex_id]], uint n [[instance_id]], const device Inst *in [[buffer(0)]], constant Env &e [[buffer(1)]]) {
    Inst i = in[n];
    float grow = i.kind == 13 || i.kind == 11 || i.kind == 4 || i.kind == 10 ? 0 : i.kind == 9 || i.kind == 14 || i.kind == 15 ? 16 : i.kind == 16 ? 24 : i.kind == 21 ? (i.state & 1 ? 5 : 2) : 12;
    float2 c = float2(v & 1, v >> 1) * 2 - 1, h = i.rect.zw * .5;
    // Pictures of the whole app are drawn at their real size and shrunk here; pad.x holds the scale.
    V o; o.k = i.pad.x ? i.pad.x / 65536. : 1; o.px = c * (h + grow); o.half_ = h; o.at = i.rect.xy + (h + o.px) * o.k;
    o.pos = float4(o.at / e.size * float2(2, -2) + float2(-1, 1), 0, 1);
    o.color = i.color; o.p = i.p; o.kind = i.kind; o.state = i.state; o.bits = i.pad.y; return o;
}

// Lights behind the controls. They follow the kick, the bass and the highs, and never flash.
static float3 party(float2 at, constant Env &e) {
    float a = e.size.x / e.size.y, kick = e.party.x, bass = e.party.y, high = e.party.z, t = e.time, turn = fract(e.beat);
    float2 u = at / e.size, q = float2((u.x - .5) * a, u.y);
    float3 one = .5 + .5 * cos(6.28318 * (t * .021 + float3(0, .33, .67))), two = .5 + .5 * cos(6.28318 * (t * .021 + .42 + float3(0, .33, .67)));
    float smoke = noise(q * 3 + float2(t * .12, -t * .2)) * .6 + noise(q * 7 - t * .15) * .4;
    float3 k = mix(one, two, u.x) * smoke * (.2 + .34 * bass) * (.45 + u.y);
    // Beams swing from the ceiling, wider and brighter with the bass.
    for (int i = 0; i < 6; i++) {
        float f = i / 5., x = (f - .5) * a * 1.1;
        float2 d = q - float2(x, -.08);
        float swing = sin(t * (.55 + .13 * i) + i * 1.9) * .75, far = length(d), off = abs(d.x - d.y * swing) / far;
        k += (i & 1 ? one : two) * exp(-off * (24 - 10 * bass) - far * .9) * (.34 + .85 * bass + .4 * high) * (.55 + .7 * smoke);
    }
    // Every kick sends a ring out from the floor.
    float r = length((q - float2(0, 1.02)) * float2(.8, 1)), ring = r - (.1 + turn * 1.15);
    k += mix(two, float3(1, .35, .45), .4) * exp(-abs(ring) * 13) * (1 - turn) * kick * 1.1;
    k += one * exp(-r * 2.1) * kick * .6;
    // Glitter for hats and leads.
    float2 cell = floor(at / 15), w = fract(at / 15) - .5;
    float s = hash(cell);
    k += (s > .5 ? one : float3(1)) * smoothstep(.16, .02, length(w - (hash(cell + 7) - .5) * .5)) * step(.955, s) * pow(.5 + .5 * sin(t * (2 + s * 3) + s * 90), 6.) * high * .8;
    return k;
}

// Results are premultiplied; colour with no alpha adds light.
static float4 draw(V v, constant Env &e, constant float *wave) {
    float2 p = v.px, h = v.half_; float3 c = v.color.rgb; float aa = .7 / (e.scale * v.k);
    #define COVER(d) saturate(.5 - (d) / (2 * aa))
    bool on = v.state & 1, hot = v.state & 2, third = v.state & 4;
    float up = -p.y / h.y;
    switch (v.kind) {
    case 13: { // desk: dark anodised metal with light falling from above
        float2 u = v.at / e.size;
        float grain = noise(float2(v.at.x * .35, v.at.y * 9)) * .5 + hash(v.at) * .5;
        float3 k = mix(float3(.105, .125, .14), float3(.05, .058, .066), u.y);
        k += float3(.05, .035, .015) * exp(-6 * length(u - float2(.42, -.1))) * (1 + e.level * 1.5);
        k += (grain - .5) * .014;
        if (e.party.w > .01) k = k * (1 - .35 * e.party.w) + party(v.at, e) * e.party.w;
        return float4(k, 1);
    }
    case 0: { // panel
        float d = box(p, h, v.p.x), m = COVER(d);
        float3 k = c * (1.02 + .14 * up) + (noise(float2(v.at.x * .5, v.at.y * 7)) - .5) * .012;
        k += .13 * smoothstep(1.6, 0., abs(d + .8)) * saturate(up * .7 + .35);
        k -= .05 * smoothstep(3., 0., -d) * saturate(-up);
        float sh = .55 * exp(-max(box(p - float2(0, 3), h, v.p.x), 0.) * .22);
        float glass = 1 - .46 * e.party.w; // the lights shine through
        return float4(k * m * glass, max(m * glass, sh * (1 - m)));
    }
    case 1: { // step pad: rubber that glows from inside
        float d = box(p, h, v.p.y), m = COVER(d), vel = v.p.x;
        float3 off = (third ? float3(.225, .25, .27) : float3(.165, .185, .2)) * (1 + .22 * up);
        off += hot ? .05 : 0; off += on ? .09 : 0;
        float core = exp(-dot(p / h, p / h) * 1.1);
        float3 lit = c * (.62 + .3 * vel) * (.78 + .25 * up) + c * core * .4 * vel + float3(1) * core * (on ? .55 : .1) * vel;
        float3 k = vel > 0 ? lit : off;
        k += .16 * smoothstep(1.4, 0., abs(d + 1.2)) * saturate(up);
        k *= 1 - .35 * smoothstep(2.5, 0., -d) * saturate(-up);
        float gl = vel * (on ? .75 : .2) * exp(-max(d, 0.) * .3);
        return float4(k * m + c * gl * (1 - m), max(m, .45 * (1 - m) * exp(-max(box(p - float2(0, 1.5), h, v.p.y), 0.) * .8)));
    }
    case 2: { // knob: machined cap, lit arc
        float R = h.x, r = length(p), a = atan2(p.x, -p.y), lim = 2.36;
        float val = v.p.x, at = mix(-lim, lim, val), from = v.p.y > .5 ? 0. : -lim;
        float lo = min(from, at), hi = max(from, at);
        float ring = smoothstep(aa, -aa, abs(r - R * .9) - R * .055);
        float track = ring * step(abs(a), lim), arc = ring * smoothstep(-.02, .02, a - lo) * smoothstep(-.02, .02, hi - a);
        float cap = COVER(r - R * .7), side = COVER(r - R * .76);
        float3 k = float3(.02) * side;
        float spin = pow(abs(cos(a * 1. + .6)), 10.) * .3 + pow(abs(cos(a - 1.1)), 18.) * .16;
        float3 metal = float3(.2, .22, .24) * (1.05 - p.y / R * .55) + spin * (.35 + .65 * r / (R * .7)) + (hash(float2(floor(r * 3), 1)) - .5) * .02;
        metal += .2 * smoothstep(1.3, 0., abs(r - R * .68)) * saturate(-p.y / R + .3);
        k = mix(k, metal + (hot ? .05 : 0), cap);
        float2 dir = float2(sin(at), -cos(at));
        float tick = smoothstep(aa, -aa, seg(p, dir * R * .3, dir * R * .58) - R * .045);
        k = mix(k, mix(float3(1), c, .55) * 1.05, tick);
        float glow = exp(-abs(r - R * .9) * (hot ? .32 : .5)) * smoothstep(-.12, .05, a - lo) * smoothstep(-.12, .05, hi - a) * (.3 + (hot ? .25 : 0)) * (1 - side);
        float alpha = max(max(side, track * .75), .5 * (1 - side) * exp(-max(length(p - float2(0, R * .12)) - R * .76, 0.) * .3));
        k = k * side + float3(.03) * track * (1 - arc);
        k = mix(k, c * 1.05, arc);
        return float4(k + c * glow, max(alpha, arc));
    }
    case 3: { // glass display; with p.x set it shows the live output
        float d = box(p, h, 6), m = COVER(d);
        float3 k = float3(.018, .022, .024) + c * .035 * (1 + up * .4);
        k += c * .02 * step(.5, fract(v.at.y * .5));
        if (v.p.x > .5) {
            float fx = saturate((p.x + h.x) / (2 * h.x)) * 255, i = floor(fx);
            float win = smoothstep(0., .08, fx / 255) * smoothstep(1., .92, fx / 255);
            float a = wave[int(i)], b = wave[min(int(i) + 1, 255)];
            float y = -mix(a, b, fract(fx)) * h.y * .95 * win, sl = abs(b - a) * h.y * 255 / (2 * h.x);
            float q = abs(p.y - y) / sqrt(1 + sl * sl);
            k += c * (smoothstep(1.5, .2, q) + .5 * exp(-q * .22)) + smoothstep(.9, 0., q) * .35;
            k += c * .05 * step(.96, fract((p.x + h.x) / 24)) + c * .04 * smoothstep(1., 0., abs(p.y));
        }
        k += .07 * smoothstep(.2, 1., up) * (1 - .6 * saturate(p.x / h.x));
        k *= .55 + .45 * smoothstep(0., 5., -d);
        k += .11 * smoothstep(1.4, 0., abs(d)) * saturate(-up);
        return float4(k * m, m);
    }
    case 4: { // timeline cell
        float d = box(p, h, v.p.x), m = COVER(d);
        float3 k = (on ? float3(.115, .132, .145) : float3(.085, .098, .108)) + c * (third ? .05 : .018) + (hot ? c * .06 + .03 : 0);
        float glass = 1 - .5 * e.party.w;
        return float4(k * m * glass, m * glass);
    }
    case 5: { // piano-roll note
        float d = box(p, h, v.p.y), m = COVER(d), vel = v.p.x;
        float3 k = c * (.5 + .45 * vel) * (.9 + .22 * up) + (on ? .35 : 0);
        k += .22 * smoothstep(1.3, 0., abs(d + 1.)) * saturate(up);
        k *= mix(1., .72, smoothstep(6., 4.5, h.x - p.x));
        float gl = (on ? .7 : .1) * exp(-max(d, 0.) * .32);
        return float4(k * m + c * gl * (1 - m), m);
    }
    case 6: { // button; p.y draws play (1) or stop (2)
        float d = box(p, h, v.p.x), m = COVER(d); float press = third ? -1 : 1;
        float3 k = on ? c * (.9 + .12 * up) : float3(.2, .225, .245) * (1 + .18 * up * press) + c * .025;
        k += hot ? .045 : 0;
        k += .15 * smoothstep(1.3, 0., abs(d + 1.)) * saturate(up * press);
        if (v.p.y > .5) {
            float g;
            if (v.p.y > 3.5) { // round and round
                float2 q = float2(abs(p.x), p.y); float r = box(p, float2(9, 5.5), 5.5);
                g = abs(r) - .9;
                g = max(g, -box(p - float2(2.5, -5.5), float2(3.2, 3), 0)); // a break for the arrow head
                float2 a = p - float2(3, -5.5);
                g = min(g, max(abs(a.y) * .8 + a.x * .6 - 2.4, -a.x - .2)); (void)q;
            } else if (v.p.y > 2.5) { // on from start to end
                float2 a = p - float2(4.5, 0);
                g = min(seg(p, float2(-9, 0), float2(5, 0)) - .9, max(abs(a.y) * .8 + a.x * .6 - 2.6, -a.x - .2));
                g = min(g, min(seg(p, float2(-10, -5), float2(-10, 5)), seg(p, float2(10, -5), float2(10, 5))) - .9);
            } else g = v.p.y > 1.5 ? box(p, float2(6.5), 1.5) : max(abs(p.y) * .87 + (p.x + 0.) * .5 - 5., -p.x - 5.5);
            k = mix(k, on ? float3(.06, .09, .05) : c, COVER(g));
        }
        float gl = on ? .3 * exp(-max(d, 0.) * .35) : 0;
        float sh = .5 * exp(-max(box(p - float2(0, 1.5), h, v.p.x), 0.) * .7);
        return float4(k * m + c * gl * (1 - m), max(m, sh * (1 - m)));
    }
    case 7: { // meter
        float d = box(p, h, 2), m = COVER(d), y = (up + 1) * .5;
        float cell = step(.28, fract(y * h.y * .5)), l = step(y, v.p.x);
        float3 k = float3(.03) + cell * mix(c * .1, mix(c, float3(1, .35, .2), smoothstep(.75, .95, y)), l);
        return float4(k * m + c * v.p.x * .25 * exp(-max(d, 0.) * .4) * (1 - m), m);
    }
    case 8: { // instrument face: slow liquid light that answers the sound
        float d = box(p, h, 10), m = COVER(d); float t = e.time * .12 + v.p.y * 7;
        float2 u = p / h.y * 1.15;
        float2 w = float2(fbm(u * 1.6 + t), fbm(u * 1.6 - t + 9)) - .5;
        float n = fbm(u * (1.3 + v.p.w * 1.2) + w * (1.6 + v.p.z * 1.4) + float2(0, t));
        float band = pow(1 - abs(sin((n * 3.4 + u.y * .5) * 3.14159)), 5.);
        float3 k = mix(float3(.055, .066, .076), c * .3, smoothstep(.3, .75, n));
        k += c * band * (.16 + v.p.x * .8);
        k += c * .5 * v.p.x * exp(-dot(u, u) * .9);
        k *= .8 + .25 * up; k = mix(k, float3(.05, .06, .068), .28);
        k += (hash(v.at) - .5) * .018;
        k += .2 * smoothstep(1.5, 0., abs(d + .8)) * saturate(up * .6 + .4);
        if (on) for (int i = 0; i < 6; i++) { // strings behind the dials of a plucked instrument
            float sx = (i - 2.5) * h.x * .27, sag = sin(e.time * (31 + i * 5)) * v.p.x * 2.6 * cos(p.y / h.y * 1.5708);
            float q = abs(p.x - sx - sag), wd = 1.25 - i * .13;
            k = mix(k, mix(float3(.42, .4, .37), c, .35) * (.75 + .35 * sin(p.y * 1.9)) + v.p.x * .3, smoothstep(wd, wd * .3, q) * .55);
        }
        if (hot) { // a horn: the bell seen from the front, lit by the sound
            float2 q = p - float2(h.x * .42, h.y * .5); float r = length(q) / h.x;
            float rim = 0; for (int i = 0; i < 5; i++) rim += smoothstep(.011, .001, abs(r - (.16 + i * .15 + sin(e.time * 9 + i) * .004 * v.p.x)));
            float shine = .55 + .45 * sin(atan2(q.y, q.x) * 3 + r * 5 + e.time * .25);
            float3 brass = mix(float3(1, .72, .32), c, .35);
            k += brass * (rim * .16 * shine + .16 * exp(-r * 3.2) * shine) * (.6 + 1.6 * v.p.x) * smoothstep(1.35, .5, r);
        }
        for (int i = 0; i < 4; i++) { // corner screws
            float2 q = p - (h - 9) * float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1); float s = length(q);
            k = mix(k, float3(.34, .36, .37) * (1 - q.y * .12) * (abs(q.x * .8 + q.y * .6) < .6 ? .3 : 1.), COVER(s - 3.2));
        }
        float sh = .55 * exp(-max(box(p - float2(0, 3), h, 10), 0.) * .22);
        return float4(k * m, max(m, sh * (1 - m)));
    }
    case 9: { // playhead
        float dx = abs(p.x), in_ = smoothstep(h.y + 2, h.y - 6, abs(p.y));
        return float4(float3(1, .93, .8) * (smoothstep(1.3, .5, dx) + .3 * exp(-dx * .3)) * in_, smoothstep(1.3, .5, dx) * in_);
    }
    case 10: { // piano key; colour marks notes in the scale
        bool blk = v.p.x > .5; float edge = smoothstep(h.y, h.y - 1.2, abs(p.y));
        float3 k = blk ? float3(.09, .1, .11) * (1.2 + up * .5) : float3(.8, .78, .73) * (.94 + up * .06);
        if (blk && p.x > h.x * .3) k = float3(.72, .7, .66) * .9;
        k = mix(k, k * .55, 1 - edge); if (on) k = mix(k, c + .15, .75);
        if (dot(c, c) > .01) k = mix(k, c, COVER(box(p - float2(-h.x + 3, 0), float2(1.6, h.y - 1.5), 1)));
        return float4(k, 1);
    }
    case 14: { // the conversation: aurora over deep water; p.y is 1 while the AI writes
        float d = box(p, h, 14), m = COVER(d), busy = v.p.y, t = e.time * (.05 + .16 * busy);
        float2 u = p / h.x; u.y *= .62;
        float2 w = float2(fbm(u * 1.3 + t), fbm(u * 1.3 - t * .8 + 5)) - .5;
        float n = fbm(u * 1.1 + w * 1.9 + float2(0, -t)), q = fbm(u * 2.3 - w * 1.4 + 11 + t * .6);
        float3 sea = float3(.02, .1, .12), teal = float3(.07, .52, .5), rose = float3(.78, .28, .36), gold = float3(1., .62, .26);
        float3 k = mix(sea, teal, smoothstep(.36, .78, n));
        k = mix(k, rose * .75, smoothstep(.5, .82, q) * smoothstep(-.7, .9, u.y * 1.2 + .25) * .75);
        float vein = pow(1 - abs(sin((n * 2.6 + q * 1.1) * 3.14159)), 9.);
        k += mix(teal, gold, smoothstep(-.8, .8, u.y)) * vein * (.16 + v.p.x * .7 + busy * .28);
        k *= .62 + .3 * smoothstep(-1., 1., p.y / h.y) + v.p.x * .25;
        k *= 1 - v.p.z * .62 * smoothstep(-1., -.72, -abs(p.y) / h.y); // calmer behind words
        k *= 1 - .45 * exp(-max(0., h.y - abs(p.y)) * .012) * (p.y < 0 ? 1. : .2);
        k += (hash(v.at) - .5) * .016;
        k += .22 * smoothstep(1.5, 0., abs(d + .8)) * saturate(up * .5 + .5);
        float gl = (.1 + .25 * busy + v.p.x * .25) * exp(-max(d, 0.) * .28);
        return float4(k * m + teal * gl * (1 - m), max(m, .5 * (1 - m) * exp(-max(d, 0.) * .3)));
    }
    case 15: { // prompt: dark glass inside a ring of moving light
        float d = box(p, h, 13), m = COVER(d), t = e.time * (v.p.x > .5 ? 2.4 : .5);
        float a = atan2(p.y * h.x / h.y, p.x) / 6.28318;
        float3 ring = .55 + .45 * cos(6.28318 * (a + t * .16) + float3(2.6, .3, -.4));
        ring = mix(ring, c, .45);
        float run = .55 + .45 * sin(6.28318 * (a * 1. - t * .3));
        float3 k = float3(.022, .035, .04) + ring * .05 * exp(d * .12);
        k = mix(k, ring * (.75 + .5 * run), smoothstep(1.7, .6, abs(d + 1.1)));
        float gl = (hot ? .5 : .34) * (.6 + .4 * run) * exp(-max(d, 0.) * .3);
        return float4(k * m + ring * gl * (1 - m), m);
    }
    case 16: { // card floating over everything
        float d = box(p, h, 14), m = COVER(d);
        float n = fbm(p * .012 + e.time * .07);
        float3 k = mix(float3(.045, .075, .085), float3(.06, .2, .2), smoothstep(.3, .8, n)) * (1 + .15 * up);
        k += .3 * smoothstep(1.5, 0., abs(d + .8)) * saturate(up * .4 + .6);
        return float4(k * m, max(m, .8 * (1 - m) * exp(-max(box(p - float2(0, 4), h, 14), 0.) * .16)));
    }
    case 17: { // an effect at work. p: first two dials and the level; state is its kind
        float d = box(p, h, 8), m = COVER(d), A = v.p.x, B = v.p.y, L = v.p.z, t = e.time; uint kind = v.state;
        float2 u = p / h.y; float X = h.x / h.y, x = (p.x + h.x) / (2 * h.x), pi = 3.14159, tau = 6.28318;
        float y = 9, ink = 0, body = 0; // a curve, extra light, and a soft fill
        float wv = sin(u.x * 5 - t * 3) * .5;
        switch (kind) {
        case 1: { float c0 = .5 + .3 * sin(t * (1 + B * 3)); y = .55 - .95 * exp(-pow((x - c0) * 7, 2.)); body = exp(-pow((x - c0) * 7, 2.)); break; }
        case 2: y = sin(u.x * 6 - t * 3) * .28 - .25; ink = smoothstep(.06, .02, abs(u.y - .4 - sign(sin(u.x * 3 - t * 1.5)) * .22)) * (.3 + A * .7); break;
        case 3: y = clamp(wv * (2 + A * 14), -.55, .55); body = .25; break;
        case 4: ink = pow(.5 + .5 * sin(length(u - float2(sin(t * .5) * .4, 0)) * (7 + A * 9) - t * (1 + B * 4)), 6.) * .7; break;
        case 5: for (int i = 0; i < 4; i++) ink += smoothstep(.05, .01, abs(u.y - sin(u.x * 3 - t * 1.6 + i * (.3 + A)) * .45)) * (.75 - i * .15); break;
        case 6: { float s = fract(x * (3 + B * 8) - t * .5); y = s < .55 ? -.45 : .45; body = s < .55 ? .5 : 0; break; }
        case 7: y = -tanh(wv * (2 + A * 5)) * .55; body = .5 * exp(-dot(u, u) * .9) * (.4 + A); break;
        case 8: for (int i = 0; i < 2; i++) { float2 q = u - float2((i * 2 - 1) * X * .42, .12); float r = length(q), a = atan2(q.y, q.x) + t * 1.4;
                ink += smoothstep(.05, .01, abs(r - .5)) + smoothstep(.05, .01, abs(r - .15)) + smoothstep(.3, .9, cos(a * 3)) * step(.18, r) * step(r, .36) * .7; } break;
        case 9: { float n = 5 + (1 - A) * 14, q = 3 + (1 - B) * 6; float fx = (floor(x * n) + .5) / n; y = round(sin(fx * 11 - floor(t * 5) * .3) * .5 * q) / q; body = .15 * step(.7, hash(floor(u * 7 + floor(t * 6)))); break; }
        case 10: { float r = length(u), a = atan2(u.y, u.x) - t * (A > .5 ? 9. : 1.6); ink = smoothstep(.05, .01, abs(r - .74)) + smoothstep(.5, 1., cos(a)) * smoothstep(.8, .1, r); break; }
        case 11: case 12: case 13: { float w = exp2((x - A) * 9), q = 1.42 - B * 1.32, den = sqrt((1 - w * w) * (1 - w * w) + q * q * w * w);
                float g = kind == 11 ? 1 / den : kind == 12 ? w * w / den : w * (.5 + q * .5) / den; y = .1 - clamp(log2(max(g, .001)) * .16, -1.2, .8); body = .4 * step(y, u.y); break; }
        case 14: { float s = x * 6 - fract(t * .7) * 0; float k = floor(s), f = fract(s) - .5; float big = pow(.35 + A * .5, k * .55) * .8; ink = smoothstep(.09, .04, abs(f)) * smoothstep(big, big - .08, abs(u.y)) * (.35 + .65 * smoothstep(1., 0., abs(fract(t * .5) * 7 - k - .5))); break; }
        case 15: { float2 q = u - float2(-X * .1, .25); float r = length(q) * (2.4 - B * 1.5); ink = pow(.5 + .5 * cos(r * 9 - t * 2.2), 8.) * exp(-r * .8) * (.4 + A); body = .3 * exp(-r); break; }
        case 16: { float s = fract(x * 3 - 0. + 0.); float g = min(s / .8, 1.); y = .55 - 1.05 * (1 - A * (1 - g * g * (3 - 2 * g))); body = .4 * step(y, u.y) * (.6 + .4 * smoothstep(.3, 0., fract(e.beat))); break; }
        case 17: ink = pow(.5 + .5 * sin(u.x * (6 + 5 * sin(t * (.4 + B * 2))) + u.y * 1.6), 7.) * .8; break;
        case 18: { float s = abs(sin(u.x * 7 + 1) * sin(u.x * 2.3)), g = mix(s, .5, A * .85); ink = smoothstep(g * .75 + .03, g * .75 - .03, abs(u.y)) * .55; body = smoothstep(.03, .0, abs(abs(u.y) - .72)) * .7; break; }
        case 19: ink = pow(abs(sin(u.x * (4 + A * 9) + t * 2) * sin(u.y * (4 + A * 9) - t * 1.4)), 3.) * .9; break;
        case 20: { float o = .12 + .5 * (.5 + .5 * sin(t * 2.6)) * (.4 + B * .6); float q = length(u / float2(.95 - A * .45, o + .08)); ink = smoothstep(.13, .03, abs(q - 1)) + smoothstep(1., .2, q) * .35; break; }
        case 21: { float k = floor(x * 3), f = fract(x * 3) - .5, g = k < 1 ? A : k < 2 ? B : .5; ink = smoothstep(.34, .3, abs(f)) * step((.5 - g) * 1.3, u.y) * step(u.y, .72) * .55; break; }
        case 22: { float a = abs(u.x) - .1; for (int i = 0; i < 5; i++) ink += smoothstep(.045, .01, abs(abs(u.y) - a * (.15 + i * .2) * (.3 + A))) * .5; ink *= smoothstep(X, .1, abs(u.x)) * 1.2; break; }
        case 23: { float k = floor(x * 7); y = (A > .5 ? 1 : -1) * (.5 - k / 6.); body = smoothstep(.1, 0., abs(u.y - y)) * .4; break; }
        case 24: { float k = floor(x * 12), n = floor(2 + B * 3); ink = smoothstep(.45, .35, abs(fract(x * 12) - .5)) * smoothstep(.02, 0., abs(u.y) - (.2 + .5 * hash(float2(fmod(k, n), 3)))) * (.3 + .6 * step(1 - A * .8 - .1, x)); break; }
        }
        float slope = y < 8 && kind != 6 && kind != 9 && kind != 16 && kind != 23 ? min(abs(dfdx(y)) / max(abs(dfdx(u.x)), 1e-4), 40.) : 0., near = abs(u.y - y) / sqrt(1 + slope * slope);
        float3 k = float3(.03, .037, .043) + c * (.05 + .05 * up);
        k += c * (body * (.35 + .6 * L) + ink * (.42 + .65 * L));
        k += (c * smoothstep(.09, .02, near) + .3 * smoothstep(.04, 0., near)) * (.6 + .6 * L) + c * .3 * exp(-near * 9) * (.5 + L);
        k *= 1 - .5 * smoothstep(-.45, -1., u.y); // darker behind the name
        k *= .6 + .4 * smoothstep(0., 6., -d);
        k = mix(float3(.07, .08, .088), k, .35 + .65 * v.color.a);
        k += .1 * smoothstep(1.4, 0., abs(d + .8)) * saturate(up * .7 + .3);
        return float4(k * m, m);
    }
    case 18: { // a setting of the whole song: tempo, groove, key, color, room or style
        float d = box(p, h, 9), m = COVER(d), A = v.p.x, B = v.p.y, L = v.p.z, D = v.p.w, t = e.time, tau = 6.28318; uint which = v.state & 15;
        float2 u = p / h.y; float r = length(u), a = atan2(u.x, -u.y);
        float3 k = float3(.028, .036, .042) + c * .05 * (1 + up);
        if (which == 0) { // a pendulum that keeps the song's time
            float sw = sin(t * A * B * tau) * .62; float2 tip = float2(sin(sw), -cos(sw)) * 1.35 + float2(0, .72);
            k += c * smoothstep(.07, .02, seg(u, float2(0, .72), tip)) + c * smoothstep(.17, .1, length(u - mix(float2(0, .72), tip, .72)));
            k += c * .45 * smoothstep(.05, .01, abs(length(u - float2(0, .72)) - 1.38)) * step(abs(atan2(u.x, .72 - u.y)), .75) * step(.4, fract(a * 9));
            k += c * .3 * exp(-length(u - tip) * 4) * (1 + L);
        } else if (which == 1) { // eight steps, the even ones late
            float now = fract(t * .5) * 8;
            for (int i = 0; i < 8; i++) { float late = i & 1 ? A * .12 : 0; float w = (i + late) / 8. * tau; float wob = D * .16 * (hash(float2(i, 7)) - .5) * 2;
                float2 q = u - float2(sin(w), -cos(w)) * (.66 + wob - B * .1 * (i & 1)); float hit = exp(-fract((now - i - late + 8) / 8) * 9);
                k += c * smoothstep(.02, -.02, length(q) - (i & 1 ? .085 : .13)) * (.45 + hit) + c * .5 * hit * exp(-length(q) * 6) * (.4 + L); }
            k += c * .16 * smoothstep(.03, 0., abs(r - .66));
        } else if (which == 2) { // a bar of kick, snare and hats, each a ring of sixteenths, and a hand going round
            float s = fract(a / tau + 1 + 1. / 32) * 16; int n = int(s); float gap = abs(fract(s) - .5), turn = fract(t * .5) * 16, lag = fract((turn - n) / 16) * 16;
            int rows[3] = { int(A + .5), int(B + .5), int(D + .5) }; bool any = rows[0] | rows[1] | rows[2];
            for (int i = 0; i < 3; i++) { float R = .84 - i * .235, ring = smoothstep(.02, -.02, abs(r - R) - .085) * smoothstep(.46, .4, gap); bool on = (rows[i] >> n) & 1;
                float3 cc = i == 0 ? c : i == 1 ? mix(c, float3(1), .45) : c.zxy * .9; k += ring * (on ? cc * (.62 + .9 * exp(-lag * .9) * L) : float3(.05, .058, .066)); }
            k += any ? c * .35 * L * smoothstep(.95, .2, r) * exp(-abs(fract(a / tau + 1 - turn / 16 + .5) - .5) * 60) : float3(0);
        } else if (which == 3) { // light through colored glass
            float2 q = u + .35 * float2(sin(t * .5 + u.y * 2.4), cos(t * .43 + u.x * 2.1)); float n = fbm(q * 1.7 + A), s = A * .37;
            float3 one = .55 + .45 * cos(tau * (float3(0, .33, .67) + s)), two = .55 + .45 * cos(tau * (float3(.15, .5, .8) + s * 1.7 + .3));
            float3 g = A > 0 ? mix(one, two, smoothstep(.3, .7, n)) : float3(.62, .68, .7) * (.6 + .5 * n);
            float disc = smoothstep(.03, -.03, r - .82); k += disc * g * (.35 + .75 * n) * (.75 + .35 * L) + g * .2 * exp(-max(r - .8, 0.) * 5);
            k += disc * .35 * smoothstep(.5, 0., length(u + float2(.3, .35)));
        } else if (which == 4) { // rooms inside rooms
            float deep = .3 + D * .62;
            for (int i = 0; i < 6; i++) { float z = pow(deep, float(i) * .62 + fract(t * .12 * (1 + L))); float2 q = abs(u) - float2(.86, .72) * z; float bx = abs(max(q.x, q.y)); k += c * smoothstep(.035, .008, bx) * (.25 + .75 * z); }
            float duck = 1 - A * exp(-fract(t) * 3.5); k += c * .7 * smoothstep(.02, -.02, r - .16 * (.4 + duck * .8)) + c * .3 * exp(-r * 4);
        } else { // a kaleidoscope: every style folds the light its own way
            float n = 3 + fmod(A * 3 + 2, 7.), w = abs(fract(a / tau * n + t * .03) - .5) * 2; float2 q = float2(cos(w * 1.5), sin(w * 1.5)) * r;
            float f = fbm(q * (2.4 + fmod(A, 3.)) + float2(t * .18, A * 3)); float3 two = .55 + .45 * cos(tau * (float3(0, .33, .67) + A * .13));
            k += mix(c, two, smoothstep(.2, .8, w)) * pow(1 - abs(sin(f * 9 + r * 3)), 2.5) * smoothstep(1.05, .3, r) * (1 + .6 * L);
        }
        k *= .65 + .35 * smoothstep(0., 6., -d);
        return float4(k * m, m);
    }
    case 11: { float m = COVER(box(p, h, v.p.x)) * v.color.a; if (v.p.x <= 0) m = v.color.a; return float4(c * m, m); }
    case 12: { // selection
        float d = box(p, h, v.p.x), l = smoothstep(1.4, .4, abs(d));
        float g = .22 * exp(-abs(d) * .35), in_ = COVER(d) * .07;
        return float4(c * (l + g + in_), l);
    }
    case 19: { // a heart that beats with the kick; p.y is 0 when the party is off
        float size = .74 + .2 * v.p.x;
        float2 q = p / (h.x * size) * .62; q.y = .52 - q.y; q.x = abs(q.x);
        float d = q.x + q.y > 1 ? length(q - float2(.25, .75)) - .35355 : sqrt(min(dot(q - float2(0, 1), q - float2(0, 1)), dot(q - .5 * max(q.x + q.y, 0.), q - .5 * max(q.x + q.y, 0.)))) * sign(q.x - q.y);
        float px = d * h.x * size / .62, m = COVER(px), lit = v.p.y;
        float3 k = mix(float3(.32, .35, .37), c, lit) * (.8 + .35 * up + .35 * v.p.x * lit);
        k += .35 * smoothstep(.2, 0., length(q - float2(.3, .85))) * lit;
        return float4(k * m + c * lit * (.12 + .6 * v.p.x) * exp(-max(px, 0.) * .3) * (1 - m), m);
    }
    case 20: { // the heart monitor. p: where the light is, the kick, and whether it plays; bits: kicks, state: snares
        float d = box(p, h, 10), m = COVER(d), x = (p.x + h.x) / (2 * h.x), unit = 2 * h.x / 32, px = 1 / e.scale, y[3];
        for (int k = 0; k < 3; k++) {
            float q = (p.x + h.x + (k - 1) * px) / unit; y[k] = 0;
            int lo = max(int(q) - 3, 0), hi = min(int(q) + 1, 31);
            if (!((v.bits | v.state) >> uint(lo) & 31u)) continue;
            for (int i = lo; i <= hi; i++) {
                bool kick = v.bits >> uint(i) & 1, snare = v.state >> uint(i) & 1;
                if (!kick && !snare) continue;
                float t = (q - i - .35) * min(unit, 14.) / 14;
                float4 g = kick ? (t - float4(.05, .34, -.28, 1.15)) * float4(6.5, 7, 7, 2.6) : float4((t - .1) * 6, (t - .4) * 6, 9, 9);
                y[k] += dot(exp(-g * g), kick ? float4(1, -.42, -.16, .2) : float4(.34, -.2, 0, 0));
            }
        }
        float amp = h.y * .5, at = h.y * .1 - y[1] * amp, slope = (y[2] - y[0]) * amp / (2 * px), near = abs(p.y - at) / sqrt(1 + slope * slope);
        float age = fract(v.p.x - x + 1), fresh = exp(-age * 2.6) * smoothstep(1., .93, age), live = .55 + .45 * v.p.z;
        float3 k = float3(.012, .02, .023) + c * .03 * (1 + up);
        float2 g = abs(fract(float2(x * 32, p.y / unit * .5 + .5) ) - .5);
        k += c * .045 * max(smoothstep(.47, .5, g.x), smoothstep(.47, .5, g.y)) + c * .05 * smoothstep(.485, .5, abs(fract(x * 8) - .5));
        k += c * exp(-length(float2((x - v.p.x) * h.x * .018, (p.y - at) * .02)) * 2.2) * (.1 + .4 * v.p.y) * live;
        k += (c * smoothstep(1.7, .5, near) * 1.15 + float3(.75) * smoothstep(1., .1, near) * fresh + c * .5 * exp(-near * .2) * fresh) * (.13 + fresh) * live;
        float dot_ = length(float2((x - v.p.x) * 2 * h.x, p.y - at));
        k += (c + .5) * smoothstep(3.6, 2., dot_) + c * .9 * exp(-dot_ * .16) * (.5 + v.p.y);
        k *= .55 + .45 * smoothstep(0., 8., -d);
        k += .13 * smoothstep(1.4, 0., abs(d + .7)) * saturate(up * .6 + .5);
        float gl = (.08 + .34 * v.p.y) * exp(-max(d, 0.) * .3);
        return float4(k * m + c * gl * (1 - m), m);
    }
    case 21: { // a note in the song view, brighter while it sounds
        float d = box(p, h, min(v.p.x, min(h.x, h.y))), m = COVER(d), a = v.color.a;
        float3 k = c * (.72 + .3 * v.p.y) * (1 + .2 * up) + .1 * saturate(up);
        k = mix(k, min(c * .6 + .55, 1.), on ? .85 : 0.);
        float gl = (on ? .75 : .16) * exp(-max(d, 0.) * (on ? .5 : .9)) * a;
        return float4(k * m * a + c * gl * (1 - m) * smoothstep(on ? 5. : 2., on ? 3. : .5, d), m * a);
    }
    case 22: { // an effect to play. p: held, the kick, which one, and whether it can be played now
        float d = box(p, h, 9), m = COVER(d), lit = v.p.x, wake = max(v.p.w, lit), t = e.time * (wake > .5 ? 1. : .0), X = h.x / h.y;
        int kind = int(v.p.z + .5);
        bool big = h.y > 18; float2 u = p / h.y; if (big) { u = (u + float2(0, .3)) * 1.6; X *= 1.4; } else { u = (u - float2(X * .52, 0)) * 1.25; X *= .54; } float2 g = u; float x = saturate((u.x + X) / (2 * X)), inside_ = step(abs(u.x), X), ink = 0, y = 9, n = floor(X * 5 + 1), f = fract(x * n) - .5, c0 = floor(x * n), bar = smoothstep(.36, .26, abs(f));
        if (kind == 0) { float q = fract(x * 4 - t * .0), a = exp(-q * 3.2); ink = smoothstep(.38, .28, abs(fract(x * n) - .5)) * smoothstep(a * .62 + .03, a * .62 - .03, abs(u.y)); ink *= .55 + .45 * step(fract(t * 2), .5 + q * .5); }
        else if (kind == 1) { float q = fract(x * 5 - t * .8); ink = smoothstep(.52, .48, q) * smoothstep(.52, .46, abs(u.y)); }
        else if (kind == 2) { float q = 5, xx = (floor(x * n) + .5) / n; y = round(sin(xx * 9 + floor(t * 6) * .5) * .5 * q) / q; ink = bar * smoothstep(0., .04, u.y - y) * step(u.y, .6) * .5; }
        else if (kind == 3) { y = x < .42 ? sin(x * 60 + t * 9) * .5 * smoothstep(0., .12, x) : 0; ink = smoothstep(.04, .0, abs(x - .42) * X) * step(abs(u.y), .6); if (x > .42) y = fract(x * n) < .5 ? 0 : 9; }
        else if (kind == 4 || kind == 5) { float q = kind == 4 ? x : 1 - x, k = .5 + .06 * sin(t * 2); y = -.35 + smoothstep(k - .05, k + .28, q) * .95 - .22 * exp(-pow((q - k) * 9, 2.)); ink = bar * step(y, u.y) * step(u.y, .62) * .55; }
        else if (kind == 6) { float s = x * 6, k0 = floor(s), a = pow(.68, k0) * .62; ink = smoothstep(.16, .08, abs(fract(s) - .4)) * smoothstep(a + .02, a - .02, abs(u.y)) * (.5 + .7 * smoothstep(1., 0., abs(fract(t * .5) * 8 - k0 - .5))); }
        else if (kind == 7) { for (int i = 0; i < 2; i++) { float2 q = u - float2((i * 2 - 1) * .62, 0); float r = length(q), a = atan2(q.y, q.x) + t * 2 - .9 * sin(t * 2); ink += smoothstep(.07, .03, abs(r - .5)) + smoothstep(.16, .1, r) + smoothstep(.55, .85, cos(a * 3)) * step(.2, r) * step(r, .4) * .8; } ink += smoothstep(.07, .03, abs(u.y - .5)) * step(abs(u.x), .62); }
        else if (kind == 8) { float a = .15 + .5 * hash(float2(c0, 3)); ink = bar * smoothstep(a + .03, a - .03, abs(u.y)) * step(.3, hash(float2(c0, 9))) * (.55 + .6 * smoothstep(1.5, 0., abs(fract(t * .8) * n - c0))); }
        else if (kind == 9) { float a = .06 + .56 * x * x; ink = smoothstep(.4, .28, abs(fract(x * n * 1.6) - .5)) * smoothstep(a + .02, a - .02, abs(u.y)) * (.45 + .65 * x); }
        else if (kind == 10) { float a = x * 1.1; ink = step(.55 - a, u.y) * step(u.y, .58) * (.12 + .75 * x) * (.55 + .45 * sin((u.x * 5 - u.y * 5) * 2 - t * 7)); y = .55 - a; }
        else { float r = length(u), a = atan2(u.y, u.x), q = fract(t * .9); ink = smoothstep(.09, .02, abs(r - .22 - q * .9)) * (1 - q) + exp(-r * 5.5) * 1.2 + smoothstep(.75, 1., cos(a * 10)) * smoothstep(X, .1, r) * .5 * (.6 + .4 * v.p.y); }
        float slope = y < 8 && kind != 2 && kind != 3 ? min(abs(dfdx(y)) / max(abs(dfdx(u.x)), 1e-4), 30.) : 0, near = abs(u.y - y) / sqrt(1 + slope * slope);
        ink = saturate(ink * .8 + smoothstep(.09, .03, near)) * inside_;
        float glow = exp(-near * 6) * .35 * inside_, edge = smoothstep(7., 0., -d);
        float3 cc = mix(float3(dot(c, float3(.35, .5, .15))) * .62, c, .3 + .7 * wake);
        float3 k = mix(float3(.045, .053, .06), float3(.028, .034, .042), wake) * (1.1 + .5 * up);
        k += cc * (.05 + .05 * v.p.y * wake + (hot ? .08 : 0.)) + cc * exp(-dot(u, u) * .8) * (.05 + .09 * wake);
        k += cc * (ink * (.34 + .56 * wake) + glow * wake);
        k += cc * (edge * (.1 + .22 * wake + .2 * v.p.y * wake + (hot ? .25 : 0.)) + smoothstep(1.4, .2, abs(d + .9)) * (.22 + .6 * wake));
        float3 full = c * (.92 + .2 * up) + .25 * exp(-dot(g, g) * 1.2) - ink * .3 * c;
        k = mix(k, full, lit);
        k += .14 * smoothstep(1.3, 0., abs(d + 1.)) * saturate(up);
        float gl = (lit * .85 + wake * (.1 + .16 * v.p.y) + (hot ? .1 : 0.)) * exp(-max(d, 0.) * .3);
        return float4(k * m + c * gl * (1 - m), max(m, .4 * (1 - m) * exp(-max(d, 0.) * .5)));
    }
    case 23: { // the name: a heart that beats, and its pulse running on under the word. p: the kick, whether it plays
        float beat = v.p.y > .5 ? v.p.x : pow(max(sin(e.time * 2.4), 0.), 8.) * .5;
        float2 q = p - float2(-h.x + h.y * 1.17, 0); float z = h.y * 1.36 * (1 + .12 * beat); q /= z; q.y = -q.y + .54;
        float2 a = float2(abs(q.x), q.y); float hd;
        if (a.x + a.y > 1) hd = length(a - float2(.25, .75)) - .35355; else { float s = .5 * max(a.x + a.y, 0.); hd = min(length(a - float2(0, 1)), length(a - s)) * sign(a.x - a.y); }
        hd *= z; float m = COVER(hd);
        // Glass: dark at the tip, bright at the shoulders, with light caught on the left and along the rim.
        float3 fill = mix(float3(.42, .0, .14), float3(1, .16, .32), smoothstep(-.05, 1.05, q.y)) * (.8 + .55 * beat);
        fill += float3(1, .8, .84) * .7 * exp(-dot(q - float2(-.27, .86), q - float2(-.27, .86)) * 42) + float3(1, .45, .55) * smoothstep(2.2, .3, abs(hd + 1.2)) * .75;
        // The pulse runs through it, with a light travelling along.
        float tx = q.x * 7.5, yy = .56 + exp(-pow((tx + .75) * 2., 2.)) * .30 - exp(-pow((tx - .15) * 2., 2.)) * .30 + exp(-pow((tx - 1.05) * 2., 2.)) * .10;
        float sl = min(abs(dfdx(yy)) / max(abs(dfdx(q.x)), 1e-4), 20.), near = abs(q.y - yy) * z / sqrt(1 + sl * sl), run = fract(v.p.y > .5 ? e.beat : e.time * .5), tail = exp(-fract(run - (q.x + .6) / 1.2) * 3.);
        fill = mix(fill, float3(1, .95, .96), smoothstep(1.5, .5, near) * (.5 + .5 * tail)); fill += float3(1, .6, .7) * exp(-near * .7) * .35 * tail;
        float ring = v.p.y > .5 ? fract(e.beat) : 1, out_ = max(hd, 0.);
        float3 k = fill * m + c * (1 - m) * ((.3 + .7 * beat) * exp(-out_ * .22) + .5 * (1 - ring) * (1 - ring) * smoothstep(1.6, .2, abs(out_ - ring * 11))); float al = max(m, .35 * (1 - m) * exp(-out_ * .4));
        return float4(k, al);
    }
    case 24: { // the record button. p: recording, the kick, and how far the bar has come
        float r = length(p), R = h.x, rec = v.p.x, a = atan2(p.x, -p.y) / 6.28318; if (a < 0) a += 1;
        float out_ = r - R, m = COVER(out_), ring = abs(r - R * .86) - R * .055, in_ = r - R * (rec > .5 ? .7 : .68 + (hot ? .03 : 0.));
        float3 k = float3(.06, .068, .076) * (1.2 + .6 * up) + .2 * smoothstep(1.4, 0., abs(out_ + 1)) * saturate(up * .7 + .3);
        float went = rec > .5 ? smoothstep(v.p.z + .004, v.p.z - .004, a) : 0;
        k = mix(k, c * (rec > .5 ? .2 + .95 * went : .34) , COVER(ring));
        float3 lens = mix(c * .42, c * 1.02, saturate(.55 + .5 * up)) * (.82 + .3 * v.p.y * rec + (hot ? .15 : 0.)) + .4 * exp(-dot(p / R - float2(-.2, -.34), p / R - float2(-.2, -.34)) * 16);
        k = mix(k, lens, COVER(in_)); k *= 1 - .5 * smoothstep(1.6, 0., abs(in_ - .6));
        if (rec > .5) k = mix(k, float3(1, .95, .95), COVER(box(p, float2(R * .22), R * .06)));
        else k = mix(k, float3(1, .9, .9), COVER(r - R * .2) * .92);
        float gl = (rec > .5 ? .45 + .4 * v.p.y : hot ? .3 : .1) * exp(-max(out_, 0.) * .26);
        return float4(k * m + c * gl * (1 - m), max(m, .45 * (1 - m) * exp(-max(out_, 0.) * .4)));
    }
    }
    return 0;
}

// Every colour goes through the theme: grey is tinted, and what is left of a colour is mixed anew.
fragment float4 fs(V v [[stage_in]], constant Env &e [[buffer(1)]], constant float *wave [[buffer(2)]]) {
    float4 o = draw(v, e, wave);
    if (v.kind == 11 && (v.state & 8)) return o;
    float low = min(o.r, min(o.g, o.b)); float3 c = o.rgb - low;
    return float4(low * e.grey.rgb + float3(dot(c, e.r.rgb), dot(c, e.g.rgb), dot(c, e.b.rgb)), o.a);
}
