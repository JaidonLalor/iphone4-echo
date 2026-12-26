#import "Palette.h"

static const CGSize kSmooth = { 24, 32 };

// Four pixels, top left to bottom right, spread out smooth.
static UIImage *Smooth(const unsigned char corners[4][3]) {
    size_t w = kSmooth.width, h = kSmooth.height;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    unsigned char tiny[2 * 2 * 4];
    for (int i = 0; i < 4; i++) {
        unsigned char *p = tiny + i * 4;
        p[0] = corners[i][0], p[1] = corners[i][1], p[2] = corners[i][2];
        p[3] = 255;
    }
    CGContextRef small = CGBitmapContextCreate(tiny, 2, 2, 8, 8, space, kCGImageAlphaNoneSkipLast);
    CGImageRef tinyImage = CGBitmapContextCreateImage(small);
    CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space, kCGImageAlphaNoneSkipLast);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    CGContextDrawImage(c, CGRectMake(0, 0, w, h), tinyImage);
    CGImageRef image = CGBitmapContextCreateImage(c);
    UIImage *smooth = [UIImage imageWithCGImage:image];
    CGImageRelease(image);
    CGImageRelease(tinyImage);
    CGContextRelease(c);
    CGContextRelease(small);
    CGColorSpaceRelease(space);
    return smooth;
}

static UIColor *Painted(UIImage *palette, CGSize size) {
    if (size.width < 1 || size.height < 1) return [UIColor whiteColor];
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationHigh);
    [palette drawInRect:CGRectMake(0, 0, size.width, size.height)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [UIColor colorWithPatternImage:image];
}

UIColor *Rose(CGSize size) {
    static UIImage *rose;
    // Pink, peach; coral, mauve.
    static const unsigned char corners[4][3] = { {240, 108, 124}, {252, 150, 112}, {246, 104, 64}, {196, 112, 168} };
    if (!rose) rose = [Smooth(corners) retain];
    return Painted(rose, size);
}

static CGFloat Linear(CGFloat v) { return v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4); }

static void ToRGB(CGFloat hue, CGFloat sat, CGFloat val, CGFloat rgb[3]) {
    for (int i = 0; i < 3; i++) {
        CGFloat k = fmodf((i == 0 ? 5 : i == 1 ? 3 : 1) + hue * 6, 6);
        rgb[i] = val - val * sat * MAX(0, MIN(1, MIN(k, 4 - k)));
    }
}

UIColor *Accent(UIImage *photo) {
    enum { W = 32, H = 32, Hues = 12 };
    static unsigned char pixels[W * H * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(pixels, W, H, 8, W * 4, space, kCGImageAlphaNoneSkipLast);
    CGContextSetInterpolationQuality(c, kCGInterpolationMedium);
    CGContextDrawImage(c, CGRectMake(0, 0, W, H), photo.CGImage);
    CGContextRelease(c);
    CGColorSpaceRelease(space);

    // Each pixel votes for its hue, louder the more vivid it is.
    CGFloat votes[Hues] = { 0 }, hues[Hues] = { 0 }, sats[Hues] = { 0 };
    for (int i = 0; i < W * H; i++) {
        CGFloat r = pixels[i * 4] / 255.0, g = pixels[i * 4 + 1] / 255.0, b = pixels[i * 4 + 2] / 255.0;
        CGFloat top = MAX(r, MAX(g, b)), range = top - MIN(r, MIN(g, b));
        if (range < 0.06) continue;
        CGFloat hue = top == r ? (g - b) / range : top == g ? 2 + (b - r) / range : 4 + (r - g) / range;
        hue = (hue < 0 ? hue + 6 : hue) / 6;
        int slot = MIN(Hues - 1, (int)(hue * Hues));
        CGFloat vote = range * range;
        votes[slot] += vote;
        hues[slot] += vote * hue;
        sats[slot] += vote * range / top;
    }
    int best = 0;
    for (int i = 1; i < Hues; i++) if (votes[i] > votes[best]) best = i;
    if (votes[best] < 0.5) return [UIColor colorWithRed:252 / 255.0 green:150 / 255.0 blue:112 / 255.0 alpha:1]; // a gray photo: Rose's peach

    // Vivid, but let paler until black on it is easy to read (about 7 to 1; blues need it most).
    CGFloat hue = hues[best] / votes[best], sat = MIN(0.8, MAX(0.5, sats[best] / votes[best] * 1.2)), rgb[3];
    for (;; sat -= 0.03) {
        ToRGB(hue, sat, 0.96, rgb);
        if (sat < 0.2 || 0.2126 * Linear(rgb[0]) + 0.7152 * Linear(rgb[1]) + 0.0722 * Linear(rgb[2]) > 0.32) break;
    }
    return [UIColor colorWithRed:rgb[0] green:rgb[1] blue:rgb[2] alpha:1];
}
