#import <UIKit/UIKit.h>
@class Exposure, Shot;

// The two shots laid together. Pick a blend, or tap a shot at the top to edit just that one: its
// brightness, contrast, color and opacity on a slider, where it sits by pinching and dragging the photo,
// or another shot altogether in its place.
// preview, if there is one, shows faintly while the shots are read and blended, so it isn't empty.
@interface ResultController : UIViewController
- (id)initWithFirst:(Shot *)first second:(Shot *)second preview:(UIImage *)preview;
- (id)initWithExposure:(Exposure *)exposure preview:(UIImage *)preview; // saving replaces it; nil if its shots are gone
@end
