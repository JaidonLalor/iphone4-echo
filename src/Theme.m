#import "Theme.h"
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>

#define RGB(r, g, b) static UIColor *color; if (!color) color = [[UIColor colorWithRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:1] retain]; return color

UIColor *Black(void) { RGB(10, 9, 9); }
UIColor *Raised(void) { RGB(31, 29, 29); }
UIColor *Lit(void) { RGB(74, 69, 68); }
UIColor *Line(void) { RGB(42, 39, 39); }
UIColor *Text(void) { RGB(236, 229, 227); }
UIColor *Dim(void) { RGB(122, 116, 114); }

UIFont *Sans(CGFloat size) { return [UIFont fontWithName:@"Geist-Regular" size:size]; }
UIFont *Display(CGFloat size) { return [UIFont fontWithName:@"BlurMedium" size:size]; }

UILabel *AddLabel(UIView *view, CGRect frame, UIFont *font, UIColor *color) {
    UILabel *label = [[[UILabel alloc] initWithFrame:frame] autorelease];
    label.font = font;
    label.textColor = color;
    label.backgroundColor = [UIColor clearColor];
    [view addSubview:label];
    return label;
}

void StylePill(UIButton *pill, BOOL light) {
    pill.backgroundColor = light ? Text() : Raised();
    [pill setTitleColor:light ? Black() : Dim() forState:UIControlStateNormal];
    [pill setTitleColor:light ? Dim() : Text() forState:UIControlStateHighlighted];
}

UIButton *AddPill(UIView *view, CGRect frame, NSString *title, BOOL light, id target, SEL action) {
    UIButton *pill = [UIButton buttonWithType:UIButtonTypeCustom];
    pill.frame = frame;
    pill.layer.cornerRadius = frame.size.height / 2;
    pill.titleLabel.font = Sans(14);
    [pill setTitle:title forState:UIControlStateNormal];
    StylePill(pill, light);
    if (action) [pill addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:pill];
    return pill;
}

UIImage *GlyphImage(Glyph glyph, UIColor *color) {
    const CGFloat side = 20;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    [color setStroke];
    CGContextSetLineWidth(c, 2);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    if (glyph == GlyphClose) {
        CGContextMoveToPoint(c, 4, 4);
        CGContextAddLineToPoint(c, side - 4, side - 4);
        CGContextMoveToPoint(c, side - 4, 4);
        CGContextAddLineToPoint(c, 4, side - 4);
    } else if (glyph == GlyphCheck) {
        CGContextMoveToPoint(c, 5, 10.5);
        CGContextAddLineToPoint(c, 8.5, 14);
        CGContextAddLineToPoint(c, 15, 6.5);
    } else {
        CGContextMoveToPoint(c, 13, 3);
        CGContextAddLineToPoint(c, 6, side / 2);
        CGContextAddLineToPoint(c, 13, side - 3);
    }
    CGContextStrokePath(c);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

UIButton *AddGhost(UIView *view, CGPoint center, UIImage *icon, id target, SEL action) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(center.x - 22, center.y - 22, 44, 44);
    [button setImage:icon forState:UIControlStateNormal];
    button.adjustsImageWhenHighlighted = NO;
    button.showsTouchWhenHighlighted = NO;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:button];
    return button;
}

void Round(UIView *view, CGFloat radius) {
    view.layer.cornerRadius = radius;
    view.layer.masksToBounds = YES;
}

UIImage *Filled(UIImage *image, CGSize size, CGFloat scale) {
    CGSize from = image.size;
    CGFloat zoom = MAX(size.width / from.width, size.height / from.height);
    CGSize drawn = CGSizeMake(from.width * zoom, from.height * zoom);
    UIGraphicsBeginImageContextWithOptions(size, YES, scale);
    CGContextSetInterpolationQuality(UIGraphicsGetCurrentContext(), kCGInterpolationHigh);
    [image drawInRect:CGRectMake((size.width - drawn.width) / 2, (size.height - drawn.height) / 2, drawn.width, drawn.height)];
    UIImage *filled = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return filled;
}

CGSize FitSize(CGSize aspect, CGSize box) {
    if (aspect.width < 1 || aspect.height < 1) return box;
    CGFloat zoom = MIN(box.width / aspect.width, box.height / aspect.height);
    return CGSizeMake(round(aspect.width * zoom), round(aspect.height * zoom));
}

UIImage *Fitted(UIImage *image, CGFloat longest, CGFloat scale) {
    return Filled(image, FitSize(image.size, CGSizeMake(longest, longest)), scale);
}

UIImage *Reduced(NSData *photo, CGFloat pixels) {
    CGImageSourceRef source = photo ? CGImageSourceCreateWithData((CFDataRef)photo, NULL) : NULL;
    if (!source) return nil;
    NSDictionary *how = [NSDictionary dictionaryWithObjectsAndKeys:
        (id)kCFBooleanTrue, (id)kCGImageSourceCreateThumbnailFromImageAlways,
        (id)kCFBooleanTrue, (id)kCGImageSourceCreateThumbnailWithTransform,
        [NSNumber numberWithInt:pixels], (id)kCGImageSourceThumbnailMaxPixelSize, nil];
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)how);
    UIImage *reduced = image ? [UIImage imageWithCGImage:image] : nil;
    CGImageRelease(image);
    CFRelease(source);
    return reduced;
}

static NSString *Format(NSDate *date, NSString *format) {
    NSDateFormatter *formatter = [[[NSDateFormatter alloc] init] autorelease];
    formatter.dateFormat = format;
    return [formatter stringFromDate:date];
}

NSString *DayString(NSDate *date) { return Format(date, @"d MMM, yyyy"); }

NSString *SectionString(NSDate *date) {
    NSString *time = [Format(date, @"h:mma") lowercaseString];
    return [NSString stringWithFormat:@"%@ at %@", Format(date, @"d MMM"), time];
}
