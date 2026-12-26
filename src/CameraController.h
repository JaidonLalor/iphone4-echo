#import <UIKit/UIKit.h>

// Takes the first shot, then shows it as a ghost over the camera while the second is lined up.
@interface CameraController : UIViewController
- (void)shoot; // the shutter, also for double:shoot
@end
