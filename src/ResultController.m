#import "ResultController.h"
#import "Blend.h"
#import "Exposure.h"
#import "Theme.h"
#import <QuartzCore/QuartzCore.h>

static const CGRect kPhoto = { { 16, 50 }, { 288, 384 } }; // the most it can fill; wide ones sit in the middle
static const CGFloat kPill = 34;

@interface ResultController () <UIScrollViewDelegate>
@end

@implementation ResultController {
    NSData *_firstShot, *_secondShot;
    UIImage *_first, *_second; // screen sized, so blending is quick
    int _blend, _centered;
    UIImageView *_photo;
    UIScrollView *_modes;
    UIButton *_pills[BlendCount], *_save, *_swap;
    // How fast a finger is moving the blends, in points a second, to guess where it means to stop.
    CGFloat _lastX, _speed;
    CFTimeInterval _lastTime;
    BOOL _saving;
}

- (id)initWithFirst:(NSData *)first second:(NSData *)second blend:(int)blend {
    if (!(self = [super init])) return nil;
    _firstShot = [first retain];
    _secondShot = [second retain];
    _first = [Fitted([UIImage imageWithData:first], kPhoto.size.height, 0) retain];
    _second = [Fitted([UIImage imageWithData:second], kPhoto.size.height, 0) retain];
    _blend = blend;
    return self;
}

- (void)loadView {
    UIView *view = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)] autorelease];
    view.backgroundColor = Black();
    self.view = view;

    AddGhost(view, CGPointMake(26, 25), GlyphImage(GlyphClose, Text()), self, @selector(discard));
    _swap = AddPill(view, CGRectMake(178, 9, 54, 32), @"Swap", NO, self, @selector(swap));
    _save = AddPill(view, CGRectMake(238, 9, 66, 32), @"Save", YES, self, @selector(save));

    _photo = [[[UIImageView alloc] initWithFrame:kPhoto] autorelease];
    _photo.backgroundColor = Raised();
    _photo.userInteractionEnabled = YES;
    Round(_photo, 16);
    [view addSubview:_photo];
    for (int i = 0; i < 2; i++) {
        UISwipeGestureRecognizer *swipe = [[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)] autorelease];
        swipe.direction = i ? UISwipeGestureRecognizerDirectionRight : UISwipeGestureRecognizerDirectionLeft;
        [_photo addGestureRecognizer:swipe];
    }

    // The blends in a row that settles with one in the middle, fading out at both ends.
    UIView *strip = [[[UIView alloc] initWithFrame:CGRectMake(0, 440, 320, kPill)] autorelease];
    CAGradientLayer *fade = [CAGradientLayer layer];
    fade.frame = strip.bounds;
    fade.startPoint = CGPointMake(0, 0.5);
    fade.endPoint = CGPointMake(1, 0.5);
    fade.colors = [NSArray arrayWithObjects:(id)[UIColor clearColor].CGColor, (id)[UIColor blackColor].CGColor,
                   (id)[UIColor blackColor].CGColor, (id)[UIColor clearColor].CGColor, nil];
    fade.locations = [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:0.22],
                      [NSNumber numberWithFloat:0.78], [NSNumber numberWithFloat:1], nil];
    strip.layer.mask = fade;
    [view addSubview:strip];

    _modes = [[[UIScrollView alloc] initWithFrame:strip.bounds] autorelease];
    _modes.showsHorizontalScrollIndicator = NO;
    _modes.delegate = self;
    [strip addSubview:_modes];
    CGFloat x = 0;
    for (int i = 0; i < BlendCount; i++) {
        CGFloat width = [BlendName(i) sizeWithFont:Display(16)].width + 30;
        if (!i) x = 160 - width / 2; // so the first can sit in the middle
        _pills[i] = AddPill(_modes, CGRectMake(x, 0, width, kPill), BlendName(i), NO, self, @selector(pick:));
        _pills[i].titleLabel.font = Display(16);
        _pills[i].tag = i;
        x += width + 4;
    }
    _modes.contentSize = CGSizeMake(CGRectGetMidX(_pills[BlendCount - 1].frame) + 160, kPill);
    _modes.contentOffset = CGPointMake([self offsetFor:_blend], 0);
    [self center:_blend];
    [self show:_blend];
}

#pragma mark - Blends

- (CGFloat)offsetFor:(int)blend { return CGRectGetMidX(_pills[blend].frame) - 160; }

// The blend nearest the middle of the row when it is scrolled to offset.
- (int)blendAt:(CGFloat)offset {
    int nearest = 0;
    for (int i = 1; i < BlendCount; i++)
        if (fabs([self offsetFor:i] - offset) < fabs([self offsetFor:nearest] - offset)) nearest = i;
    return nearest;
}

// Lights up the pill in the middle; quick, so it can follow the finger.
- (void)center:(int)blend {
    _centered = blend;
    for (int i = 0; i < BlendCount; i++) {
        BOOL lit = i == blend;
        _pills[i].backgroundColor = lit ? Raised() : [UIColor clearColor];
        [_pills[i] setTitleColor:lit ? Text() : Dim() forState:UIControlStateNormal];
    }
}

// Blends the photo again; slower, so it waits for the row to settle.
- (void)show:(int)blend {
    _blend = blend;
    CGSize size = FitSize(_first.size, kPhoto.size); // the first shot's shape, as saving makes it
    _photo.frame = CGRectMake(160 - size.width / 2, CGRectGetMidY(kPhoto) - size.height / 2, size.width, size.height);
    _photo.image = Blend(_first, _second, blend, size, 0);
    BOOL ordered = BlendIsOrdered(blend);
    if (ordered) _swap.hidden = NO;
    [UIView animateWithDuration:0.2 animations:^{ _swap.alpha = ordered ? 1 : 0; }
                     completion:^(BOOL finished) { if (finished) _swap.hidden = !BlendIsOrdered(_blend); }];
}

// Slides the row so blend sits in the middle, then picks it.
- (void)settleOn:(int)blend {
    [self center:blend];
    CGFloat from = _modes.contentOffset.x, to = [self offsetFor:blend];
    [_modes setContentOffset:_modes.contentOffset animated:NO]; // stops it coasting
    [UIView animateWithDuration:MIN(0.4, MAX(0.18, fabs(to - from) / 900)) delay:0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{ _modes.contentOffset = CGPointMake(to, 0); }
                     completion:^(BOOL finished) { if (blend != _blend) [self show:blend]; }];
}

- (void)pick:(UIButton *)pill { [self settleOn:pill.tag]; }

- (void)swipe:(UISwipeGestureRecognizer *)swipe {
    int step = swipe.direction == UISwipeGestureRecognizerDirectionLeft ? 1 : -1;
    [self settleOn:MIN(BlendCount - 1, MAX(0, _centered + step))];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scroll {
    _lastX = scroll.contentOffset.x;
    _lastTime = CACurrentMediaTime();
    _speed = 0;
}

- (void)scrollViewDidScroll:(UIScrollView *)scroll {
    if (!scroll.dragging) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTime > 0.001) {
        CGFloat speed = (scroll.contentOffset.x - _lastX) / (now - _lastTime);
        _speed = 0.6 * speed + 0.4 * _speed;
        _lastX = scroll.contentOffset.x;
        _lastTime = now;
    }
    int blend = [self blendAt:scroll.contentOffset.x];
    if (blend != _centered) [self center:blend];
}

// On lifting the finger, coast a little in the direction it was going, then stop on the nearest blend.
- (void)settleAfterDrag {
    if (CACurrentMediaTime() - _lastTime > 0.1) _speed = 0; // it had stopped before lifting
    [self settleOn:[self blendAt:_modes.contentOffset.x + _speed * 0.18]];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scroll willDecelerate:(BOOL)decelerate {
    if (!decelerate) [self settleAfterDrag];
}

// The scroll view's own coasting has to have started before it can be stopped.
- (void)scrollViewWillBeginDecelerating:(UIScrollView *)scroll { [self settleAfterDrag]; }

#pragma mark - Buttons

- (void)swap {
    UIImage *image = _first;
    _first = _second;
    _second = image;
    NSData *shot = _firstShot;
    _firstShot = _secondShot;
    _secondShot = shot;
    [self show:_blend];
}

- (void)discard {
    if (!_saving) [self.navigationController popViewControllerAnimated:YES];
}

- (void)save {
    if (_saving) return;
    _saving = YES;
    if (_centered != _blend) [self show:_centered]; // saved before the row settled
    [_save setTitle:@"···" forState:UIControlStateNormal];
    [Exposure saveFirst:_firstShot second:_secondShot blend:_blend done:^(Exposure *saved) {
        _saving = NO;
        if (saved) {
            [self.navigationController popViewControllerAnimated:YES];
        } else {
            [_save setTitle:@"Retry" forState:UIControlStateNormal];
        }
    }];
}

- (void)dealloc {
    [_firstShot release];
    [_secondShot release];
    [_first release];
    [_second release];
    [super dealloc];
}

@end
