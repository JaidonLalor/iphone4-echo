#import "Shot.h"
#import "Theme.h"

static const CGFloat kReduced = 1280, kLongest = 2592;

@implementation Shot {
    UIImage *_image, *_reduced;
    NSData *_jpeg;
}

+ (Shot *)shotWithJPEG:(NSData *)jpeg {
    if (!jpeg) return nil;
    Shot *shot = [[[Shot alloc] init] autorelease];
    shot->_jpeg = [jpeg retain];
    return shot;
}

+ (Shot *)shotWithUpload:(UIImage *)image {
    Shot *shot = [[[Shot alloc] init] autorelease];
    shot->_image = [image retain];
    return shot;
}

static CGFloat Longest(UIImage *image) { return MAX(image.size.width, image.size.height) * image.scale; }

- (UIImage *)reduced {
    @synchronized (self) {
        if (!_reduced) _reduced = [(_jpeg ? Reduced(_jpeg, kReduced) : Fitted(_image, MIN(kReduced, Longest(_image)), 1)) retain];
        return [[_reduced retain] autorelease];
    }
}

- (NSData *)jpeg {
    [self reduced]; // first, as it needs the image this lets go
    @synchronized (_reduced) { // not self, so the reduced one can still be had meanwhile
        if (!_jpeg) {
            NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
            BOOL fine = Longest(_image) <= kLongest && _image.imageOrientation == UIImageOrientationUp;
            _jpeg = [UIImageJPEGRepresentation(fine ? _image : Fitted(_image, MIN(kLongest, Longest(_image)), 1), 0.92) retain];
            [_image release];
            _image = nil;
            [pool drain];
        }
        return [[_jpeg retain] autorelease];
    }
}

- (void)settle {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        [self jpeg];
        [pool drain];
    });
}

- (void)dealloc {
    [_image release];
    [_reduced release];
    [_jpeg release];
    [super dealloc];
}

@end
