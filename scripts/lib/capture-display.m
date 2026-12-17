// A temporary 2x display for a screenshot capture on a Mac whose displays are all 1x. Optional
// local capture tooling for scripts/lib/capture.sh, which builds and starts it through
// capture_display_start; copy it unchanged to scripts/lib/capture-display.m.
//
// Why: a published screenshot is an on-screen capture (`screencapture -l`), which keeps the
// window's rounded corners, material and shadow, at the backing scale of the display the window is
// on. On a 1x-only Mac that halves every image. A virtual HiDPI display is a real display to the
// window server, so a window drawn there is composited exactly as on a Retina screen, at 2x.
//
// Private-API exception: this uses CGVirtualDisplay, a private CoreGraphics class (the one display
// utilities such as BetterDisplay use). It is local capture tooling only: never compiled into an
// app, never shipped in a release, and never required, since a Mac with a 2x display needs none of
// it. Decided on https://github.com/martonpaulo/skill-deck/issues/348. If a macOS update removes
// the class, this exits 1 and the capture refuses the 1x scale, exactly as before.
//
// The display is extended to the right of the main display with kCGConfigureForAppOnly, so the
// arrangement reverts when this process exits, and the display disappears with it.
//
// Build: clang -fobjc-arc -framework Foundation -framework CoreGraphics \
//          scripts/lib/capture-display.m -o <binary>
// Usage: <binary> [--width <points>] [--height <points>]   creates the display (default 1920 x 1200),
//                                                          prints `DISPLAY <id>` once it is ready,
//                                                          then runs until it receives a signal
//        <binary> --max-scale                              prints the highest backing scale of the
//                                                          active displays; creates nothing
//        <binary> --help
// Exit status: 0 on success, 1 on a failure, 2 on a usage error.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

@interface CGVirtualDisplayDescriptor : NSObject
@property (retain) dispatch_queue_t queue;
@property (retain) NSString *name;
@property uint32_t maxPixelsWide;
@property uint32_t maxPixelsHigh;
@property CGSize sizeInMillimeters;
@property uint32_t productID;
@property uint32_t vendorID;
@property uint32_t serialNum;
@property (copy) void (^terminationHandler)(id, id);
@end

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)rate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (retain) NSArray *modes;
@property uint32_t hiDPI;
@end

@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@property (readonly) CGDirectDisplayID displayID;
@end

static void usage(FILE *stream) {
    fprintf(stream,
            "usage: capture-display [--width <points>] [--height <points>]\n"
            "       capture-display --max-scale\n"
            "       capture-display --help\n");
}

// A positive whole number of points, or 0 when the text is not one.
static NSUInteger parsePoints(const char *text) {
    if (text[0] < '1' || text[0] > '9') return 0;
    NSUInteger value = 0;
    for (const char *cursor = text; *cursor; cursor++) {
        if (*cursor < '0' || *cursor > '9') return 0;
        value = value * 10 + (NSUInteger)(*cursor - '0');
        if (value > 16384) return 0;
    }
    return value;
}

static double maxScale(void) {
    uint32_t count = 0;
    CGDirectDisplayID displays[32];
    double highest = 1;
    if (CGGetActiveDisplayList(32, displays, &count) != kCGErrorSuccess) return highest;
    for (uint32_t index = 0; index < count; index++) {
        CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displays[index]);
        if (mode == NULL) continue;
        size_t points = CGDisplayModeGetWidth(mode);
        if (points > 0) {
            double scale = (double)CGDisplayModeGetPixelWidth(mode) / (double)points;
            if (scale > highest) highest = scale;
        }
        CGDisplayModeRelease(mode);
    }
    return highest;
}

static BOOL isOnline(CGDirectDisplayID display) {
    uint32_t count = 0;
    CGDirectDisplayID displays[32];
    CGGetOnlineDisplayList(32, displays, &count);
    for (uint32_t index = 0; index < count; index++) {
        if (displays[index] == display) return YES;
    }
    return NO;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        // Every option is parsed before any CoreGraphics call.
        NSUInteger width = 1920, height = 1200;
        BOOL printScale = NO;
        for (int index = 1; index < argc; index++) {
            const char *option = argv[index];
            if (strcmp(option, "--help") == 0) {
                usage(stdout);
                return 0;
            } else if (strcmp(option, "--max-scale") == 0) {
                printScale = YES;
            } else if (strcmp(option, "--width") == 0 || strcmp(option, "--height") == 0) {
                if (index + 1 >= argc) {
                    fprintf(stderr, "capture-display: %s needs a value\n", option);
                    return 2;
                }
                NSUInteger points = parsePoints(argv[++index]);
                if (points == 0) {
                    fprintf(stderr, "capture-display: %s must be a positive whole number of points, not \"%s\"\n",
                            option, argv[index]);
                    return 2;
                }
                if (option[2] == 'w') width = points; else height = points;
            } else {
                fprintf(stderr, "capture-display: unknown option %s\n", option);
                usage(stderr);
                return 2;
            }
        }

        if (printScale) {
            printf("%g\n", maxScale());
            return 0;
        }

        if (NSClassFromString(@"CGVirtualDisplay") == nil) {
            fprintf(stderr, "capture-display: CGVirtualDisplay is not available on this macOS; "
                            "capture on a Mac with a 2x display\n");
            return 1;
        }

        CGVirtualDisplayDescriptor *descriptor = [CGVirtualDisplayDescriptor new];
        descriptor.queue = dispatch_get_main_queue();
        descriptor.name = @"Capture Display";
        descriptor.maxPixelsWide = (uint32_t)(width * 2);
        descriptor.maxPixelsHigh = (uint32_t)(height * 2);
        // about 220 pixels per inch, like a Retina laptop screen
        descriptor.sizeInMillimeters = CGSizeMake(width * 2 * 25.4 / 220, height * 2 * 25.4 / 220);
        // Neutral ids that name no product; the serial number only has to be stable.
        descriptor.vendorID = 0xC0DE;
        descriptor.productID = 0x0002;
        descriptor.serialNum = 1;
        descriptor.terminationHandler = ^(id display, id error) {};

        CGVirtualDisplay *display = [[CGVirtualDisplay alloc] initWithDescriptor:descriptor];
        CGVirtualDisplaySettings *settings = [CGVirtualDisplaySettings new];
        settings.hiDPI = 1;
        settings.modes = @[ [[CGVirtualDisplayMode alloc] initWithWidth:width height:height refreshRate:60] ];
        if (display == nil || ![display applySettings:settings]) {
            fprintf(stderr, "capture-display: the virtual display could not be created\n");
            return 1;
        }
        CGDirectDisplayID displayID = display.displayID;
        for (int attempt = 0; attempt < 100 && !isOnline(displayID); attempt++) usleep(50000);
        if (!isOnline(displayID)) {
            fprintf(stderr, "capture-display: the virtual display did not come online within 5 s\n");
            return 1;
        }

        // A new display can join an existing mirror set, which would show it on the operator's
        // monitor at the virtual resolution. Unmirror it and place it to the right of the main
        // display. kCGConfigureForAppOnly makes the arrangement last only as long as this process.
        CGRect mainBounds = CGDisplayBounds(CGMainDisplayID());
        CGDisplayConfigRef config;
        CGError error = CGBeginDisplayConfiguration(&config);
        if (error == kCGErrorSuccess) {
            CGConfigureDisplayMirrorOfDisplay(config, displayID, kCGNullDirectDisplay);
            CGConfigureDisplayOrigin(config, displayID,
                                     (int32_t)(mainBounds.origin.x + mainBounds.size.width), 0);
            error = CGCompleteDisplayConfiguration(config, kCGConfigureForAppOnly);
        }
        if (error != kCGErrorSuccess) {
            fprintf(stderr, "capture-display: display configuration failed (%d)\n", error);
            return 1;
        }
        printf("DISPLAY %u\n", displayID);
        fflush(stdout);
        [[NSRunLoop mainRunLoop] run];
    }
    return 0;
}
