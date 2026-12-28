// The layer that Filament draws on in macOS, because it does not take a window.
#define GL_SILENCE_DEPRECATION
#import <Cocoa/Cocoa.h>
#import <QuartzCore/CAMetalLayer.h>

// Gives what Filament draws on: the view for OpenGL, and a layer of Metal for Metal and Vulkan.
void* make_layer(void* window, bool is_opengl) {
    NSView* view = [(__bridge NSWindow*)window contentView];
    if (is_opengl) {
        // SDL asks for a picture in points, and `fit_layer` gives the size in pixels.
        [view setWantsBestResolutionOpenGLSurface:YES];
        return (__bridge void*)view;
    }
    CAMetalLayer* layer = [CAMetalLayer layer];
    layer.opaque = YES;
    [view setWantsLayer:YES];
    [view setLayer:layer];
    return (__bridge void*)layer;
}

// Gives a layer of Metal the size of the window, and gives that size in the pixels of the screen and not in points.
void fit_layer(void* window, unsigned int* width, unsigned int* height) {
    NSView* view = [(__bridge NSWindow*)window contentView];
    CGSize size = [view convertSizeToBacking:view.bounds.size];
    if ([view.layer isKindOfClass:[CAMetalLayer class]]) {
        CAMetalLayer* layer = (CAMetalLayer*)view.layer;
        if (!CGSizeEqualToSize(layer.drawableSize, size)) layer.drawableSize = size;
    }
    *width = (unsigned int)size.width;
    *height = (unsigned int)size.height;
}
