#import "Palette.h"

static const CGSize kSmooth = { 24, 32 };

// Four pixels, top left to bottom right, spread out smooth. Gray ones are lightened to read on black.
static UIImage *Smooth(const unsigned char corners[4][3], BOOL gray) {
    size_t w = kSmooth.width, h = kSmooth.height;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    unsigned char tiny[2 * 2 * 4];
    for (int i = 0; i < 4; i++) {
        unsigned char *p = tiny + i * 4;
        if (gray) {
            float luma = (0.3 * corners[i][0] + 0.59 * corners[i][1] + 0.11 * corners[i][2]) / 255;
            unsigned char v = (0.45 + 0.5 * luma) * 255;
            p[0] = p[1] = p[2] = v;
        } else {
            p[0] = corners[i][0], p[1] = corners[i][1], p[2] = corners[i][2];
        }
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
    // Dusty pink, peach; coral, mauve.
    static const unsigned char corners[4][3] = { {216, 132, 142}, {234, 164, 134}, {222, 124, 92}, {178, 132, 162} };
    if (!rose) rose = [Smooth(corners, NO) retain];
    return Painted(rose, size);
}

UIImage *GrayFrom(UIImage *photo) {
    if (!photo) return nil;
    unsigned char pixels[2 * 2 * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(pixels, 2, 2, 8, 8, space, kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(space);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    UIGraphicsPushContext(c);
    CGContextTranslateCTM(c, 0, 2);
    CGContextScaleCTM(c, 1, -1);
    [photo drawInRect:CGRectMake(0, 0, 2, 2)];
    UIGraphicsPopContext();
    CGContextRelease(c);
    unsigned char corners[4][3];
    for (int i = 0; i < 4; i++) corners[i][0] = pixels[i * 4], corners[i][1] = pixels[i * 4 + 1], corners[i][2] = pixels[i * 4 + 2];
    return Smooth(corners, YES);
}
