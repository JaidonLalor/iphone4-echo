#import <UIKit/UIKit.h>

// One saved double exposure, large, with its date. Swipe for the next, blend it again, or delete it.
@interface PhotoController : UIViewController <UIActionSheetDelegate>
- (id)initWithExposures:(NSArray *)exposures index:(int)index;
@end
