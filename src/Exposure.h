#import <UIKit/UIKit.h>
#import "Blend.h"
#import "Shot.h"

// A finished double exposure, kept in its own folder in ~/Library/Echo with both shots as they were
// taken and how each was edited, so it can be blended and edited again.
@interface Exposure : NSObject
+ (NSArray *)all; // newest first
+ (Exposure *)latest;

// Blends the shots at full size in the background, keeps them, copies the photo to the camera
// roll, then calls done on the main thread (with nil if it could not be written). Given an old
// exposure it takes that one's place, with its date; the camera roll gets another copy.
+ (void)saveFirst:(Shot *)firstShot look:(Look)firstLook second:(Shot *)secondShot look:(Look)secondLook blend:(int)blend
        replacing:(Exposure *)old done:(void (^)(Exposure *saved))done;

@property (nonatomic, readonly) NSString *folder;
@property (nonatomic, readonly) NSDate *date;
@property (nonatomic, readonly) int blend;
@property (nonatomic, readonly) Look firstLook, secondLook;
- (Exposure *)reloaded; // read again, after an edit; nil if it is gone
- (NSString *)photoPath;
- (NSString *)thumbPath; // square
- (UIImage *)tile;       // the whole photo, small; made from it the first time if it isn't there
- (Shot *)firstShot;
- (Shot *)secondShot;
- (void)remove;
@end
