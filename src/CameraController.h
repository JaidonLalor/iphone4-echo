#import <UIKit/UIKit.h>
@class Shot;

// Takes the first shot, then shows it as a ghost over the camera while the second is lined up.
@interface CameraController : UIViewController
- (void)shoot; // the shutter, also for double:shoot
// The camera again, to take one shot of a double exposure over. The other shot, as the photo shows it,
// is the ghost. Calls done with the new shot, taken or uploaded, then goes back; the X just goes back.
- (id)initReplacingUnder:(UIImage *)other done:(void (^)(Shot *shot))done;
@end
