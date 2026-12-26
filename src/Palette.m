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
