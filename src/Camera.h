#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

// The back or front camera. Stills come out upright for however the phone was held, so a sideways
// shot is wide. Front ones are mirrored, as in the preview.
@interface Camera : NSObject
- (CALayer *)preview; // fills its frame, cropped in the middle
- (void)start;
- (void)stop;
- (BOOL)flip; // to the other camera; NO if there isn't one
- (void)focusAt:(CGPoint)point; // 0 to 1 across the preview, held upright
// Calls done on the main thread, with nil if it failed. turn is how to turn the upright photo to show
// it the way the preview did, which stays upright to the phone.
- (void)shoot:(void (^)(NSData *jpeg, UIImageOrientation turn))done;
@property (nonatomic, readonly) BOOL ready, front;
@property (nonatomic, readonly) BOOL hasFlash; // the camera in use has one (the front one doesn't)
@property (nonatomic) BOOL flash;              // fire it for stills, whenever the camera has one
@end
