#import "Blend.h"

typedef struct { NSString *name; CGBlendMode mode; CGFloat alpha; BOOL ordered; } Mode;

// Film first: light adds up on a negative, so Screen, Lighten and Add look most like the real thing.
// Only Overlay and the lights are ordered: the rest come out the same whichever shot is on top.
static const Mode kModes[BlendCount] = {
    { @"Screen", kCGBlendModeScreen, 1 },
    { @"Lighten", kCGBlendModeLighten, 1 },
    { @"Add", kCGBlendModePlusLighter, 1 },
    { @"Mix", kCGBlendModeNormal, 0.5 },
    { @"Multiply", kCGBlendModeMultiply, 1 },
    { @"Darken", kCGBlendModeDarken, 1 },
    { @"Overlay", kCGBlendModeOverlay, 1, YES },
    { @"Soft light", kCGBlendModeSoftLight, 1, YES },
    { @"Hard light", kCGBlendModeHardLight, 1, YES },
    { @"Difference", kCGBlendModeDifference, 1 },
    { @"Exclusion", kCGBlendModeExclusion, 1 },
};

NSString *BlendName(int blend) { return kModes[blend].name; }
BOOL BlendIsOrdered(int blend) { return kModes[blend].ordered; }

int BlendNamed(NSString *name) {
    for (int i = 0; i < BlendCount; i++) if ([kModes[i].name isEqualToString:name]) return i;
    return 0;
}

static void fill(UIImage *image, CGSize size, CGBlendMode mode, CGFloat alpha) {
    CGSize from = image.size;
    CGFloat zoom = MAX(size.width / from.width, size.height / from.height);
    CGSize drawn = CGSizeMake(from.width * zoom, from.height * zoom);
    CGRect rect = CGRectMake((size.width - drawn.width) / 2, (size.height - drawn.height) / 2, drawn.width, drawn.height);
    [image drawInRect:rect blendMode:mode alpha:alpha];
}

UIImage *Blend(UIImage *first, UIImage *second, int blend, CGSize size, CGFloat scale) {
    UIGraphicsBeginImageContextWithOptions(size, YES, scale);
    CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationHigh);
    fill(first, size, kCGBlendModeNormal, 1);
    fill(second, size, kModes[blend].mode, kModes[blend].alpha);
    UIImage *blended = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return blended;
}
