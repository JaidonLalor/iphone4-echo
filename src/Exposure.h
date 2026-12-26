#import <UIKit/UIKit.h>

// A finished double exposure, kept in its own folder in ~/Library/Echo with both shots, so it
// can be blended again another way.
@interface Exposure : NSObject
+ (NSArray *)all; // newest first
+ (Exposure *)latest;

// Blends the shots at full size in the background, keeps them, copies the photo to the camera
// roll, then calls done on the main thread (with nil if it could not be written).
+ (void)saveFirst:(NSData *)first second:(NSData *)second blend:(int)blend done:(void (^)(Exposure *saved))done;

@property (nonatomic, readonly) NSString *folder;
@property (nonatomic, readonly) NSDate *date;
@property (nonatomic, readonly) int blend;
- (NSString *)photoPath;
- (NSString *)thumbPath; // square
- (UIImage *)tile;       // the whole photo, small; made from it the first time if it isn't there
- (NSData *)firstShot;
- (NSData *)secondShot;
- (void)remove;
@end
