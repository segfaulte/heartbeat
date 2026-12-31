// CoreAudio output, song hand-off to the audio thread and WAV export.
#include "seahawk.h"
#include <AudioToolbox/AudioToolbox.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { MAX_EV = 65536, TRACKS = 128, METERS = TRACKS + 2, VOICES = 96, FX = 51670608, STAGES = (TRACKS + 1) * 12, SCOPE = 2048, LIVE = 64, BLOCK = 512, BANK = 48000 * 900, CUTS = 1024 };

typedef struct { ShEv ev[MAX_EV]; uint32_t n, chn; ShChan ch[TRACKS]; ShStage fx[STAGES]; uint32_t fxn; ShClock set; uint32_t play_seq; } Song;

// Triple buffer: the interface owns `back`, the audio thread owns `front`, `middle` changes hands.
static Song songs[3];
static int back = 0, front = 1;
static _Atomic int middle = 2; // bit 2 marks a fresh song
static ShEv live[LIVE];
static _Atomic uint32_t live_w, live_r;
static ShVoice voices[VOICES];
static float fx[FX];
static ShClock ck = { .rng = 7919, .bpm = 120, .loop_to = 384, .pace = 1, .fresh = 1 };
static float scope_buf[SCOPE];
static _Atomic float meters[METERS];
static _Atomic double now_tick;
static _Atomic uint32_t now_playing, load_ppm;
static uint32_t seen_play;
static AudioUnit unit;

// Recorded sound: every recording one after the other, and where each one is. Nothing ever leaves or moves,
// so the audio thread can read while the interface adds.
static float bank[BANK];
static ShCut cuts[CUTS];
static _Atomic uint32_t cut_n;
static uint32_t bank_n;

static const ShCut *find_cut(uint32_t id) {
    for (uint32_t i = 0, n = atomic_load(&cut_n); i < n; i++) if (cuts[i].id == id) return &cuts[i];
    return NULL;
}

uint32_t sh_bank_add(uint32_t id, const float *x, size_t n) {
    uint32_t k = atomic_load(&cut_n);
    if (find_cut(id)) return 1;
    if (!n || k >= CUTS || n > BANK - bank_n) return 0;
    memcpy(bank + bank_n, x, n * sizeof *x);
    cuts[k] = (ShCut){ id, bank_n, (uint32_t)n };
    bank_n += (uint32_t)n;
    atomic_store_explicit(&cut_n, k + 1, memory_order_release);
    return 1;
}

uint32_t sh_bank_len(uint32_t id) { const ShCut *c = find_cut(id); return c ? c->len : 0; }

// The loudest sample in each of `n` equal parts, to draw it with.
void sh_bank_wave(uint32_t id, float *out, size_t n) {
    const ShCut *c = find_cut(id);
    for (size_t i = 0; i < n; i++) {
        out[i] = 0;
        if (!c) continue;
        for (uint64_t k = c->len * (uint64_t)i / n; k < c->len * (uint64_t)(i + 1) / n; k += 3) { float v = bank[c->from + k]; if (v < 0) v = -v; if (v > out[i]) out[i] = v; }
    }
}

// The recording as 16-bit samples, which is how songs and the data folder keep it. Returns the bytes written.
uint32_t sh_bank_bytes(uint32_t id, uint8_t *out, size_t cap) {
    const ShCut *c = find_cut(id);
    if (!c || cap < c->len * 2ull) return 0;
    for (uint32_t i = 0; i < c->len; i++) {
        float v = bank[c->from + i]; int s = (int)((v > 1 ? 1 : v < -1 ? -1 : v) * 32767);
        out[i * 2] = (uint8_t)s; out[i * 2 + 1] = (uint8_t)(s >> 8);
    }
    return c->len * 2;
}

uint32_t sh_bank_read(uint32_t id, const uint8_t *b, size_t n) {
    if (find_cut(id)) return 1;
    n /= 2;
    if (!n || n > BANK) return 0;
    float *x = malloc(n * sizeof *x);
    if (!x) return 0;
    for (size_t i = 0; i < n; i++) x[i] = (float)(int16_t)(b[i * 2] | b[i * 2 + 1] << 8) / 32767.0f;
    uint32_t ok = sh_bank_add(id, x, n);
    free(x);
    return ok;
}

uint32_t sh_bank_save(uint32_t id, const char *path) {
    const ShCut *c = find_cut(id);
    uint8_t *b = c ? malloc(c->len * 2ull) : NULL;
    FILE *f = b ? fopen(path, "wb") : NULL;
    uint32_t n = f ? sh_bank_bytes(id, b, c->len * 2ull) : 0, ok = f && fwrite(b, 1, n, f) == n;
    if (f && fclose(f)) ok = 0;
    free(b);
    return ok;
}

uint32_t sh_bank_load(uint32_t id, const char *path) {
    if (find_cut(id)) return 1;
    FILE *f = fopen(path, "rb");
    if (!f) return 0;
    fseek(f, 0, SEEK_END); long n = ftell(f); rewind(f);
    uint8_t *b = n > 0 && n <= (long)BANK * 2 ? malloc((size_t)n) : NULL;
    uint32_t ok = b && fread(b, 1, (size_t)n, f) == (size_t)n && sh_bank_read(id, b, (size_t)n);
    free(b); fclose(f);
    return ok;
}

static _Atomic uint32_t silent;
void sh_quiet(void) { silent = 1; }

static OSStatus pull(void *ctx, AudioUnitRenderActionFlags *f, const AudioTimeStamp *t, UInt32 bus, UInt32 frames, AudioBufferList *io) {
    (void)ctx; (void)f; (void)bus; (void)t;
    uint64_t t0 = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    float *out = io->mBuffers[0].mData;
    if (atomic_load_explicit(&middle, memory_order_relaxed) & 4) {
        front = atomic_exchange_explicit(&middle, front, memory_order_acq_rel) & 3;
        const Song *s = &songs[front];
        ck.loop_from = s->set.loop_from; ck.loop_to = s->set.loop_to; ck.looping = s->set.looping;
        ck.bpm = s->set.bpm; ck.master = s->set.master;
        ck.duck = s->set.duck; ck.dfb = s->set.dfb; ck.rsize = s->set.rsize; ck.mix_at = s->set.mix_at; ck.mix_n = s->set.mix_n;
        // Play and stop travel as numbered requests, so a song that ends on its own stays stopped.
        if (s->play_seq != seen_play) {
            seen_play = s->play_seq;
            ck.playing = s->set.playing;
            if (s->set.playing) { ck.was_playing = 0; ck.tick = s->set.tick; }
        }
        ck.fresh = 1;
    }
    const Song *s = &songs[front];
    ShEv now[LIVE]; uint32_t n = 0, r = atomic_load_explicit(&live_r, memory_order_relaxed);
    uint32_t w = atomic_load_explicit(&live_w, memory_order_acquire);
    while (r != w && n < LIVE) now[n++] = live[r++ % LIVE];
    atomic_store_explicit(&live_r, r, memory_order_release);
    float m[METERS] = {0};
    sh_render(out, frames * 2, &ck, voices, VOICES, fx, FX, s->ev, s->n, now, n, s->ch, s->chn, s->fx, s->fxn, cuts, atomic_load_explicit(&cut_n, memory_order_acquire), bank, BANK,
              m, METERS, scope_buf, SCOPE);
    if (silent) memset(out, 0, frames * 2 * sizeof(float));
    for (int i = 0; i < METERS; i++) {
        float old = atomic_load_explicit(&meters[i], memory_order_relaxed);
        if (m[i] > old) atomic_store_explicit(&meters[i], m[i], memory_order_relaxed);
    }
    atomic_store_explicit(&now_tick, ck.tick, memory_order_relaxed);
    atomic_store_explicit(&now_playing, ck.playing, memory_order_relaxed);
    double used = (double)(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - t0) / ((double)frames / 48000.0 * 1e9);
    atomic_store_explicit(&load_ppm, (uint32_t)(used * 1e6), memory_order_relaxed);
    return noErr;
}

uint32_t sh_audio_open(void) {
    AudioComponentDescription d = { kAudioUnitType_Output, kAudioUnitSubType_DefaultOutput, kAudioUnitManufacturer_Apple, 0, 0 };
    AudioComponent c = AudioComponentFindNext(NULL, &d);
    if (!c || AudioComponentInstanceNew(c, &unit)) return 0;
    AudioStreamBasicDescription a = { 48000, kAudioFormatLinearPCM, kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, 8, 1, 8, 2, 32, 0 };
    AURenderCallbackStruct cb = { pull, NULL };
    if (AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &a, sizeof a)) return 0;
    if (AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb, sizeof cb)) return 0;
    return !AudioUnitInitialize(unit) && !AudioOutputUnitStart(unit);
}

void sh_audio_close(void) { if (unit) { AudioOutputUnitStop(unit); AudioComponentInstanceDispose(unit); unit = NULL; } }

// Publishes the whole song. `play_seq` changes only when the user presses play or stop.
void sh_song(const ShEv *ev, size_t n, const ShChan *ch, size_t chn, const ShStage *fxs, size_t fxn, const ShClock *set, uint32_t play_seq) {
    Song *s = &songs[back];
    s->n = n > MAX_EV ? MAX_EV : (uint32_t)n;
    memcpy(s->ev, ev, s->n * sizeof *ev);
    s->chn = chn > TRACKS ? TRACKS : (uint32_t)chn;
    memcpy(s->ch, ch, s->chn * sizeof *ch);
    s->fxn = fxn > STAGES ? STAGES : (uint32_t)fxn;
    memcpy(s->fx, fxs, s->fxn * sizeof *fxs);
    s->set = *set;
    s->play_seq = play_seq;
    back = atomic_exchange_explicit(&middle, back | 4, memory_order_acq_rel) & 3;
}

void sh_note(const ShEv *e) {
    uint32_t w = atomic_load_explicit(&live_w, memory_order_relaxed);
    if (w - atomic_load_explicit(&live_r, memory_order_acquire) >= LIVE) return;
    live[w % LIVE] = *e;
    atomic_store_explicit(&live_w, w + 1, memory_order_release);
}

double sh_tick(void) { return atomic_load_explicit(&now_tick, memory_order_relaxed); }
uint32_t sh_playing(void) { return atomic_load_explicit(&now_playing, memory_order_relaxed); }
uint32_t sh_load_ppm(void) { return atomic_load_explicit(&load_ppm, memory_order_relaxed); }
float sh_meter(uint32_t i) { return i < METERS ? atomic_exchange_explicit(&meters[i], 0.0f, memory_order_relaxed) : 0; }
void sh_read_scope(float *dst, int n) { for (int i = 0; i < n; i++) dst[i] = scope_buf[i * SCOPE / n]; }

typedef struct { Song song; char path[1024]; uint32_t ticks; double secs; } Job;
static _Atomic uint32_t export_state; // 0 idle, 1 running, 2 done, 3 failed

static void w32(FILE *f, uint32_t v) { fwrite(&v, 4, 1, f); }

static void *export_run(void *arg) {
    Job *j = arg;
    ShVoice *vs = calloc(VOICES, sizeof *vs);
    float *mfx = calloc(FX, sizeof *mfx), out[BLOCK * 2], m[METERS], sc[16];
    FILE *f = fopen(j->path, "wb");
    int ok = vs && mfx && f;
    if (ok) {
        ShClock c = j->song.set;
        c.playing = 1; c.was_playing = 0; c.looping = 0; c.tick = 0; c.cursor = 0; c.rng = 7919; c.loop_from = 0; c.loop_to = j->ticks; c.pace = 1; c.fresh = 1;
        uint64_t frames = (uint64_t)(j->secs * 48000.0) + 48000 * 3;
        uint32_t bytes = (uint32_t)(frames * 6);
        fwrite("RIFF", 1, 4, f); w32(f, bytes + 36); fwrite("WAVEfmt ", 1, 8, f); w32(f, 16);
        uint16_t a[2] = { 1, 2 }, b[2] = { 6, 24 };
        fwrite(a, 2, 2, f); w32(f, 48000); w32(f, 48000 * 6); fwrite(b, 2, 2, f); fwrite("data", 1, 4, f); w32(f, bytes);
        for (uint64_t at = 0; at < frames; at += BLOCK) {
            uint64_t n = frames - at < BLOCK ? frames - at : BLOCK;
            sh_render(out, n * 2, &c, vs, VOICES, mfx, FX, j->song.ev, j->song.n, NULL, 0, j->song.ch, j->song.chn, j->song.fx, j->song.fxn, cuts, atomic_load(&cut_n), bank, BANK,
                      m, METERS, sc, 16);
            uint8_t px[BLOCK * 6];
            for (uint64_t i = 0; i < n * 2; i++) {
                int32_t v = (int32_t)(out[i] * 8388607.0f);
                px[i * 3] = (uint8_t)v; px[i * 3 + 1] = (uint8_t)(v >> 8); px[i * 3 + 2] = (uint8_t)(v >> 16);
            }
            fwrite(px, 1, n * 6, f);
        }
        ok = !ferror(f);
    }
    if (f && fclose(f)) ok = 0;
    free(vs); free(mfx); free(j);
    atomic_store(&export_state, ok ? 2 : 3);
    return NULL;
}

uint32_t sh_export(const char *path, const ShEv *ev, size_t n, const ShChan *ch, size_t chn, const ShStage *fxs, size_t fxn, const ShClock *set, uint32_t ticks, double secs) {
    if (atomic_load(&export_state) == 1) return 0;
    Job *j = calloc(1, sizeof *j);
    if (!j) return 0;
    j->song.n = n > MAX_EV ? MAX_EV : (uint32_t)n;
    memcpy(j->song.ev, ev, j->song.n * sizeof *ev);
    j->song.chn = chn > TRACKS ? TRACKS : (uint32_t)chn;
    memcpy(j->song.ch, ch, j->song.chn * sizeof *ch);
    j->song.fxn = fxn > STAGES ? STAGES : (uint32_t)fxn;
    memcpy(j->song.fx, fxs, j->song.fxn * sizeof *fxs);
    j->song.set = *set;
    j->ticks = ticks;
    j->secs = secs;
    snprintf(j->path, sizeof j->path, "%s", path);
    atomic_store(&export_state, 1);
    pthread_t t;
    if (pthread_create(&t, NULL, export_run, j)) { free(j); atomic_store(&export_state, 3); return 0; }
    pthread_detach(t);
    return 1;
}

// Reports a finished export once, then returns to idle.
uint32_t sh_export_state(void) {
    uint32_t s = atomic_load(&export_state);
    if (s > 1) atomic_store(&export_state, 0);
    return s;
}
