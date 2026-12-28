// The layer that Filament draws on in macOS, because it does not take a window.
#import <Cocoa/Cocoa.h>
#import <QuartzCore/CAMetalLayer.h>

void* make_layer(void* window) {
    NSView* view = [(__bridge NSWindow*)window contentView];
    CAMetalLayer* layer = [CAMetalLayer layer];
    layer.opaque = YES;
    [view setWantsLayer:YES];
    [view setLayer:layer];
    return (__bridge void*)layer;
}

// Gives the layer the size of the window, and gives that size in the pixels of the screen and not in points.
void fit_layer(void* window, unsigned int* width, unsigned int* height) {
    NSView* view = [(__bridge NSWindow*)window contentView];
    CAMetalLayer* layer = (CAMetalLayer*)[view layer];
    CGSize size = [view convertSizeToBacking:view.bounds.size];
    if (!CGSizeEqualToSize(layer.drawableSize, size)) layer.drawableSize = size;
    *width = (unsigned int)size.width;
    *height = (unsigned int)size.height;
}
