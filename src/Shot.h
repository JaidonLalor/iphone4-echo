#import <UIKit/UIKit.h>

// One photo of a double exposure: just taken, saved earlier, or uploaded. An uploaded one takes seconds
// to turn into a JPEG here, so that is left until after it is on screen. Both of these are slow the
// first time: call them off the main thread.
@interface Shot : NSObject
+ (Shot *)shotWithJPEG:(NSData *)jpeg; // nil if jpeg is
+ (Shot *)shotWithUpload:(UIImage *)image;
- (UIImage *)reduced; // upright, its longer side about 1280 pixels
- (NSData *)jpeg;     // whole, though no larger than the camera's own
- (void)settle;       // makes the JPEG in the background now, so saving needn't wait for it
@end
