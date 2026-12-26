#import "CameraController.h"
#import "Camera.h"
#import "Exposure.h"
#import "GalleryController.h"
#import "ResultController.h"
#import "Shot.h"
#import "Theme.h"
#import <QuartzCore/QuartzCore.h>

// The camera screen: the picture in a rounded frame, flip at its top left, a photo from the phone
// instead at its bottom left and, once there is a first shot, an X at its top right to start again. Below it the gallery, the shutter, and the flash.
// After the first shot, the photo shrinks into the shutter's middle and stays there, and a ghost of it
// sits over the picture to line the second one up. No words: the shutter says which shot is next.

static const CGRect kFrame = { { 10, 8 }, { 300, 400 } }; // 3:4, like the photos
static const CGPoint kShutterAt = { 160, 444 };
static const CGFloat kShutter = 64, kDisc = 50, kGhost = 0.5;

// The shutter's ring; the disc inside it is a view of its own, so it can hold the first shot.
static UIImage *RingImage(void) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(kShutter, kShutter), NO, 0);
    [Text() setStroke];
    CGContextSetLineWidth(UIGraphicsGetCurrentContext(), 3);
    CGContextStrokeEllipseInRect(UIGraphicsGetCurrentContext(), CGRectMake(1.5, 1.5, kShutter - 3, kShutter - 3));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

// A lightning bolt: filled ivory when the flash is on, a gray outline struck through when it's off.
static UIImage *FlashImage(BOOL on) {
    const CGFloat side = 24;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSetLineJoin(c, kCGLineJoinRound);
    CGContextSetLineCap(c, kCGLineCapRound);
    const CGPoint bolt[] = { {13.5, 2}, {5, 13.5}, {11, 13.5}, {9.5, 22}, {18.5, 10}, {12.5, 10} };
    CGContextAddLines(c, bolt, 6);
    CGContextClosePath(c);
    if (on) {
        [Text() setFill];
        CGContextFillPath(c);
    } else {
        [Dim() setStroke];
        CGContextSetLineWidth(c, 1.7);
        CGContextStrokePath(c);
        // The strike, with a gap of black either side so it reads over the outline.
        CGContextMoveToPoint(c, 4, 4);
        CGContextAddLineToPoint(c, side - 4, side - 4);
        [Black() setStroke];
        CGContextSetLineWidth(c, 5);
        CGContextStrokePath(c);
        CGContextMoveToPoint(c, 4, 4);
        CGContextAddLineToPoint(c, side - 4, side - 4);
        [Dim() setStroke];
        CGContextSetLineWidth(c, 1.7);
        CGContextStrokePath(c);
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

// A small landscape with a plus at its corner: use a photo already on the phone.
static UIImage *UploadImage(void) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(28, 26), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    [Text() setStroke];
    CGContextSetLineWidth(c, 2);
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    // The frame stops short of the plus.
    CGContextMoveToPoint(c, 15, 6);
    CGContextAddArcToPoint(c, 1, 6, 1, 24, 3.5);
    CGContextAddArcToPoint(c, 1, 24, 23, 24, 3.5);
    CGContextAddArcToPoint(c, 23, 24, 23, 6, 3.5);
    CGContextAddLineToPoint(c, 23, 14);
    CGContextMoveToPoint(c, 2, 20);
    CGContextAddLineToPoint(c, 8.5, 13);
    CGContextAddLineToPoint(c, 13.5, 18.5);
    CGContextAddLineToPoint(c, 16.5, 15.5);
    CGContextAddLineToPoint(c, 22, 21);
    CGContextMoveToPoint(c, 23, 2);
    CGContextAddLineToPoint(c, 23, 10);
    CGContextMoveToPoint(c, 19, 6);
    CGContextAddLineToPoint(c, 27, 6);
    CGContextStrokePath(c);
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

@interface CameraController () <UIGestureRecognizerDelegate, UINavigationControllerDelegate, UIImagePickerControllerDelegate>
@end

@implementation CameraController {
    Camera *_camera;
    UIView *_kept, *_frame, *_level, *_levelFill;
    UIImageView *_ghost, *_disc, *_galleryThumb;
    UIButton *_shutter, *_redo, *_flip, *_flash, *_gallery, *_upload;
    Shot *_first;
    UIImage *_firstUpright; // the first shot, screen sized and the right way up, for the next screen to start from
    CGFloat _ghostLevel;
    NSString *_thumbShown;
    BOOL _busy, _resetWhenHidden, _popThumb;
    BOOL _shown, _passing; // on screen; only here on the way from the picker to the next screen
    void (^_replace)(Shot *shot); // set when taking one shot over
}

- (id)initReplacingUnder:(UIImage *)other done:(void (^)(Shot *shot))done {
    if (!(self = [super init])) return nil;
    _firstUpright = [other retain];
    _replace = [done copy];
    return self;
}


// A memory warning takes away the view of a screen that is covered, and the photo picker is large enough
// to cause one. This view holds a shot and a camera, so it is kept, and handed back when asked for again.
- (void)loadView {
    if (_kept) {
        self.view = _kept;
        return;
    }
    UIView *view = _kept = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    view.backgroundColor = Black();
    self.view = view;
    _ghostLevel = kGhost;

    _camera = [[Camera alloc] init];
    _camera.flash = [[NSUserDefaults standardUserDefaults] boolForKey:@"flash"];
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
    // Taps focus and slides fade the ghost, but not on the buttons over the picture.
    UITapGestureRecognizer *tap = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(focus:)] autorelease];
    UIPanGestureRecognizer *pan = [[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(fade:)] autorelease];
    tap.delegate = pan.delegate = self;
    [_frame addGestureRecognizer:tap];
    [_frame addGestureRecognizer:pan];

    _ghost = [[[UIImageView alloc] initWithFrame:_frame.bounds] autorelease];
    _ghost.alpha = 0;
    [_frame addSubview:_ghost];

    _flip = AddOverlayButton(_frame, CGPointMake(28, 28), FlipImage(), self, @selector(flip));
    _redo = AddOverlayButton(_frame, CGPointMake(300 - 28, 28), GlyphImage(GlyphClose, Text()), self, @selector(redo));
    _upload = AddOverlayButton(_frame, CGPointMake(30, 400 - 28), UploadImage(), self, @selector(upload));

    // How strong the ghost is, while a finger slides it: a short bar at the top, no numbers.
    _level = [[[UIView alloc] initWithFrame:CGRectMake(150 - 36, 22, 72, 12)] autorelease];
    _level.backgroundColor = [UIColor colorWithWhite:0 alpha:0.4];
    _level.userInteractionEnabled = NO;
    _level.alpha = 0;
    Round(_level, 6);
    UIView *track = [[[UIView alloc] initWithFrame:CGRectMake(8, 4.5, 56, 3)] autorelease];
    track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
    Round(track, 1.5);
    [_level addSubview:track];
    _levelFill = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 28, 3)] autorelease];
    _levelFill.backgroundColor = Text();
    [track addSubview:_levelFill];
    [_frame addSubview:_level];

    _shutter = [UIButton buttonWithType:UIButtonTypeCustom];
    _shutter.frame = CGRectMake(kShutterAt.x - kShutter / 2, kShutterAt.y - kShutter / 2, kShutter, kShutter);
    [_shutter setImage:RingImage() forState:UIControlStateNormal];
    _shutter.adjustsImageWhenHighlighted = _shutter.adjustsImageWhenDisabled = NO;
    [_shutter addTarget:self action:@selector(press) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [_shutter addTarget:self action:@selector(unpress) forControlEvents:UIControlEventTouchDragExit | UIControlEventTouchCancel];
    [_shutter addTarget:self action:@selector(shoot) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_shutter];
    _disc = [[[UIImageView alloc] initWithFrame:CGRectMake((kShutter - kDisc) / 2, (kShutter - kDisc) / 2, kDisc, kDisc)] autorelease];
    _disc.backgroundColor = Text();
    _disc.contentMode = UIViewContentModeScaleAspectFill;
    _disc.userInteractionEnabled = NO;
    Round(_disc, kDisc / 2);
    [_shutter addSubview:_disc];

    _gallery = [UIButton buttonWithType:UIButtonTypeCustom];
    _gallery.frame = CGRectMake(24, kShutterAt.y - 22, 44, 44);
    _gallery.backgroundColor = Raised();
    Round(_gallery, 10);
    _galleryThumb = [[[UIImageView alloc] initWithFrame:_gallery.bounds] autorelease];
    _galleryThumb.userInteractionEnabled = NO;
    [_gallery addSubview:_galleryThumb];
    [_gallery addTarget:self action:@selector(openGallery) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_gallery];

    // The flash mirrors the gallery on the other side of the shutter.
    _flash = AddGhost(view, CGPointMake(320 - 46, kShutterAt.y), FlashImage(_camera.flash), self, @selector(toggleFlash));
    if (_replace) {
        // A wide one is turned to suit the phone held sideways.
        UIImage *other = _firstUpright;
        if (other.size.width > other.size.height)
            other = [UIImage imageWithCGImage:other.CGImage scale:other.scale orientation:UIImageOrientationRight];
        _ghost.image = _disc.image = Filled(other, kFrame.size, 0);
        _ghost.alpha = _ghostLevel;
        _gallery.hidden = YES;
    }
    [self showControls:NO];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return ![touch.view isKindOfClass:[UIControl class]];
}

// Which buttons there are: the X only once there's a first shot, the flash only on a camera with one.
- (void)showControls:(BOOL)animated {
    BOOL second = _first || _replace, flash = _camera.hasFlash;
    _redo.enabled = second && !_busy;
    _flash.enabled = flash;
    _flip.enabled = _upload.enabled = _shutter.enabled = _gallery.enabled = !_busy;
    [UIView animateWithDuration:animated ? 0.3 : 0 animations:^{
        _redo.alpha = second ? 1 : 0;
        _flash.alpha = flash ? 1 : 0;
    }];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSString *path = [[Exposure latest] thumbPath];
    _popThumb = path && _thumbShown && ![path isEqualToString:_thumbShown]; // a photo just saved
    [_thumbShown release];
    _thumbShown = [path copy];
    _galleryThumb.image = path ? [UIImage imageWithContentsOfFile:path] : nil;
    if (_popThumb) _galleryThumb.alpha = 0;
    BOOL flash = [[NSUserDefaults standardUserDefaults] boolForKey:@"flash"];
    if (flash != _camera.flash) [self toggleFlash]; // changed while taking a shot over
    if (!_passing) [_camera start]; // it takes a moment, wasted if this screen is about to go
}

// A newly saved photo drops into the gallery button.
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _shown = YES;
    if (!_popThumb) return;
    _popThumb = NO;
    _galleryThumb.transform = CGAffineTransformMakeScale(1.6, 1.6);
    [UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        _galleryThumb.alpha = 1;
        _galleryThumb.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _shown = NO;
    [_camera stop];
    if (_resetWhenHidden) {
        _resetWhenHidden = NO;
        [self forgetFirst];
        _ghost.alpha = 0;
        _disc.image = nil;
        [self showControls:NO];
    }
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
    if (!(_first || _replace) || _busy) return;
    CGFloat dx = [pan translationInView:_frame].x;
    [pan setTranslation:CGPointZero inView:_frame];
    _ghostLevel = MIN(0.9, MAX(0.1, _ghostLevel + dx / 300));
    _ghost.alpha = _ghostLevel;
    _levelFill.frame = CGRectMake(0, 0, round(56 * (_ghostLevel - 0.1) / 0.8), 3);
    BOOL done = pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled;
    [UIView animateWithDuration:done ? 0.5 : 0.12 delay:done ? 0.5 : 0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ _level.alpha = done ? 0 : 1; } completion:nil];
}

- (void)flip {
    if (_busy) return;
    [UIView transitionWithView:_frame duration:0.4
                       options:_camera.front ? UIViewAnimationOptionTransitionFlipFromLeft : UIViewAnimationOptionTransitionFlipFromRight
                    animations:^{ [_camera flip]; } completion:^(BOOL finished) { [self showControls:YES]; }];
}

- (void)toggleFlash {
    _camera.flash = !_camera.flash;
    [[NSUserDefaults standardUserDefaults] setBool:_camera.flash forKey:@"flash"];
    [UIView transitionWithView:_flash duration:0.15 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ [_flash setImage:FlashImage(_camera.flash) forState:UIControlStateNormal]; } completion:nil];
}

#pragma mark - Shooting

// The disc gives under a finger.
- (void)press {
    [UIView animateWithDuration:0.1 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ _disc.transform = CGAffineTransformMakeScale(0.88, 0.88); } completion:nil];
}

- (void)unpress {
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ _disc.transform = CGAffineTransformIdentity; } completion:nil];
}

// While the camera and then the phone work on a shot, the disc stays small and breathes.
- (void)breathe:(BOOL)on {
    if (!on) {
        [_disc.layer removeAnimationForKey:@"breathe"];
        [self unpress];
        return;
    }
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{ _disc.transform = CGAffineTransformMakeScale(0.8, 0.8); } completion:nil];
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = [NSNumber numberWithFloat:1];
    pulse.toValue = [NSNumber numberWithFloat:0.3];
    pulse.duration = 0.45;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [_disc.layer addAnimation:pulse forKey:@"breathe"];
}

- (void)setBusy:(BOOL)busy {
    _busy = busy;
    [self breathe:busy];
    [self showControls:NO];
}

- (void)shoot {
    if (_busy || !_camera.ready) {
        [self unpress];
        return;
    }
    [self setBusy:YES];
    UIView *blink = [[[UIView alloc] initWithFrame:_frame.bounds] autorelease];
    blink.backgroundColor = Black();
    blink.userInteractionEnabled = NO;
    [_frame addSubview:blink];
    [UIView animateWithDuration:0.35 animations:^{ blink.alpha = 0; } completion:^(BOOL finished) { [blink removeFromSuperview]; }];
    [_camera shoot:^(NSData *jpeg, UIImageOrientation turn) {
        [self took:[Shot shotWithJPEG:jpeg] turn:turn];
    }];
}

// A shot, from the camera or uploaded: the first lands in the shutter, the second goes on to be blended.
- (void)took:(Shot *)shot turn:(UIImageOrientation)turn {
    _passing = NO;
    if (!shot) {
        [self setBusy:NO];
        [_camera start];
    } else if (_replace) {
        _replace(shot);
        [self.navigationController popViewControllerAnimated:YES];
    } else if (!_first) {
        [self develop:shot turn:turn];
    } else {
        // The next screen blends them; it starts from the first shot while it works.
        ResultController *result = [[[ResultController alloc] initWithFirst:_first second:shot preview:_firstUpright] autorelease];
        _resetWhenHidden = YES;
        [self.navigationController pushViewController:result animated:YES];
        [self setBusy:NO];
    }
}

#pragma mark - Uploading

- (void)upload {
    if (_busy || ![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) return;
    UIImagePickerController *picker = [[[UIImagePickerController alloc] init] autorelease];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    [self.navigationController presentModalViewController:picker animated:YES];
}

- (void)putAway:(UIImagePickerController *)picker {
    [[UIApplication sharedApplication] setStatusBarHidden:YES withAnimation:UIStatusBarAnimationNone]; // the picker can bring it back
    [self.navigationController dismissModalViewControllerAnimated:YES];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker { [self putAway:picker]; }

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *image = [info objectForKey:UIImagePickerControllerOriginalImage];
    _passing = image && (_first || _replace);
    [self putAway:picker];
    if (!image) return;
    [self setBusy:YES];
    [self arrive:[Shot shotWithUpload:image]];
}

// Not before the picker is gone: moving to another screen while one is still sliding can lose it.
- (void)arrive:(Shot *)shot {
    if (_shown) [self took:shot turn:UIImageOrientationUp];
    else [self performSelector:@selector(arrive:) withObject:shot afterDelay:0.05];
}

#pragma mark - The first shot

// Shrinks the first shot to screen size off the main thread, then lands it in the shutter.
- (void)develop:(Shot *)shot turn:(UIImageOrientation)turn {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        UIImage *upright = Fitted([shot reduced], 400, 0);
        // Turned back the way the preview showed it, so a sideways shot lines up with a sideways phone.
        UIImage *turned = [UIImage imageWithCGImage:upright.CGImage scale:upright.scale orientation:turn];
        UIImage *ghost = Filled(turned, kFrame.size, 0);
        dispatch_async(dispatch_get_main_queue(), ^{ [self land:shot upright:upright ghost:ghost]; });
        [pool drain];
    });
}

- (void)land:(Shot *)shot upright:(UIImage *)upright ghost:(UIImage *)ghost {
    _first = [shot retain];
    [shot settle];
    _firstUpright = [upright retain];
    _ghost.image = ghost;
    [_disc.layer removeAnimationForKey:@"breathe"];
    _disc.alpha = 0;

    // The photo, full size where it was taken, shrinks into the middle of the shutter.
    UIImageView *flyer = [[[UIImageView alloc] initWithFrame:kFrame] autorelease];
    flyer.image = ghost;
    flyer.contentMode = UIViewContentModeScaleAspectFill;
    flyer.clipsToBounds = YES;
    flyer.layer.cornerRadius = kDisc / 2;
    [self.view addSubview:flyer];
    CABasicAnimation *round = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
    round.fromValue = [NSNumber numberWithFloat:16];
    round.toValue = [NSNumber numberWithFloat:kDisc / 2];
    round.duration = 0.5;
    round.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [flyer.layer addAnimation:round forKey:@"round"];
    [UIView animateWithDuration:0.5 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        flyer.frame = CGRectMake(kShutterAt.x - kDisc / 2, kShutterAt.y - kDisc / 2, kDisc, kDisc);
    } completion:^(BOOL finished) {
        _disc.image = ghost;
        _disc.alpha = 1;
        _disc.transform = CGAffineTransformMakeScale(1.12, 1.12);
        [flyer removeFromSuperview];
        _busy = NO;
        [self showControls:YES];
        [self unpress];
    }];
    // Meanwhile its ghost settles over the picture.
    [UIView animateWithDuration:0.5 delay:0.3 options:0 animations:^{ _ghost.alpha = _ghostLevel; } completion:nil];
}

- (void)forgetFirst {
    [_first release];
    _first = nil;
    [_firstUpright release];
    _firstUpright = nil;
}

// Back to the first shot: the ghost fades and the shutter goes plain again.
- (void)redo {
    if (_busy) return;
    if (_replace) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    if (!_first) return;
    [self forgetFirst];
    [UIView animateWithDuration:0.3 animations:^{ _ghost.alpha = 0; } completion:^(BOOL finished) { if (!_first) _ghost.image = nil; }];
    [UIView transitionWithView:_disc duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ _disc.image = nil; } completion:nil];
    [self showControls:YES];
}

- (void)openGallery {
    [self.navigationController pushViewController:[[[GalleryController alloc] init] autorelease] animated:YES];
}

- (void)dealloc {
    [_camera release];
    [_first release];
    [_firstUpright release];
    [_thumbShown release];
    [_replace release];
    [_kept release];
    [super dealloc];
}

@end
