#import <UIKit/UIKit.h>

// A line with a round knob. Sliding anywhere on it moves the knob by as much; two taps put it back to
// rest. Sends ValueChanged as it moves and EditingDidEnd when it stops.
@interface Slider : UIControl
// low to 1, and the value it rests at, where the line fills from.
- (void)setValue:(CGFloat)value low:(CGFloat)low rest:(CGFloat)rest animated:(BOOL)animated;
@property (nonatomic, readonly) CGFloat value;
@end
