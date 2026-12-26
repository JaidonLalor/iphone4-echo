#import "ResultController.h"
#import "Blend.h"
#import "CameraController.h"
#import "Exposure.h"
#import "Palette.h"
#import "Slider.h"
#import "Theme.h"
#import <QuartzCore/QuartzCore.h>

static const CGRect kPhoto = { { 16, 50 }, { 288, 384 } }; // the most it can fill; wide ones sit in the middle
static const CGRect kEdited = { { 16, 54 }, { 288, 330 } }; // the same while editing, with room for the slider
static const CGFloat kPill = 34, kChip = 34;

enum { Bright, Contrast, Color, Opacity, ToolCount };
static NSString *const kTools[ToolCount] = { @"Bright", @"Contrast", @"Color", @"Opacity" };

@interface ResultController () <UIScrollViewDelegate, UIGestureRecognizerDelegate>
- (void)redraw:(BOOL)quick;
@end

@implementation ResultController {
    Exposure *_old; // the one being edited again, if it is
    Shot *_shots[2];
    UIImage *_rough[2], *_sharp[2]; // small for while a finger is down, larger for when it lifts; nil until they're read
    Look _looks[2];
    CGContextRef _under; // the first shot's layer, kept while only the second changes
    Look _underLook;
    CGSize _underSize;
    CGFloat _underScale;
    UIImage *_preview;
    int _blend, _centered;
    UIImageView *_photo;
    UIView *_kept, *_strip, *_tools;
    UIScrollView *_modes;
    UIButton *_pills[BlendCount], *_toolPills[ToolCount], *_chips[2], *_save, *_done, *_replace, *_swap, *_close;
    UIView *_ring;
    Slider *_slider;
    UIActivityIndicatorView *_spinner;
    // How fast a finger is moving the blends, in points a second, to guess where it means to stop.
    CGFloat _lastX, _speed;
    CFTimeInterval _lastTime;
    BOOL _started, _ready, _saving;
    // Editing: which shot (-1 for neither), what the slider changes, and where a finger has pulled the
    // shot to before it is held back at the edges.
    int _editing, _tool;
    Look _pulled, _from, _to;
    CADisplayLink *_spring;
    CFTimeInterval _springStart;
}

- (id)initWithFirst:(Shot *)first second:(Shot *)second preview:(UIImage *)preview {
    if (!(self = [super init])) return nil;
    _shots[0] = [first retain];
    _shots[1] = [second retain];
    _looks[0] = _looks[1] = kPlain;
    _preview = [preview retain];
    _editing = -1;
    return self;
}

- (id)initWithExposure:(Exposure *)exposure preview:(UIImage *)preview {
    if (!(self = [self initWithFirst:[exposure firstShot] second:[exposure secondShot] preview:preview])) return nil;
    if (!_shots[0] || !_shots[1]) {
        [self release];
        return nil;
    }
    _old = [exposure retain];
    _blend = exposure.blend;
    _looks[0] = exposure.firstLook;
    _looks[1] = exposure.secondLook;
    return self;
}

static CGRect Within(CGRect box, CGSize shape) {
    CGSize size = FitSize(shape, box.size);
    return CGRectMake(160 - size.width / 2, round(CGRectGetMidY(box) - size.height / 2), size.width, size.height);
}

- (CGRect)photoFrame { return Within(_editing < 0 ? kPhoto : kEdited, PhotoShape(_rough[0].size, _rough[1].size)); }

// A row of pills has the one in use lit.
static void Light(UIButton *pill, BOOL lit) {
    pill.backgroundColor = lit ? Lit() : [UIColor clearColor];
    [pill setTitleColor:lit ? Text() : Dim() forState:UIControlStateNormal];
}

// Kept for the same reason as the camera's: the camera can cover this one, edits and all.
- (void)loadView {
    if (_kept) {
        self.view = _kept;
        return;
    }
    UIView *view = _kept = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    view.backgroundColor = Black();
    self.view = view;

    _close = AddGhost(view, CGPointMake(26, 25), GlyphImage(GlyphClose, Text()), self, @selector(discard));
    _swap = AddPill(view, CGRectMake(178, 9, 54, 32), @"Swap", NO, self, @selector(swap));
    _save = AddPill(view, CGRectMake(238, 9, 66, 32), @"Save", YES, self, @selector(save));
    _save.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, 0); // room beside the check once it's saved
    _done = AddPill(view, CGRectMake(238, 9, 66, 32), @"Done", YES, self, @selector(finish));
    _replace = AddPill(view, CGRectMake(156, 9, 76, 32), @"Replace", NO, self, @selector(replace));
    _replace.backgroundColor = Lit();
    [_replace setTitleColor:Text() forState:UIControlStateNormal];
    _done.alpha = _replace.alpha = 0;

    // The two shots, each a button to edit it.
    _ring = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, kChip + 8, kChip + 8)] autorelease];
    _ring.layer.borderWidth = 2;
    _ring.layer.cornerRadius = 12;
    _ring.alpha = 0;
    _ring.userInteractionEnabled = NO;
    [view addSubview:_ring];
    for (int i = 0; i < 2; i++) {
        UIButton *chip = _chips[i] = [UIButton buttonWithType:UIButtonTypeCustom];
        chip.frame = CGRectMake(62 + i * (kChip + 12), 8, kChip, kChip);
        chip.tag = i;
        chip.alpha = 0;
        chip.adjustsImageWhenHighlighted = NO;
        Round(chip, 9);
        [chip addTarget:self action:@selector(tapChip:) forControlEvents:UIControlEventTouchUpInside];
        [view addSubview:chip];
    }
    _spinner = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray] autorelease];
    _spinner.center = CGPointMake(33, 16);
    _spinner.hidesWhenStopped = YES;
    [_save addSubview:_spinner];
    _swap.alpha = _save.alpha = 0; // until there is something to save

    // Until the shots are blended: the preview, faint and breathing, in the shape the photo will be.
    _photo = [[[UIImageView alloc] initWithFrame:_preview ? Within(kPhoto, PhotoShape(_preview.size, _preview.size)) : kPhoto] autorelease];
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
        swipe.delegate = self;
        [_photo addGestureRecognizer:swipe];
    }
    UIPanGestureRecognizer *drag = [[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)] autorelease];
    UIPinchGestureRecognizer *pinch = [[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinch:)] autorelease];
    UITapGestureRecognizer *twice = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(recenter)] autorelease];
    twice.numberOfTapsRequired = 2;
    drag.delegate = pinch.delegate = twice.delegate = self;
    [_photo addGestureRecognizer:drag];
    [_photo addGestureRecognizer:pinch];
    [_photo addGestureRecognizer:twice];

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

    // In the blends' place while a shot is edited: what to change, and above it by how much.
    _tools = [[[UIView alloc] initWithFrame:CGRectMake(0, 390, 320, 84)] autorelease];
    _tools.alpha = 0;
    _tools.userInteractionEnabled = NO;
    [view addSubview:_tools];
    _slider = [[[Slider alloc] initWithFrame:CGRectMake(28, 0, 264, 44)] autorelease];
    [_slider addTarget:self action:@selector(slide) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(slid) forControlEvents:UIControlEventEditingDidEnd];
    [_tools addSubview:_slider];
    CGFloat widths[ToolCount], total = 4 * (ToolCount - 1);
    for (int i = 0; i < ToolCount; i++) total += widths[i] = [kTools[i] sizeWithFont:Display(15)].width + 22;
    x = round(160 - total / 2);
    for (int i = 0; i < ToolCount; i++) {
        _toolPills[i] = AddPill(_tools, CGRectMake(x, 50, widths[i], kPill), kTools[i], NO, self, @selector(pickTool:));
        _toolPills[i].titleLabel.font = Display(15);
        _toolPills[i].tag = i;
        x += widths[i] + 4;
    }
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    CGContextRelease(_under);
    _under = NULL;
}

// The sizes of a shot that are used here, each retained.
static void Read(Shot *shot, UIImage **sharp, UIImage **rough, UIImage **chip) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    *sharp = [[shot reduced] retain];
    *rough = [Fitted(*sharp, 480, 1) retain];
    *chip = [Filled(*rough, CGSizeMake(kChip, kChip), 0) retain];
    [pool drain];
}

// The shots are read and blended once the screen has slid in, so the slide stays smooth.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_started) return;
    _started = YES;
    Shot *first = _shots[0], *second = _shots[1];
    Look firstLook = _looks[0], secondLook = _looks[1];
    int blend = _blend;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        UIImage *sharp[2], *rough[2], *chips[2];
        Shot *shots[2] = { first, second };
        for (int i = 0; i < 2; i++) Read(shots[i], &sharp[i], &rough[i], &chips[i]);
        CGSize size = Within(kPhoto, PhotoShape(rough[0].size, rough[1].size)).size;
        CGFloat scale = [UIScreen mainScreen].scale;
        CGContextRef under = NewLayer(sharp[0], firstLook, size, scale, NO), over = NewLayer(sharp[1], secondLook, size, scale, NO);
        Lay(under, over, firstLook.opacity, secondLook.opacity, blend);
        UIImage *photo = LayerImage(under, scale);
        CGContextRelease(under);
        CGContextRelease(over);
        UIImage *a = sharp[0], *b = sharp[1], *c = rough[0], *d = rough[1], *e = chips[0], *f = chips[1];
        dispatch_async(dispatch_get_main_queue(), ^{
            _sharp[0] = a, _sharp[1] = b, _rough[0] = c, _rough[1] = d; // already retained
            [_chips[0] setImage:e forState:UIControlStateNormal];
            [_chips[1] setImage:f forState:UIControlStateNormal];
            [e release];
            [f release];
            [self developed:photo];
            [first settle];
            [second settle];
        });
        [pool drain];
    });
}

// The photo comes through the preview, and the blends and buttons come up around it.
- (void)developed:(UIImage *)photo {
    _ready = YES;
    [_photo.layer removeAnimationForKey:@"breathe"];
    [UIView transitionWithView:_photo duration:0.4 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ _photo.image = photo; } completion:nil];
    BOOL ordered = BlendIsOrdered(_blend);
    _swap.hidden = !ordered;
    [UIView animateWithDuration:0.4 animations:^{
        _photo.alpha = 1;
        _photo.frame = [self photoFrame];
        _strip.alpha = _save.alpha = _chips[0].alpha = _chips[1].alpha = 1;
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
        Light(_pills[i], i == blend);
    }
}

// Blends the photo again; slower, so it waits for the row to settle.
- (void)show:(int)blend {
    _blend = blend;
    if (!_ready) return;
    [self redraw:NO];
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
    if (!_ready || _saving || _editing >= 0) return;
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

#pragma mark - Editing a shot

static BOOL SameLayer(Look a, Look b) {
    return a.bright == b.bright && a.contrast == b.contrast && a.color == b.color && a.zoom == b.zoom && a.x == b.x && a.y == b.y;
}

// The photo as it now is. Quick is half as sharp, to keep up with a finger.
- (void)redraw:(BOOL)quick {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(sharpen) object:nil];
    if (!_ready) return;
    CGSize size = [self photoFrame].size;
    CGFloat scale = quick ? 1 : [UIScreen mainScreen].scale;
    UIImage **shots = quick ? _rough : _sharp;
    if (!_under || _underScale != scale || !CGSizeEqualToSize(_underSize, size) || !SameLayer(_underLook, _looks[0])) {
        CGContextRelease(_under);
        _under = NewLayer(shots[0], _looks[0], size, scale, quick);
        _underLook = _looks[0];
        _underSize = size;
        _underScale = scale;
    }
    CGContextRef over = NewLayer(shots[1], _looks[1], size, scale, quick);
    CGContextRef photo = _under && over ? NewLayer(nil, kPlain, size, scale, quick) : NULL;
    if (photo) {
        memcpy(CGBitmapContextGetData(photo), CGBitmapContextGetData(_under), CGBitmapContextGetBytesPerRow(_under) * CGBitmapContextGetHeight(_under));
        Lay(photo, over, _looks[0].opacity, _looks[1].opacity, _blend);
        _photo.image = LayerImage(photo, scale);
    }
    CGContextRelease(photo);
    CGContextRelease(over);
}

// Sharp takes a quarter of a second, so it waits until the finger has been away a moment.
- (void)sharpen { [self redraw:NO]; }
- (void)sharpenSoon { [self performSelector:@selector(sharpen) withObject:nil afterDelay:0.15]; }

- (void)tapChip:(UIButton *)chip {
    if (!_ready || _saving) return;
    if (_editing < 0 && _centered != _blend) [self show:_centered];
    [self edit:chip.tag == _editing ? -1 : chip.tag];
}

- (void)finish { [self edit:-1]; }

// Takes this shot over, with the other one as the ghost, as it now sits.
- (void)replace {
    if (_editing < 0) return;
    [self stopSpring:YES];
    int shot = _editing, other = 1 - shot;
    CGContextRef layer = NewLayer(_rough[other], _looks[other], FitSize([self photoFrame].size, CGSizeMake(400, 400)), 1, NO);
    UIImage *ghost = LayerImage(layer, 1);
    CGContextRelease(layer);
    CameraController *camera = [[[CameraController alloc] initReplacingUnder:ghost done:^(Shot *new) { [self put:new at:shot]; }] autorelease];
    [self.navigationController pushViewController:camera animated:YES];
}

// The new shot starts out unedited. The old one is only gone for good once this is saved.
- (void)put:(Shot *)new at:(int)shot {
    self.view.userInteractionEnabled = NO;
    _photo.alpha = 0.4;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        UIImage *sharp, *rough, *chip;
        Read(new, &sharp, &rough, &chip);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.view.userInteractionEnabled = YES;
            if (sharp) {
                [_shots[shot] release];
                [_sharp[shot] release];
                [_rough[shot] release];
                _shots[shot] = [new retain];
                [new settle];
                _sharp[shot] = sharp; // already retained
                _rough[shot] = rough;
                _looks[shot] = kPlain;
                CGContextRelease(_under);
                _under = NULL;
                [_chips[shot] setImage:chip forState:UIControlStateNormal];
                [chip release];
                // The other shot may sit in a photo of another shape now.
                _looks[1 - shot] = Settled(_looks[1 - shot], _rough[1 - shot].size, [self photoFrame].size);
                [self pickTool:_toolPills[_tool]];
                [self redraw:NO];
            }
            [UIView animateWithDuration:0.3 animations:^{
                _photo.alpha = 1;
                _photo.frame = [self photoFrame];
            }];
        });
    });
}

// Turns to a shot, or back to the blends with -1.
- (void)edit:(int)shot {
    [self stopSpring:YES];
    BOOL was = _editing >= 0, is = shot >= 0;
    if (is && !was) { // the color comes from the photo as it was when editing began
        UIColor *accent = Accent(_photo.image);
        _done.backgroundColor = accent;
        _ring.layer.borderColor = accent.CGColor;
    }
    _editing = shot;
    if (is) {
        [self pickTool:_toolPills[_tool]];
        if (!was) _ring.center = _chips[shot].center;
    }
    _strip.userInteractionEnabled = _close.enabled = _swap.enabled = !is;
    _tools.userInteractionEnabled = _done.enabled = _replace.enabled = is;
    // Save waits a moment, so tapping Done twice doesn't also save.
    _save.enabled = NO;
    if (!is) [self performSelector:@selector(allowSave) withObject:nil afterDelay:0.6];
    [UIView animateWithDuration:0.25 animations:^{
        _photo.frame = [self photoFrame];
        _strip.alpha = _save.alpha = _close.alpha = is ? 0 : 1;
        _swap.alpha = !is && BlendIsOrdered(_blend) ? 1 : 0;
        _tools.alpha = _done.alpha = _replace.alpha = _ring.alpha = is ? 1 : 0;
        if (is) _ring.center = _chips[shot].center;
    } completion:^(BOOL finished) { if (was != is) [self sharpenSoon]; }];
}

- (void)allowSave { _save.enabled = _editing < 0; }

- (void)pickTool:(UIButton *)pill {
    BOOL same = _tool == pill.tag;
    _tool = pill.tag;
    for (int i = 0; i < ToolCount; i++) Light(_toolPills[i], i == _tool);
    Look look = _looks[_editing];
    CGFloat value = _tool == Bright ? look.bright : _tool == Contrast ? look.contrast : _tool == Color ? look.color : look.opacity;
    [_slider setValue:value low:_tool == Opacity ? 0 : -1 rest:_tool == Opacity ? 1 : 0 animated:!same || _tools.alpha > 0];
}

- (void)slide {
    if (_editing < 0) return;
    [self stopSpring:YES];
    Look *look = &_looks[_editing];
    *(_tool == Bright ? &look->bright : _tool == Contrast ? &look->contrast : _tool == Color ? &look->color : &look->opacity) = _slider.value;
    [self redraw:YES];
}

- (void)slid { [self sharpenSoon]; }

// Swipes are for the blends; dragging, pinching and two taps for a shot being edited.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return _ready && !_saving && [recognizer isKindOfClass:[UISwipeGestureRecognizer class]] == (_editing < 0);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b { return YES; }

- (Look)settled:(Look)look { return Settled(look, _rough[_editing].size, [self photoFrame].size); }

// Follows the finger, but only part of the way once it would leave a gap.
- (void)pull {
    Look held = [self settled:_pulled], look = _pulled;
    look.zoom = held.zoom + (look.zoom - held.zoom) * 0.4;
    look.x = held.x + (look.x - held.x) * 0.35;
    look.y = held.y + (look.y - held.y) * 0.35;
    _looks[_editing] = look;
    [self redraw:YES];
}

- (void)grab:(UIGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    if (_spring) {
        [self stopSpring:NO];
        _pulled = _looks[_editing];
    }
    // Joining a gesture already under way carries on from it.
    for (UIGestureRecognizer *other in _photo.gestureRecognizers)
        if (other != gesture && (other.state == UIGestureRecognizerStateChanged || other.state == UIGestureRecognizerStateBegan)) return;
    _pulled = _looks[_editing];
}

// The last finger's gesture to end lets the shot go; until then the other one still has it.
- (void)letGo:(UIGestureRecognizer *)gesture {
    for (UIGestureRecognizer *other in _photo.gestureRecognizers)
        if (other != gesture && other.state == UIGestureRecognizerStateChanged) return;
    [self springTo:[self settled:_pulled]];
}

static BOOL Over(UIGestureRecognizer *gesture) {
    return gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled;
}

- (void)drag:(UIPanGestureRecognizer *)drag {
    if (_editing < 0) return;
    [self grab:drag];
    CGPoint by = [drag translationInView:_photo];
    [drag setTranslation:CGPointZero inView:_photo];
    if (Over(drag)) {
        [self letGo:drag];
        return;
    }
    _pulled.x += by.x / _photo.bounds.size.width;
    _pulled.y += by.y / _photo.bounds.size.height;
    [self pull];
}

// Zooms about the point between the fingers.
- (void)pinch:(UIPinchGestureRecognizer *)pinch {
    if (_editing < 0) return;
    [self grab:pinch];
    if (Over(pinch)) {
        [self letGo:pinch];
        return;
    }
    CGFloat zoom = MIN(7, MAX(0.5, _pulled.zoom * pinch.scale)), by = zoom / _pulled.zoom;
    pinch.scale = 1;
    if (pinch.numberOfTouches < 2) return;
    CGPoint at = [pinch locationInView:_photo];
    CGFloat x = at.x / _photo.bounds.size.width - 0.5, y = at.y / _photo.bounds.size.height - 0.5;
    _pulled.zoom = zoom;
    _pulled.x = x - (x - _pulled.x) * by;
    _pulled.y = y - (y - _pulled.y) * by;
    [self pull];
}

- (void)recenter {
    if (_editing < 0) return;
    Look look = _looks[_editing];
    look.zoom = 1;
    look.x = look.y = 0;
    [self springTo:look];
}

- (void)springTo:(Look)look {
    [self stopSpring:NO];
    _from = _looks[_editing];
    _pulled = _to = look;
    if (SameLayer(_from, _to)) {
        [self sharpenSoon];
        return;
    }
    _springStart = CACurrentMediaTime();
    _spring = [CADisplayLink displayLinkWithTarget:self selector:@selector(spring)]; // it holds on to self until stopped
    [_spring addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)spring {
    CGFloat t = MIN(1, (CACurrentMediaTime() - _springStart) / 0.25), left = (1 - t) * (1 - t) * (1 - t);
    if (t >= 1) {
        [self stopSpring:YES];
        [self redraw:YES];
        [self sharpenSoon];
        return;
    }
    Look *look = &_looks[_editing];
    look->zoom = _to.zoom + (_from.zoom - _to.zoom) * left;
    look->x = _to.x + (_from.x - _to.x) * left;
    look->y = _to.y + (_from.y - _to.y) * left;
    [self redraw:YES];
}

- (void)stopSpring:(BOOL)arrive {
    if (!_spring) return;
    [_spring invalidate];
    _spring = nil;
    if (!arrive) return;
    _looks[_editing].zoom = _to.zoom;
    _looks[_editing].x = _to.x;
    _looks[_editing].y = _to.y;
}

#pragma mark - Buttons

- (void)swap {
    if (!_ready || _saving) return;
    Shot *shot = _shots[0];
    _shots[0] = _shots[1];
    _shots[1] = shot;
    UIImage *image = _sharp[0];
    _sharp[0] = _sharp[1];
    _sharp[1] = image;
    image = _rough[0];
    _rough[0] = _rough[1];
    _rough[1] = image;
    Look look = _looks[0];
    _looks[0] = _looks[1];
    _looks[1] = look;
    CGContextRelease(_under);
    _under = NULL;
    // The shots trade places at the top too.
    UIButton *chip = _chips[0];
    _chips[0] = _chips[1];
    _chips[1] = chip;
    CGPoint center = _chips[0].center;
    [UIView animateWithDuration:0.25 animations:^{
        _chips[0].center = _chips[1].center;
        _chips[1].center = center;
    }];
    _chips[0].tag = 0;
    _chips[1].tag = 1;
    [self show:_blend];
}

- (void)discard {
    if (!_saving) [self.navigationController popViewControllerAnimated:YES];
}

// While saving, everything else steps back and can't be touched.
- (void)lock:(BOOL)locked {
    _photo.userInteractionEnabled = _strip.userInteractionEnabled = _close.enabled = _swap.enabled = _chips[0].enabled = _chips[1].enabled = !locked;
    [UIView animateWithDuration:0.25 animations:^{
        _strip.alpha = _close.alpha = _chips[0].alpha = _chips[1].alpha = locked ? 0.3 : 1;
        _swap.alpha = !locked && BlendIsOrdered(_blend) ? 1 : 0;
    }];
}

// Save spins while the full size photo is made, then says Saved, and the camera takes it from there.
- (void)save {
    if (_saving || !_ready || _editing >= 0) return;
    _saving = YES;
    if (_centered != _blend) [self show:_centered]; // saved before the row settled
    [self lock:YES];
    [_save setTitle:nil forState:UIControlStateNormal];
    [_spinner startAnimating];
    [Exposure saveFirst:_shots[0] look:_looks[0] second:_shots[1] look:_looks[1] blend:_blend replacing:_old done:^(Exposure *saved) {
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
    for (int i = 0; i < 2; i++) {
        [_shots[i] release];
        [_sharp[i] release];
        [_rough[i] release];
    }
    CGContextRelease(_under);
    [_old release];
    [_kept release];
    [_preview release];
    [super dealloc];
}

@end
