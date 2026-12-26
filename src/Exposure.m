#import "Exposure.h"
#import "Blend.h"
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

@synthesize folder = _folder, date = _date, blend = _blend;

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
    return self;
}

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
- (NSData *)firstShot { return [NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:@"first.jpg"]]; }
- (NSData *)secondShot { return [NSData dataWithContentsOfFile:[_folder stringByAppendingPathComponent:@"second.jpg"]]; }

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

+ (void)saveFirst:(NSData *)first second:(NSData *)second blend:(int)blend done:(void (^)(Exposure *saved))done {
    first = [first retain];
    second = [second retain];
    done = [done copy];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSDate *date = [NSDate date];
        NSString *folder = NewFolder(date);
        BOOL ok = [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
        UIImage *photo = nil;
        if (ok) {
            UIImage *a = [UIImage imageWithData:first], *b = [UIImage imageWithData:second];
            // The first shot's shape, as large as the larger shot: a front camera one is smaller.
            CGFloat longest = MAX(MAX(a.size.width, a.size.height), MAX(b.size.width, b.size.height));
            CGSize size = FitSize(a.size, CGSizeMake(longest, longest));
            photo = [Blend(a, b, blend, size, 1) retain];
            NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:date, @"date", BlendName(blend), @"blend", nil];
            ok = [first writeToFile:[folder stringByAppendingPathComponent:@"first.jpg"] atomically:NO]
                && [second writeToFile:[folder stringByAppendingPathComponent:@"second.jpg"] atomically:NO]
                && [UIImageJPEGRepresentation(Filled(photo, CGSizeMake(151, 151), 2), 0.85) writeToFile:[folder stringByAppendingPathComponent:@"thumb.jpg"] atomically:NO]
                && [TileData(photo) writeToFile:[folder stringByAppendingPathComponent:@"tile.jpg"] atomically:NO]
                && [info writeToFile:[folder stringByAppendingPathComponent:@"info.plist"] atomically:NO]
                && [UIImageJPEGRepresentation(photo, 0.92) writeToFile:[folder stringByAppendingPathComponent:@"photo.jpg"] atomically:YES];
            NSLog(@"Echo: saved %@ %dx%d %@", [folder lastPathComponent], (int)size.width, (int)size.height, ok ? @"ok" : @"FAILED");
        }
        [first release];
        [second release];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) UIImageWriteToSavedPhotosAlbum(photo, nil, NULL, NULL);
            [photo release];
            done(ok ? [[[Exposure alloc] initWithFolder:folder] autorelease] : nil);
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
