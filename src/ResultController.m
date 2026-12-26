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
    UIImage *_first, *_second; // screen sized, so blending is quick; nil until they're read
    UIImage *_preview;
    int _blend, _centered;
    UIImageView *_photo;
    UIView *_strip;
    UIScrollView *_modes;
    UIButton *_pills[BlendCount], *_save, *_swap, *_close;
    UIActivityIndicatorView *_spinner;
    // How fast a finger is moving the blends, in points a second, to guess where it means to stop.
    CGFloat _lastX, _speed;
    CFTimeInterval _lastTime;
    BOOL _started, _ready, _saving;
}

- (id)initWithFirst:(NSData *)first second:(NSData *)second blend:(int)blend preview:(UIImage *)preview {
    if (!(self = [super init])) return nil;
    _firstShot = [first retain];
    _secondShot = [second retain];
    _preview = [preview retain];
    _blend = blend;
    return self;
}

static CGRect PhotoFrame(CGSize shape) {
    CGSize size = FitSize(shape, kPhoto.size);
    return CGRectMake(160 - size.width / 2, CGRectGetMidY(kPhoto) - size.height / 2, size.width, size.height);
}

- (void)loadView {
    UIView *view = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)] autorelease];
    view.backgroundColor = Black();
    self.view = view;

    _close = AddGhost(view, CGPointMake(26, 25), GlyphImage(GlyphClose, Text()), self, @selector(discard));
    _swap = AddPill(view, CGRectMake(178, 9, 54, 32), @"Swap", NO, self, @selector(swap));
    _save = AddPill(view, CGRectMake(238, 9, 66, 32), @"Save", YES, self, @selector(save));
    _save.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, 0); // room beside the check once it's saved
    _spinner = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray] autorelease];
    _spinner.center = CGPointMake(33, 16);
    _spinner.hidesWhenStopped = YES;
    [_save addSubview:_spinner];
    _swap.alpha = _save.alpha = 0; // until there is something to save

    // Until the shots are blended: the preview, faint and breathing, in the shape the photo will be.
    _photo = [[[UIImageView alloc] initWithFrame:_preview ? PhotoFrame(_preview.size) : kPhoto] autorelease];
    _photo.backgroundColor = Raised();
    _photo.contentMode = UIViewContentModeScaleAspectFill;
    _photo.image = _preview;
    _photo.alpha = 0.5;
    Round(_photo, 16);
    [view addSubview:_photo];
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = [NSNumber numberWithFloat:0.5];
    pulse.toValue = [NSNumber numberWithFloat:0.25];
    pulse.duration = 0.6;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_photo.layer addAnimation:pulse forKey:@"breathe"];
    for (int i = 0; i < 2; i++) {
        UISwipeGestureRecognizer *swipe = [[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)] autorelease];
        swipe.direction = i ? UISwipeGestureRecognizerDirectionRight : UISwipeGestureRecognizerDirectionLeft;
        [_photo addGestureRecognizer:swipe];
    }

    // The blends in a row that settles with one in the middle, fading out at both ends.
    UIView *strip = _strip = [[[UIView alloc] initWithFrame:CGRectMake(0, 440, 320, kPill)] autorelease];
    strip.alpha = 0;
    strip.userInteractionEnabled = NO;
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
}

// The shots are read and blended once the screen has slid in, so the slide stays smooth.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_started) return;
    _started = YES;
    NSData *first = _firstShot, *second = _secondShot;
    int blend = _blend;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        UIImage *a = Fitted([UIImage imageWithData:first], kPhoto.size.height, 0);
        UIImage *b = Fitted([UIImage imageWithData:second], kPhoto.size.height, 0);
        UIImage *photo = Blend(a, b, blend, FitSize(a.size, kPhoto.size), 0);
        dispatch_async(dispatch_get_main_queue(), ^{ [self developedFirst:a second:b photo:photo]; });
        [pool drain];
    });
}

// The photo comes through the preview, and the blends and buttons come up around it.
- (void)developedFirst:(UIImage *)first second:(UIImage *)second photo:(UIImage *)photo {
    _first = [first retain];
    _second = [second retain];
    _ready = YES;
    [_photo.layer removeAnimationForKey:@"breathe"];
    [UIView transitionWithView:_photo duration:0.4 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ _photo.image = photo; } completion:nil];
    BOOL ordered = BlendIsOrdered(_blend);
    _swap.hidden = !ordered;
    [UIView animateWithDuration:0.4 animations:^{
        _photo.alpha = 1;
        _photo.frame = PhotoFrame(_first.size);
        _strip.alpha = _save.alpha = 1;
        _swap.alpha = ordered ? 1 : 0;
    } completion:^(BOOL finished) {
        _photo.userInteractionEnabled = _strip.userInteractionEnabled = YES;
        if (_centered != _blend) [self show:_centered]; // the row was moved while it worked
    }];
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
    if (!_ready) return;
    _photo.frame = PhotoFrame(_first.size); // the first shot's shape, as saving makes it
    _photo.image = Blend(_first, _second, blend, _photo.frame.size, 0);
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

- (void)pick:(UIButton *)pill { if (_ready && !_saving) [self settleOn:pill.tag]; }

- (void)swipe:(UISwipeGestureRecognizer *)swipe {
    if (!_ready || _saving) return;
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
    if (!_ready || _saving) return;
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

// While saving, everything else steps back and can't be touched.
- (void)lock:(BOOL)locked {
    _photo.userInteractionEnabled = _strip.userInteractionEnabled = _close.enabled = _swap.enabled = !locked;
    [UIView animateWithDuration:0.25 animations:^{
        _strip.alpha = _close.alpha = locked ? 0.3 : 1;
        _swap.alpha = !locked && BlendIsOrdered(_blend) ? 1 : 0;
    }];
}

// Save spins while the full size photo is made, then says Saved, and the camera takes it from there.
- (void)save {
    if (_saving || !_ready) return;
    _saving = YES;
    if (_centered != _blend) [self show:_centered]; // saved before the row settled
    [self lock:YES];
    [_save setTitle:nil forState:UIControlStateNormal];
    [_spinner startAnimating];
    [Exposure saveFirst:_firstShot second:_secondShot blend:_blend done:^(Exposure *saved) {
        [_spinner stopAnimating];
        if (!saved) {
            _saving = NO;
            [self lock:NO];
            [_save setTitle:@"Retry" forState:UIControlStateNormal];
            return;
        }
        [UIView animateWithDuration:0.2 animations:^{
            _save.frame = CGRectMake(304 - 86, 9, 86, 32);
            [_save setImage:GlyphImage(GlyphCheck, Black()) forState:UIControlStateNormal];
            [_save setTitle:@"Saved" forState:UIControlStateNormal];
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self.navigationController popViewControllerAnimated:YES];
        });
    }];
}

- (void)dealloc {
    [_firstShot release];
    [_secondShot release];
    [_first release];
    [_second release];
    [_preview release];
    [super dealloc];
}

@end
