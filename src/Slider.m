#import "Slider.h"
#import "Theme.h"

static const CGFloat kKnob = 24, kLine = 4;

@implementation Slider {
    UIView *_track, *_fill, *_mark, *_knob;
    CGFloat _low, _rest, _raw, _lastX;
}

@synthesize value = _value;

- (id)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    CGFloat middle = frame.size.height / 2, width = frame.size.width;
    _track = [self bar:CGRectMake(0, middle - kLine / 2, width, kLine) color:Lit() radius:kLine / 2];
    _fill = [self bar:CGRectMake(0, middle - kLine / 2, 0, kLine) color:Text() radius:kLine / 2];
    _mark = [self bar:CGRectMake(0, middle - 7, 2, 14) color:Dim() radius:1];
    _knob = [self bar:CGRectMake(0, middle - kKnob / 2, kKnob, kKnob) color:Text() radius:kKnob / 2];
    return self;
}

- (UIView *)bar:(CGRect)frame color:(UIColor *)color radius:(CGFloat)radius {
    UIView *bar = [[[UIView alloc] initWithFrame:frame] autorelease];
    bar.backgroundColor = color;
    bar.userInteractionEnabled = NO;
    Round(bar, radius);
    [self addSubview:bar];
    return bar;
}

- (CGFloat)travel { return self.bounds.size.width - kKnob; }
- (CGFloat)xFor:(CGFloat)value { return kKnob / 2 + [self travel] * (value - _low) / (1 - _low); }

- (void)place {
    CGFloat x = [self xFor:_value], rest = _rest >= 1 ? 0 : [self xFor:_rest], middle = self.bounds.size.height / 2;
    _knob.center = CGPointMake(x, middle);
    _fill.frame = CGRectMake(MIN(x, rest), middle - kLine / 2, fabs(x - rest), kLine);
    _mark.center = CGPointMake(rest, middle);
    _mark.alpha = _rest >= 1 ? 0 : 1; // at an end there is nothing to mark
}

- (void)setValue:(CGFloat)value low:(CGFloat)low rest:(CGFloat)rest animated:(BOOL)animated {
    _low = low;
    _rest = rest;
    _value = _raw = value;
    [UIView animateWithDuration:animated ? 0.2 : 0 animations:^{ [self place]; }];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (touch.tapCount == 2) {
        [self setValue:_rest low:_low rest:_rest animated:YES];
        [self sendActionsForControlEvents:UIControlEventValueChanged];
        [self sendActionsForControlEvents:UIControlEventEditingDidEnd];
        return NO;
    }
    _lastX = [touch locationInView:self].x;
    _raw = _value;
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CGFloat x = [touch locationInView:self].x;
    _raw = MIN(1, MAX(_low, _raw + (x - _lastX) / [self travel] * (1 - _low)));
    _lastX = x;
    CGFloat value = fabs(_raw - _rest) < 0.03 * (1 - _low) ? _rest : _raw; // it catches a little at rest
    if (value == _value) return YES;
    _value = value;
    [self place];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event { [self sendActionsForControlEvents:UIControlEventEditingDidEnd]; }
- (void)cancelTrackingWithEvent:(UIEvent *)event { [self sendActionsForControlEvents:UIControlEventEditingDidEnd]; }

@end
