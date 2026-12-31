// C side of Seahawk's host layer. Struct layouts mirror src/dsp.blood and src/scene.blood.
#pragma once
#include <stddef.h>
#include <stdint.h>

typedef struct { uint32_t at, len, ch, key, art; float vel; } ShEv;
typedef struct { uint32_t kind, on; float vol, pan, rev, dly, p[8]; uint32_t fx_at, fx_n, fx_pre, spare; } ShChan;
typedef struct { uint32_t kind, first, last; float mix, a, b, c, d; } ShStage;
typedef struct { uint32_t id, from, len; } ShCut;
typedef struct { uint32_t u[4]; float f[16]; uint32_t seed, rel; } ShVoice;
typedef struct {
    uint32_t playing, loop_from, loop_to, looping, cursor, was_playing, rng, ended;
    double tick;
    float bpm, pace, master, duck, dfb, rsize;
    uint32_t fresh, mix_at, mix_n, spare;
} ShClock;
_Static_assert(sizeof(ShEv) == 24 && sizeof(ShChan) == 72 && sizeof(ShStage) == 32 && sizeof(ShCut) == 12 && sizeof(ShVoice) == 88 && sizeof(ShClock) == 80, "layout");

// Defined in Blood. Slices arrive as pointer and element count.
void sh_render(float *out, size_t out_n, ShClock *ck, ShVoice *vs, size_t vs_n, float *fx, size_t fx_n,
               const ShEv *song, size_t song_n, const ShEv *live, size_t live_n, const ShChan *chans, size_t chans_n,
               const ShStage *fxs, size_t fxs_n, const ShCut *cuts, size_t cuts_n, const float *smp, size_t smp_n,
               float *meter, size_t meter_n, float *scope, size_t scope_n);

void sh_read_scope(float *dst, int n);

uint32_t sh_bank_add(uint32_t id, const float *x, size_t n);
