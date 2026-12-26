#import "CameraController.h"
#import "Camera.h"
#import "Exposure.h"
#import "GalleryController.h"
#import "Palette.h"
#import "ResultController.h"
#import "Theme.h"
#import <QuartzCore/QuartzCore.h>

static const CGRect kFrame = { { 10, 8 }, { 300, 400 } }; // 3:4, like the photos
static const CGFloat kShutter = 64;

// The shutter: an ivory ring around a disc, ivory for the first shot and the first shot's light, in gray, for the second.
static UIImage *ShutterImage(UIImage *palette) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(kShutter, kShutter), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    [Text() setStroke];
    CGContextSetLineWidth(c, 3);
    CGContextStrokeEllipseInRect(c, CGRectMake(1.5, 1.5, kShutter - 3, kShutter - 3));
    CGRect disc = CGRectMake(7, 7, kShutter - 14, kShutter - 14);
    if (palette) {
        CGContextAddEllipseInRect(c, disc);
        CGContextClip(c);
        CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
        [palette drawInRect:disc];
    } else {
        [Text() setFill];
        CGContextFillEllipseInRect(c, disc);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

// Two curved arrows chasing each other round: switch cameras.
static UIImage *FlipImage(void) {
    const CGFloat side = 24, r = 8.5, mid = side / 2;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    [Text() set];
    CGContextSetLineWidth(c, 2);
    CGContextSetLineCap(c, kCGLineCapRound);
    for (int i = 0; i < 2; i++) {
        CGFloat start = M_PI * (i ? 1.15 : 0.15), end = start + M_PI * 0.7;
        CGContextAddArc(c, mid, mid, r, start, end, 0);
        CGContextStrokePath(c);
        CGPoint tip = CGPointMake(mid + r * cos(end), mid + r * sin(end));
        CGFloat along = end + M_PI / 2; // the way the arrow travels
        CGContextMoveToPoint(c, tip.x + 4 * cos(along), tip.y + 4 * sin(along));
        CGContextAddLineToPoint(c, tip.x - 2 * cos(along) + 3.3 * cos(end), tip.y - 2 * sin(along) + 3.3 * sin(end));
        CGContextAddLineToPoint(c, tip.x - 2 * cos(along) - 3.3 * cos(end), tip.y - 2 * sin(along) - 3.3 * sin(end));
        CGContextFillPath(c);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

// A bare icon on top of the picture, with a soft shadow so it shows on light photos too.
static UIButton *AddOverlayButton(UIView *view, CGPoint center, UIImage *icon, id target, SEL action) {
    UIButton *button = AddGhost(view, center, icon, target, action);
    button.layer.shadowColor = [UIColor blackColor].CGColor;
    button.layer.shadowOpacity = 0.6;
    button.layer.shadowRadius = 3;
    button.layer.shadowOffset = CGSizeZero;
    return button;
}

@implementation CameraController {
    Camera *_camera;
    UIView *_frame;
    UIImageView *_ghost, *_galleryThumb;
    UILabel *_step, *_stepNote, *_opacity;
    UIButton *_shutter, *_redo, *_flip, *_gallery;
    NSData *_first;
    UIImage *_firstPalette;
    BOOL _shooting;
}

- (void)loadView {
    UIView *view = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)] autorelease];
    view.backgroundColor = Black();
    self.view = view;

    _camera = [[Camera alloc] init];
    _frame = [[[UIView alloc] initWithFrame:kFrame] autorelease];
    _frame.backgroundColor = Raised();
    Round(_frame, 16);
    [view addSubview:_frame];
    _camera.preview.frame = _frame.bounds;
    [_frame.layer addSublayer:_camera.preview];
    if (!_camera.ready) {
        UILabel *none = AddLabel(_frame, CGRectMake(0, 190, 300, 20), Sans(14), Dim());
        none.text = @"No camera";
        none.textAlignment = NSTextAlignmentCenter;
    }
    [_frame addGestureRecognizer:[[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(focus:)] autorelease]];
    [_frame addGestureRecognizer:[[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(fade:)] autorelease]];

    _ghost = [[[UIImageView alloc] initWithFrame:_frame.bounds] autorelease];
    _ghost.alpha = 0.5;
    [_frame addSubview:_ghost];

    _redo = AddOverlayButton(_frame, CGPointMake(28, 28), GlyphImage(GlyphClose, Text()), self, @selector(redo));
    _flip = AddOverlayButton(_frame, CGPointMake(300 - 28, 28), FlipImage(), self, @selector(flip));

    _opacity = AddLabel(_frame, CGRectMake(105, 15, 90, 24), Sans(12), Text());
    _opacity.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    _opacity.textAlignment = NSTextAlignmentCenter;
    Round(_opacity, 12);
    _opacity.alpha = 0;

    _shutter = [UIButton buttonWithType:UIButtonTypeCustom];
    _shutter.frame = CGRectMake(160 - kShutter / 2, 444 - kShutter / 2, kShutter, kShutter);
    [_shutter addTarget:self action:@selector(shoot) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_shutter];

    _gallery = [UIButton buttonWithType:UIButtonTypeCustom];
    _gallery.frame = CGRectMake(24, 422, 44, 44);
    _gallery.backgroundColor = Raised();
    Round(_gallery, 10);
    _galleryThumb = [[[UIImageView alloc] initWithFrame:_gallery.bounds] autorelease];
    _galleryThumb.userInteractionEnabled = NO;
    [_gallery addSubview:_galleryThumb];
    [_gallery addTarget:self action:@selector(openGallery) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_gallery];

    // Which exposure is next, to the right of the shutter.
    _step = AddLabel(view, CGRectMake(208, 423, 100, 24), Display(20), Text());
    _stepNote = AddLabel(view, CGRectMake(208, 447, 100, 16), Sans(12), Dim());
    _stepNote.text = @"exposure";
    [self showStep];
}

- (void)showStep {
    BOOL second = _first != nil;
    _step.text = second ? @"Second" : @"First";
    _ghost.hidden = !second;
    _redo.hidden = !second;
    [_shutter setImage:ShutterImage(second ? _firstPalette : nil) forState:UIControlStateNormal];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSString *path = [[Exposure latest] thumbPath];
    _galleryThumb.image = path ? [UIImage imageWithContentsOfFile:path] : nil;
    [self showStep];
    [_camera start];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_camera stop];
}

- (void)focus:(UITapGestureRecognizer *)tap {
    CGPoint p = [tap locationInView:_frame];
    CGFloat x = p.x / kFrame.size.width;
    [_camera focusAt:CGPointMake(_camera.front ? 1 - x : x, p.y / kFrame.size.height)];
    UIView *ring = [[[UIView alloc] initWithFrame:CGRectMake(p.x - 30, p.y - 30, 60, 60)] autorelease];
    ring.layer.borderColor = Text().CGColor;
    ring.layer.borderWidth = 1.5;
    ring.layer.cornerRadius = 30;
    ring.userInteractionEnabled = NO;
    [_frame addSubview:ring];
    [UIView animateWithDuration:0.6 delay:0.3 options:0 animations:^{ ring.alpha = 0; } completion:^(BOOL finished) { [ring removeFromSuperview]; }];
}

// Sliding a finger across the picture fades the ghost in and out.
- (void)fade:(UIPanGestureRecognizer *)pan {
    if (!_first) return;
    CGFloat dx = [pan translationInView:_frame].x;
    [pan setTranslation:CGPointZero inView:_frame];
    _ghost.alpha = MIN(0.9, MAX(0.1, _ghost.alpha + dx / 300));
    _opacity.text = [NSString stringWithFormat:@"Ghost %d%%", (int)(_ghost.alpha * 100 + 0.5)];
    BOOL done = pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled;
    [UIView animateWithDuration:done ? 0.6 : 0.1 delay:done ? 0.5 : 0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ _opacity.alpha = done ? 0 : 1; } completion:nil];
}

- (void)flip {
    if (_shooting) return;
    [UIView transitionWithView:_frame duration:0.4
                       options:_camera.front ? UIViewAnimationOptionTransitionFlipFromLeft : UIViewAnimationOptionTransitionFlipFromRight
                    animations:^{ [_camera flip]; } completion:nil];
}

- (void)shoot {
    if (_shooting || !_camera.ready) return;
    _shooting = YES;
    _shutter.enabled = NO;
    UIView *flash = [[[UIView alloc] initWithFrame:_frame.bounds] autorelease];
    flash.backgroundColor = Black();
    flash.userInteractionEnabled = NO;
    [_frame addSubview:flash];
    [UIView animateWithDuration:0.35 animations:^{ flash.alpha = 0; } completion:^(BOOL finished) { [flash removeFromSuperview]; }];
    [_camera shoot:^(NSData *jpeg, UIImageOrientation turn) {
        _shooting = NO;
        _shutter.enabled = YES;
        if (!jpeg) return;
        if (!_first) {
            _first = [jpeg retain];
            // Turned back the way the preview showed it, so a sideways shot lines up with a sideways phone.
            UIImage *upright = Fitted([UIImage imageWithData:jpeg], 400, 0);
            UIImage *turned = [UIImage imageWithCGImage:upright.CGImage scale:upright.scale orientation:turn];
            _ghost.image = Filled(turned, kFrame.size, 0);
            [_firstPalette release];
            _firstPalette = [GrayFrom(_ghost.image) retain];
            [self showStep];
            return;
        }
        ResultController *result = [[[ResultController alloc] initWithFirst:_first second:jpeg blend:0] autorelease];
        [self redo];
        [self.navigationController pushViewController:result animated:YES];
    }];
}

- (void)redo {
    [_first release];
    _first = nil;
    [_firstPalette release];
    _firstPalette = nil;
    _ghost.image = nil;
    [self showStep];
}

- (void)openGallery {
    [self.navigationController pushViewController:[[[GalleryController alloc] init] autorelease] animated:YES];
}

- (void)dealloc {
    [_camera release];
    [_first release];
    [_firstPalette release];
    [super dealloc];
}

@end
