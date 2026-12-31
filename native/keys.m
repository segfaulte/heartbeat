// While recording, the whole keyboard belongs to the effect pads: 1 to 8 and Q W E R play them, Space and Escape stop,
// and every other key does nothing, so that no text field gets letters. Blood's window reports keys going
// down but not coming up, and a pad is held, so these come straight from the event stream.
#import <AppKit/AppKit.h>
#include "seahawk.h"

static id watch;
static uint32_t ring[64], put, got;
static uint16_t down;

static int pad_of(unsigned short code) {
    static const unsigned char k[12] = { 18, 19, 20, 21, 23, 22, 26, 28, 12, 13, 14, 15 };
    for (int i = 0; i < 12; i++) if (k[i] == code) return i;
    return -1;
}

void sh_keys(uint32_t on) {
    if (on && !watch) {
        watch = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown | NSEventMaskKeyUp handler:^NSEvent *(NSEvent *e) {
            int p = pad_of(e.keyCode);
            bool up = e.type == NSEventTypeKeyUp;
            if (!up && (e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption))) return e;
            if (p < 0) {
                int stop = e.keyCode == 49 ? 33 : e.keyCode == 53 ? 34 : 0;
                if (stop && !up && !e.isARepeat && put - got < 64) ring[put++ % 64] = (uint32_t)stop;
                return nil;
            }
            bool was = down >> p & 1;
            if (up == was) { down ^= (uint16_t)(1 << p); if (put - got < 64) ring[put++ % 64] = (uint32_t)p + (up ? 17 : 1); }
            return nil;
        }];
    } else if (!on && watch) {
        [NSEvent removeMonitor:watch];
        watch = nil;
        for (int p = 0; p < 12; p++) if (down >> p & 1 && put - got < 64) ring[put++ % 64] = (uint32_t)p + 17;
        down = 0;
    }
}

uint32_t sh_key_next(void) { return got == put ? 0 : ring[got++ % 64]; }
