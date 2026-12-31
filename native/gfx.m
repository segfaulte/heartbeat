// Draws Seahawk's surface with Metal into textures that Blood's window shows behind its text.
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#include "seahawk.h"
#include <stdatomic.h>

static const char SRC[] = {
#embed "scene.metal"
    , 0
};

typedef struct { float size[2], scale, time, beat, level, mouse[2], mood[20]; } Env;
enum { TEX = 3, MAX_INST = 40000 };
static id<MTLDevice> dev;
static id<MTLCommandQueue> queue;
static id<MTLRenderPipelineState> pso;
static id<MTLTexture> tex[TEX], seen[TEX]; // seen: the same pixels, read as sRGB
static id<MTLBuffer> bufs[TEX];
static _Atomic int busy[TEX], ready = -1;
static int next_ix, shown = -1;

static uint32_t gfx_open(void) {
    if (pso) return 1;
    NSError *err = nil;
    dev = MTLCreateSystemDefaultDevice();
    queue = [dev newCommandQueue];
    id<MTLLibrary> lib = [dev newLibraryWithSource:@(SRC) options:nil error:&err];
    if (!lib) { NSLog(@"seahawk shader: %@", err); return 0; }
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [lib newFunctionWithName:@"vs"];
    d.fragmentFunction = [lib newFunctionWithName:@"fs"];
    MTLRenderPipelineColorAttachmentDescriptor *c = d.colorAttachments[0];
    c.pixelFormat = MTLPixelFormatBGRA8Unorm;
    c.blendingEnabled = YES;
    c.sourceRGBBlendFactor = c.sourceAlphaBlendFactor = MTLBlendFactorOne;
    c.destinationRGBBlendFactor = c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    pso = [dev newRenderPipelineStateWithDescriptor:d error:&err];
    if (!pso) NSLog(@"seahawk pipeline: %@", err);
    for (int i = 0; i < TEX; i++) bufs[i] = [dev newBufferWithLength:MAX_INST * 64 options:MTLResourceStorageModeShared];
    return pso != nil;
}

// Starts drawing a frame and returns the newest finished texture, or 0 before the first one.
uint64_t sh_gfx_frame(const void *inst, size_t n, float w, float h, float scale, float time, float beat, float level, const float *mood, size_t moods) {
    @autoreleasepool {
        if (!gfx_open()) return 0;
        NSUInteger pw = (NSUInteger)(w * scale), ph = (NSUInteger)(h * scale);
        int at = -1, r = atomic_load(&ready);
        for (int i = 0; i < TEX && at < 0; i++) { int k = (next_ix + i) % TEX; if (!atomic_load(&busy[k]) && k != r && k != shown) at = k; }
        if (at >= 0 && pw && ph) {
            next_ix = (at + 1) % TEX;
            if (!tex[at] || tex[at].width != pw || tex[at].height != ph) {
                MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:pw height:ph mipmapped:NO];
                t.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsagePixelFormatView;
                t.storageMode = MTLStorageModePrivate;
                tex[at] = [dev newTextureWithDescriptor:t];
                seen[at] = [tex[at] newTextureViewWithPixelFormat:MTLPixelFormatBGRA8Unorm_sRGB];
            }
            if (n > MAX_INST) n = MAX_INST;
            memcpy(bufs[at].contents, inst, n * 64);
            Env e = { { w, h }, scale, time, beat, level, { 0, 0 }, { 0 } };
            memcpy(e.mood, mood, (moods < 20 ? moods : 20) * sizeof(float));
            float wave[256]; sh_read_scope(wave, 256);
            MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
            p.colorAttachments[0].texture = tex[at];
            p.colorAttachments[0].loadAction = MTLLoadActionClear;
            p.colorAttachments[0].storeAction = MTLStoreActionStore;
            id<MTLCommandBuffer> cb = [queue commandBuffer];
            id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:p];
            [enc setRenderPipelineState:pso];
            [enc setVertexBuffer:bufs[at] offset:0 atIndex:0];
            [enc setVertexBytes:&e length:sizeof e atIndex:1];
            [enc setFragmentBytes:&e length:sizeof e atIndex:1];
            [enc setFragmentBytes:wave length:sizeof wave atIndex:2];
            [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:n];
            [enc endEncoding];
            atomic_store(&busy[at], 1);
            [cb addCompletedHandler:^(id<MTLCommandBuffer> b) { (void)b; atomic_store(&busy[at], 0); atomic_store(&ready, at); }];
            [cb commit];
            if (shown < 0) [cb waitUntilCompleted];
        }
        r = atomic_load(&ready);
        if (r < 0) return 0;
        shown = r;
        return (uint64_t)(__bridge void *)seen[r];
    }
}

// Asks for a file with the Mac's own panel. Writes a NUL-terminated path and returns 1 if one was chosen.
#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
uint32_t sh_pick(uint32_t save, const char *name, const char *dir, uint8_t *out, size_t cap) {
    @autoreleasepool {
        NSSavePanel *p = save ? [NSSavePanel savePanel] : [NSOpenPanel openPanel];
        p.directoryURL = [NSURL fileURLWithPath:@(dir)];
        if (save) p.nameFieldStringValue = @(name);
        UTType *t = [UTType typeWithFilenameExtension:@(name).pathExtension];
        UTType *old = save ? nil : [UTType typeWithFilenameExtension:@"seahawk"]; // songs from before the format was plain JSON
        if (t) p.allowedContentTypes = old ? @[t, old] : @[t];
        if ([p runModal] != NSModalResponseOK || !p.URL) return 0;
        return [p.URL.path getFileSystemRepresentation:(char *)out maxLength:cap];
    }
}
