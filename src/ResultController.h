#import <UIKit/UIKit.h>

// The two shots laid together. Pick a blend, swap which goes on top, then save or throw it away.
// preview, if there is one, shows faintly while the shots are read and blended, so it isn't empty.
@interface ResultController : UIViewController
- (id)initWithFirst:(NSData *)first second:(NSData *)second blend:(int)blend preview:(UIImage *)preview;
@end
