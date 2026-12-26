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

const Look kPlain = { 0, 0, 0, 1, 1, 0, 0 };

static CGSize Drawn(CGSize shot, CGSize photo, CGFloat zoom) {
    zoom *= MAX(photo.width / shot.width, photo.height / shot.height);
    return CGSizeMake(shot.width * zoom, shot.height * zoom);
}

Look Settled(Look look, CGSize shot, CGSize photo) {
    look.zoom = MIN(5, MAX(1, look.zoom));
    CGSize drawn = Drawn(shot, photo, look.zoom);
    CGFloat x = MAX(0, (drawn.width / photo.width - 1) / 2), y = MAX(0, (drawn.height / photo.height - 1) / 2);
    look.x = MIN(x, MAX(-x, look.x));
    look.y = MIN(y, MAX(-y, look.y));
    return look;
}

NSArray *LookToArray(Look look) {
    const CGFloat values[] = { look.bright, look.contrast, look.opacity, look.zoom, look.x, look.y, look.color };
    NSMutableArray *array = [NSMutableArray array];
    for (int i = 0; i < 7; i++) [array addObject:[NSNumber numberWithFloat:values[i]]];
    return array;
}

Look LookFromArray(NSArray *array) {
    int count = [array count];
    if (count != 6 && count != 7) return kPlain; // the first ones had no color
    CGFloat v[7] = { 0 };
    for (int i = 0; i < count; i++) v[i] = [[array objectAtIndex:i] floatValue];
    return (Look){ .bright = v[0], .contrast = v[1], .opacity = v[2], .zoom = v[3], .x = v[4], .y = v[5], .color = v[6] };
}

// A shot that is already about 3:4 gives its exact shape, so it isn't cropped by a few pixels.
CGSize PhotoShape(CGSize first, CGSize second) {
    BOOL wide = first.width > first.height && second.width > second.height;
    CGFloat shape = wide ? 4 / 3.0 : 3 / 4.0;
    if (fabs(first.width / first.height / shape - 1) < 0.03) return first;
    if (fabs(second.width / second.height / shape - 1) < 0.03) return second;
    return wide ? CGSizeMake(4, 3) : CGSizeMake(3, 4);
}

// Brightness bends the middle most and moves the ends less, so a photo doesn't wash out; contrast
// spreads the tones from the middle or gathers them there.
static void Tone(CGContextRef c, CGFloat bright, CGFloat contrast) {
    uint32_t red[256], green[256], blue[256];
    CGFloat bend = powf(2, -bright), gain = powf(2, bright * 0.5), spread = contrast > 0 ? 1 + contrast * 1.5 : 1 + contrast * 0.8;
    for (int i = 0; i < 256; i++) {
        CGFloat v = MIN(1, powf(i / 255.0f, bend) * gain);
        uint32_t out = lroundf(255 * MIN(1, MAX(0, (v - 0.5f) * spread + 0.5f)));
        blue[i] = out;
        green[i] = out << 8;
        red[i] = out << 16 | 0xff000000;
    }
    size_t width = CGBitmapContextGetWidth(c), height = CGBitmapContextGetHeight(c), row = CGBitmapContextGetBytesPerRow(c);
    char *data = CGBitmapContextGetData(c);
    for (size_t y = 0; y < height; y++) {
        uint32_t *p = (uint32_t *)(data + y * row);
        for (uint32_t *end = p + width; p < end; p++) *p = red[*p >> 16 & 255] | green[*p >> 8 & 255] | blue[*p & 255];
    }
}

static inline int Clip(int v) { return v < 0 ? 0 : v > 255 ? 255 : v; }

// Moves every pixel toward its own gray, or away from it: all the way to black and white at -1.
static void Saturate(CGContextRef c, CGFloat color) {
    int much = lroundf(256 * (color > 0 ? 1 + color * 1.4f : 1 + color));
    size_t width = CGBitmapContextGetWidth(c), height = CGBitmapContextGetHeight(c), row = CGBitmapContextGetBytesPerRow(c);
    char *data = CGBitmapContextGetData(c);
    for (size_t y = 0; y < height; y++) {
        uint32_t *p = (uint32_t *)(data + y * row);
        for (uint32_t *end = p + width; p < end; p++) {
            int r = *p >> 16 & 255, g = *p >> 8 & 255, b = *p & 255, gray = (54 * r + 183 * g + 19 * b) >> 8;
            *p = 0xff000000 | Clip(gray + ((r - gray) * much >> 8)) << 16 | Clip(gray + ((g - gray) * much >> 8)) << 8
                | Clip(gray + ((b - gray) * much >> 8));
        }
    }
}

CGContextRef NewLayer(UIImage *shot, Look look, CGSize size, CGFloat scale, BOOL quick) {
    size_t width = lroundf(size.width * scale), height = lroundf(size.height * scale);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(NULL, width, height, 8, (width * 4 + 15) & ~15, space,
                                           kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
    CGColorSpaceRelease(space);
    if (!c) return NULL;
    CGContextSetRGBFillColor(c, 0, 0, 0, 1);
    CGContextFillRect(c, CGRectMake(0, 0, width, height));
    if (shot) {
        CGContextSaveGState(c);
        CGContextSetInterpolationQuality(c, quick ? kCGInterpolationNone : kCGInterpolationHigh);
        CGContextTranslateCTM(c, 0, height); // the right way up for UIKit
        CGContextScaleCTM(c, 1, -1);
        CGSize drawn = Drawn(shot.size, CGSizeMake(width, height), look.zoom);
        UIGraphicsPushContext(c);
        [shot drawInRect:CGRectMake((width - drawn.width) / 2 + look.x * width, (height - drawn.height) / 2 + look.y * height,
                                    drawn.width, drawn.height)];
        UIGraphicsPopContext();
        CGContextRestoreGState(c);
    }
    if (look.bright || look.contrast) Tone(c, look.bright, look.contrast);
    if (look.color) Saturate(c, look.color);
    return c;
}

typedef unsigned char Table[256][256]; // [the first shot's value][the second's]

static CGContextRef Pixels(uint32_t *data, size_t side) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(data, side, side, 8, side * 4, space, kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
    CGColorSpaceRelease(space);
    return c;
}

// What a blend makes of every pair of values, asked of Core Graphics once. These blends treat red, green
// and blue alike and apart, so looking pairs up comes out the same and several times faster.
static void Ask(int blend, Table table) {
    uint32_t *under = malloc(256 * 256 * 4), *over = malloc(256 * 256 * 4);
    for (int a = 0; a < 256; a++)
        for (int b = 0; b < 256; b++) {
            under[a * 256 + b] = 0xff000000 | a * 0x010101;
            over[a * 256 + b] = 0xff000000 | b * 0x010101;
        }
    CGContextRef c = Pixels(under, 256), top = Pixels(over, 256);
    CGImageRef image = CGBitmapContextCreateImage(top);
    CGContextSetInterpolationQuality(c, kCGInterpolationNone);
    CGContextSetBlendMode(c, kModes[blend].mode);
    CGContextDrawImage(c, CGRectMake(0, 0, 256, 256), image);
    CGContextFlush(c);
    for (int a = 0; a < 256; a++) for (int b = 0; b < 256; b++) table[a][b] = under[a * 256 + b] & 255;
    CGImageRelease(image);
    CGContextRelease(top);
    CGContextRelease(c);
    free(over);
    free(under);
}

// Fading either shot leaves the other as it was, whatever the blend: part way, the photo is part the
// blend and part the other shot alone.
void Lay(CGContextRef first, CGContextRef second, CGFloat firstOpacity, CGFloat secondOpacity, int blend) {
    static Table asked, faded;
    static int askedBlend = -1, fadedBlend = -1;
    static CGFloat fadedFirst, fadedSecond;
    @synchronized ([UIImage class]) { // the tables are shared, and saving works in the background
        if (askedBlend != blend) Ask(askedBlend = blend, asked);
        if (fadedBlend != blend || fadedFirst != firstOpacity || fadedSecond != secondOpacity) {
            fadedBlend = blend;
            fadedFirst = firstOpacity;
            fadedSecond = secondOpacity;
            CGFloat over = kModes[blend].alpha * secondOpacity;
            int both = lroundf(65536 * firstOpacity * over), one = lroundf(65536 * firstOpacity * (1 - over)),
                other = lroundf(65536 * (1 - firstOpacity) * secondOpacity);
            for (int a = 0; a < 256; a++)
                for (int b = 0; b < 256; b++) faded[a][b] = MIN(255, (both * asked[a][b] + one * a + other * b + 32768) >> 16);
        }
        const unsigned char *t = faded[0];
        size_t width = CGBitmapContextGetWidth(first), height = CGBitmapContextGetHeight(first);
        for (size_t y = 0; y < height; y++) {
            uint32_t *p = (uint32_t *)((char *)CGBitmapContextGetData(first) + y * CGBitmapContextGetBytesPerRow(first));
            const uint32_t *q = (uint32_t *)((char *)CGBitmapContextGetData(second) + y * CGBitmapContextGetBytesPerRow(second));
            for (uint32_t *end = p + width; p < end; p++, q++) {
                uint32_t a = *p, b = *q;
                *p = 0xff000000 | t[(a >> 8 & 0xff00) | (b >> 16 & 255)] << 16 | t[(a & 0xff00) | (b >> 8 & 255)] << 8 | t[(a & 255) << 8 | (b & 255)];
            }
        }
    }
}

UIImage *LayerImage(CGContextRef layer, CGFloat scale) {
    CGImageRef image = CGBitmapContextCreateImage(layer);
    UIImage *result = [UIImage imageWithCGImage:image scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(image);
    return result;
}
