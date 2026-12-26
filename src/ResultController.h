#import <UIKit/UIKit.h>

// The two shots laid together. Pick a blend, swap which goes on top, then save or throw it away.
@interface ResultController : UIViewController
- (id)initWithFirst:(NSData *)first second:(NSData *)second blend:(int)blend;
@end
