#import "PhotoController.h"
#import "Blend.h"
#import "Exposure.h"
#import "ResultController.h"
#import "Theme.h"

static const CGRect kPhoto = { { 16, 50 }, { 288, 384 } }; // the most a photo can fill; wide ones sit in the middle

@implementation PhotoController {
    NSMutableArray *_exposures;
    int _index;
    UIImageView *_photo;
    UILabel *_date, *_blend;
}

- (id)initWithExposures:(NSArray *)exposures index:(int)index {
    if (!(self = [super init])) return nil;
    _exposures = [exposures mutableCopy];
    _index = index;
    return self;
}

- (void)loadView {
    UIView *view = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)] autorelease];
    view.backgroundColor = Black();
    self.view = view;

    AddGhost(view, CGPointMake(26, 25), GlyphImage(GlyphBack, Text()), self, @selector(back));
    AddPill(view, CGRectMake(184, 9, 56, 32), @"Edit", YES, self, @selector(edit));
    AddPill(view, CGRectMake(246, 9, 58, 32), @"Delete", NO, self, @selector(askDelete));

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

    _date = AddLabel(view, CGRectMake(16, 441, 288, 22), Display(18), Text());
    _blend = AddLabel(view, CGRectMake(16, 463, 288, 16), Sans(12), Dim());
}

// Shown again each time it comes back, since it may have just been edited.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    Exposure *exposure = [[self exposure] reloaded];
    if (exposure) [_exposures replaceObjectAtIndex:_index withObject:exposure];
    [self show];
}

- (Exposure *)exposure { return [_exposures objectAtIndex:_index]; }

- (void)show {
    Exposure *exposure = [self exposure];
    UIImage *photo = [UIImage imageWithContentsOfFile:[exposure photoPath]];
    CGSize size = FitSize(photo.size, kPhoto.size);
    _photo.frame = CGRectMake(160 - size.width / 2, CGRectGetMidY(kPhoto) - size.height / 2, size.width, size.height);
    _photo.image = Filled(photo, size, 0);
    _date.text = DayString(exposure.date);
    _blend.text = [NSString stringWithFormat:@"%@  ·  %d of %d", BlendName(exposure.blend), _index + 1, (int)[_exposures count]];
}

- (void)swipe:(UISwipeGestureRecognizer *)swipe {
    int next = _index + (swipe.direction == UISwipeGestureRecognizerDirectionLeft ? 1 : -1);
    if (next < 0 || next >= (int)[_exposures count]) return;
    _index = next;
    [self show];
}

- (void)edit {
    Exposure *exposure = [self exposure];
    ResultController *result = [[[ResultController alloc] initWithExposure:exposure preview:_photo.image] autorelease];
    if (!result) return;
    [self.navigationController pushViewController:result animated:YES];
}

- (void)askDelete {
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:@"The copy in Photos stays."
        delegate:self cancelButtonTitle:@"Cancel" destructiveButtonTitle:@"Delete" otherButtonTitles:nil] autorelease];
    [sheet showInView:self.view];
}

- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)button {
    if (button != sheet.destructiveButtonIndex) return;
    [[self exposure] remove];
    [_exposures removeObjectAtIndex:_index];
    if (![_exposures count]) {
        [self back];
        return;
    }
    _index = MIN(_index, (int)[_exposures count] - 1);
    [self show];
}

- (void)back { [self.navigationController popViewControllerAnimated:YES]; }

- (void)dealloc {
    [_exposures release];
    [super dealloc];
}

@end
