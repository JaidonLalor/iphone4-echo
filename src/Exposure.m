#import "Exposure.h"
#import "Theme.h"

// The app was called Double at first; its photos move over the first time they're asked for.
static NSString *Root(void) {
    static NSString *root;
    if (root) return root;
    NSString *library = [NSHomeDirectory() stringByAppendingPathComponent:@"Library"];
    root = [[library stringByAppendingPathComponent:@"Echo"] retain];
    NSString *old = [library stringByAppendingPathComponent:@"Double"];
    NSFileManager *files = [NSFileManager defaultManager];
    if ([files fileExistsAtPath:old] && ![files fileExistsAtPath:root]) [files moveItemAtPath:old toPath:root error:NULL];
    return root;
}

@implementation Exposure

@synthesize folder = _folder, date = _date, blend = _blend, firstLook = _firstLook, secondLook = _secondLook;

- (id)initWithFolder:(NSString *)folder {
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[folder stringByAppendingPathComponent:@"info.plist"]];
    if (!info || ![[NSFileManager defaultManager] fileExistsAtPath:[folder stringByAppendingPathComponent:@"photo.jpg"]]) {
        [self release];
        return nil;
    }
    if (!(self = [super init])) return nil;
    _folder = [folder copy];
    _date = [[info objectForKey:@"date"] retain];
    _blend = BlendNamed([info objectForKey:@"blend"]);
    _firstLook = LookFromArray([info objectForKey:@"first"]);
    _secondLook = LookFromArray([info objectForKey:@"second"]);
    return self;
}

- (Exposure *)reloaded { return [[[Exposure alloc] initWithFolder:_folder] autorelease]; }

+ (NSArray *)all {
    NSMutableArray *all = [NSMutableArray array];
    NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:Root() error:NULL];
    for (NSString *name in [names sortedArrayUsingSelector:@selector(compare:)]) {
        Exposure *exposure = [[[Exposure alloc] initWithFolder:[Root() stringByAppendingPathComponent:name]] autorelease];
        if (exposure) [all insertObject:exposure atIndex:0];
    }
    return all;
}

+ (Exposure *)latest {
    NSArray *all = [self all];
    return [all count] ? [all objectAtIndex:0] : nil;
}

- (NSString *)photoPath { return [_folder stringByAppendingPathComponent:@"photo.jpg"]; }
- (NSString *)thumbPath { return [_folder stringByAppendingPathComponent:@"thumb.jpg"]; }

static const CGFloat kTileWidth = 141; // a gallery column

static NSData *TileData(UIImage *photo) {
    CGSize size = CGSizeMake(kTileWidth, round(kTileWidth * photo.size.height / photo.size.width));
    return UIImageJPEGRepresentation(Filled(photo, size, 2), 0.85);
}

- (UIImage *)tile {
    NSString *path = [_folder stringByAppendingPathComponent:@"tile.jpg"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        [TileData([UIImage imageWithContentsOfFile:[self photoPath]]) writeToFile:path atomically:YES];
        [pool drain];
    }
    UIImage *tile = [UIImage imageWithContentsOfFile:path];
    return tile ? [UIImage imageWithCGImage:tile.CGImage scale:2 orientation:UIImageOrientationUp] : nil;
}
- (Shot *)firstShot { return [Shot shotWithJPEG:[NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:@"first.jpg"]]]; }
- (Shot *)secondShot { return [Shot shotWithJPEG:[NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:@"second.jpg"]]]; }

- (void)remove {
    [[NSFileManager defaultManager] removeItemAtPath:_folder error:NULL];
}

// Folders are named by time, so they sort oldest first.
static NSString *NewFolder(NSDate *date) {
    NSDateFormatter *formatter = [[[NSDateFormatter alloc] init] autorelease];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *base = [Root() stringByAppendingPathComponent:[formatter stringFromDate:date]], *folder = base;
    for (int i = 2; [[NSFileManager defaultManager] fileExistsAtPath:folder]; i++) folder = [base stringByAppendingFormat:@"-%d", i];
    return folder;
}

static const CGFloat kLongest = 2592; // the camera's own; uploads can be larger

// Each shot is let go once its layer is made: two full size photos and a layer is a lot of memory here.
static CGContextRef LayerFrom(NSData *shot, Look look, CGSize size) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    CGContextRef layer = NewLayer([UIImage imageWithData:shot], look, size, 1, NO);
    [pool drain];
    return layer;
}

static UIImage *Developed(NSData *first, Look firstLook, NSData *second, Look secondLook, int blend) {
    CGSize a = [UIImage imageWithData:first].size, b = [UIImage imageWithData:second].size;
    if (a.width < 1 || b.width < 1) return nil;
    // As large as the larger shot: a front camera one is smaller.
    CGFloat longest = MIN(kLongest, MAX(MAX(a.width, a.height), MAX(b.width, b.height)));
    CGSize size = FitSize(PhotoShape(a, b), CGSizeMake(longest, longest));
    CGContextRef under = LayerFrom(first, firstLook, size), over = LayerFrom(second, secondLook, size);
    UIImage *photo = nil;
    if (under && over) {
        Lay(under, over, firstLook.opacity, secondLook.opacity, blend);
        photo = LayerImage(under, 1);
    }
    CGContextRelease(under);
    CGContextRelease(over);
    return photo;
}

// Puts the folder made at from where to is, keeping what was there until the new one is in place.
static BOOL Replace(NSString *to, NSString *from) {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *aside = [from stringByAppendingString:@"-old"];
    if (![files moveItemAtPath:to toPath:aside error:NULL]) return NO;
    if (![files moveItemAtPath:from toPath:to error:NULL]) {
        [files moveItemAtPath:aside toPath:to error:NULL];
        return NO;
    }
    [files removeItemAtPath:aside error:NULL];
    return YES;
}

+ (void)saveFirst:(Shot *)firstShot look:(Look)firstLook second:(Shot *)secondShot look:(Look)secondLook blend:(int)blend
        replacing:(Exposure *)old done:(void (^)(Exposure *saved))done {
    done = [done copy];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSData *first = [firstShot jpeg], *second = [secondShot jpeg];
        NSDate *date = old ? old.date : [NSDate date];
        NSString *folder = [(old ? old.folder : NewFolder(date)) retain];
        // An edit is made beside the others, then swapped in, so a failure leaves the old one whole.
        NSString *work = old ? [NSString stringWithFormat:@"%@-edit-%.0f", Root(), [NSDate timeIntervalSinceReferenceDate]] : folder;
        UIImage *photo = [Developed(first, firstLook, second, secondLook, blend) retain];
        BOOL ok = photo && [[NSFileManager defaultManager] createDirectoryAtPath:work withIntermediateDirectories:YES attributes:nil error:NULL];
        if (ok) {
            NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:date, @"date", BlendName(blend), @"blend",
                                  LookToArray(firstLook), @"first", LookToArray(secondLook), @"second", nil];
            ok = [first writeToFile:[work stringByAppendingPathComponent:@"first.jpg"] atomically:NO]
                && [second writeToFile:[work stringByAppendingPathComponent:@"second.jpg"] atomically:NO]
                && [UIImageJPEGRepresentation(Filled(photo, CGSizeMake(151, 151), 2), 0.85) writeToFile:[work stringByAppendingPathComponent:@"thumb.jpg"] atomically:NO]
                && [TileData(photo) writeToFile:[work stringByAppendingPathComponent:@"tile.jpg"] atomically:NO]
                && [info writeToFile:[work stringByAppendingPathComponent:@"info.plist"] atomically:NO]
                && [UIImageJPEGRepresentation(photo, 0.92) writeToFile:[work stringByAppendingPathComponent:@"photo.jpg"] atomically:YES]
                && (!old || Replace(folder, work));
            if (!ok) [[NSFileManager defaultManager] removeItemAtPath:work error:NULL];
        }
        NSLog(@"Echo: saved %@ %dx%d %@", [folder lastPathComponent], (int)photo.size.width, (int)photo.size.height, ok ? @"ok" : @"FAILED");
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) UIImageWriteToSavedPhotosAlbum(photo, nil, NULL, NULL);
            [photo release];
            done(ok ? [[[Exposure alloc] initWithFolder:folder] autorelease] : nil);
            [folder release];
            [done release];
        });
        [pool drain];
    });
}

- (void)dealloc {
    [_folder release];
    [_date release];
    [super dealloc];
}

@end
