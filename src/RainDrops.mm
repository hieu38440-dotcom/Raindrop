#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

static NSString *const kShader = @R"MSL(
#include <metal_stdlib>
using namespace metal;
struct U { float2 size; float time; float scale; };

vertex float4 vs(uint i [[vertex_id]]) {
    float2 p = float2((i << 1) & 2, i & 2);
    return float4(p * 2.0 - 1.0, 0, 1);
}

float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

// trả về màu premultiplied của một lớp giọt
float4 layer(float2 px, float cell, float t, float seed) {
    float2 id = floor(px / cell);
    float h = hash(id + seed);
    if (h > 0.35) return float4(0);
    float life = fract(t * (0.08 + h * 0.2) + h * 7.0);
    float2 c = float2(0.3 + 0.4 * hash(id + seed + 1.3), 0.25 + 0.3 * hash(id + seed + 2.9));
    if (h < 0.08) c.y += life * life * 0.25;          // vài giọt trượt xuống
    float r = 0.1 + 0.12 * hash(id + seed + 4.7);
    float2 d = fract(px / cell) - c;
    d.y *= 0.85;
    float q = length(d) / r;
    if (q > 1.0) return float4(0);
    float fade = smoothstep(0.0, 0.04, life) * (1.0 - smoothstep(0.7, 1.0, life));
    float edge = 1.0 - smoothstep(0.85, 1.0, q);
    float rim  = smoothstep(0.55, 0.95, q) * edge;
    float spec = 1.0 - smoothstep(0.1, 0.3, length(d / r - float2(-0.35, -0.4)));
    float a = (0.08 * edge + 0.3 * rim + 0.7 * spec) * fade;
    float3 col = mix(float3(0.15, 0.18, 0.22), float3(1.0), saturate(spec + d.y / r * 0.6));
    return float4(col * a, a);
}

fragment float4 fs(float4 pos [[position]], constant U &u [[buffer(0)]]) {
    float2 px = pos.xy / u.scale;
    float4 a = layer(px, 70.0, u.time, 0.0);
    float4 b = layer(px + 17.0, 34.0, u.time * 1.3, 9.0);
    return a + b * (1.0 - a.a);
}
)MSL";

@interface QRRainView : UIView
@end

@implementation QRRainView {
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    CADisplayLink *_link;
    CFTimeInterval _start;
}

+ (Class)layerClass { return CAMetalLayer.class; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) return nil;
    NSError *error = nil;
    id<MTLLibrary> lib = [device newLibraryWithSource:kShader options:nil error:&error];
    if (!lib) { NSLog(@"[RainDrops] shader: %@", error); return nil; }

    MTLRenderPipelineDescriptor *desc = [MTLRenderPipelineDescriptor new];
    desc.vertexFunction = [lib newFunctionWithName:@"vs"];
    desc.fragmentFunction = [lib newFunctionWithName:@"fs"];
    desc.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    _pipeline = [device newRenderPipelineStateWithDescriptor:desc error:&error];
    if (!_pipeline) { NSLog(@"[RainDrops] pipeline: %@", error); return nil; }
    _queue = [device newCommandQueue];

    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    layer.device = device;
    layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    layer.opaque = NO;

    self.userInteractionEnabled = NO;   // không chặn cảm ứng của game
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _start = CACurrentMediaTime();
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(draw)];
    _link.preferredFramesPerSecond = 30;
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    return self;
}

- (void)draw {
    if (!self.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    CAMetalLayer *layer = (CAMetalLayer *)self.layer;
    CGFloat scale = self.window.screen.scale;
    CGSize size = CGSizeMake(self.bounds.size.width * scale, self.bounds.size.height * scale);
    if (size.width < 1 || size.height < 1) return;
    layer.drawableSize = size;

    id<CAMetalDrawable> drawable = [layer nextDrawable];
    if (!drawable) return;
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;

    struct { float size[2]; float time; float scale; } u = {
        { (float)size.width, (float)size.height },
        (float)(CACurrentMediaTime() - _start), (float)scale };

    id<MTLCommandBuffer> cmd = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:pass];
    [enc setRenderPipelineState:_pipeline];
    [enc setFragmentBytes:&u length:sizeof(u) atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];
    [cmd presentDrawable:drawable];
    [cmd commit];
}
@end

static void QRAttach(void) {
    static QRRainView *view;
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows)
            if (w.isKeyWindow) window = w;
    }
    if (!window) return;
    if (!view) view = [[QRRainView alloc] initWithFrame:window.bounds];
    if (view && view.superview != window) {
        view.frame = window.bounds;
        [window addSubview:view];
    }
}

__attribute__((constructor)) static void QRInit(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC),
                           dispatch_get_main_queue(), ^{ QRAttach(); });
        }];
}
