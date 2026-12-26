#import "GalleryController.h"
#import "Exposure.h"
#import "Palette.h"
#import "PhotoController.h"
#import "Theme.h"

static const CGFloat kColumn = 141, kGap = 6, kSide = 16;
static const CGFloat kTitleMiddle = 36, kTitleNudge = 1; // nudge: Blur's letters sit a little off the middle of their line

@implementation GalleryController {
    UIScrollView *_scroll;
    NSArray *_exposures;
}

- (void)loadView {
    UIView *view = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)] autorelease];
    view.backgroundColor = Black();
    self.view = view;
    _scroll = [[[UIScrollView alloc] initWithFrame:view.bounds] autorelease];
    _scroll.alwaysBounceVertical = YES;
    [view addSubview:_scroll];
}

// Photos two columns wide, each its own shape, each going under whichever column is shorter.
- (void)build {
    [[_scroll subviews] makeObjectsPerformSelector:@selector(removeFromSuperview)];
    // The title and the X share a middle line.
    AddGhost(_scroll, CGPointMake(320 - kSide - 8, kTitleMiddle), GlyphImage(GlyphClose, Text()), self, @selector(close));
    UILabel *title = AddLabel(_scroll, CGRectZero, Display(34), Text());
    title.text = @"Exposures";
    CGSize size = [title.text sizeWithFont:title.font];
    size.width += 4; // so the colors land on the word
    title.frame = CGRectMake(kSide, round(kTitleMiddle - size.height / 2 + kTitleNudge), size.width, size.height);
    title.textColor = Rose(size); // the one colored word in the app
    int count = [_exposures count];

    CGFloat y = 80, bottom[2] = { 0, 0 };
    if (!count) AddLabel(_scroll, CGRectMake(kSide, y, 288, 18), Sans(13), Dim()).text = @"Nothing yet. Take two shots.";
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *day = nil;
    for (int i = 0; i < count; i++) {
        Exposure *exposure = [_exposures objectAtIndex:i];
        NSDateComponents *its = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:exposure.date];
        if (!day || ![its isEqual:day]) {
            if (day) y = MAX(bottom[0], bottom[1]) + 20;
            day = its;
            AddLabel(_scroll, CGRectMake(kSide, y, 288, 18), Sans(13), Dim()).text = SectionString(exposure.date);
            y += 28;
            bottom[0] = bottom[1] = y;
        }
        UIImage *tile = [exposure tile];
        CGFloat height = tile ? round(kColumn * tile.size.height / tile.size.width) : kColumn;
        int column = bottom[1] < bottom[0] ? 1 : 0;
        UIButton *cell = [UIButton buttonWithType:UIButtonTypeCustom];
        cell.frame = CGRectMake(kSide + column * (kColumn + kGap), bottom[column], kColumn, height);
        cell.backgroundColor = Raised();
        cell.tag = i;
        Round(cell, 10);
        [cell addTarget:self action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *image = [[[UIImageView alloc] initWithFrame:cell.bounds] autorelease];
        image.image = tile;
        image.userInteractionEnabled = NO;
        [cell addSubview:image];
        [_scroll addSubview:cell];
        bottom[column] += height + kGap;
    }
    _scroll.contentSize = CGSizeMake(320, MAX(y, MAX(bottom[0], bottom[1])) + 10);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [_exposures release];
    _exposures = [[Exposure all] retain];
    [self build];
}

- (void)open:(UIButton *)cell {
    PhotoController *photo = [[[PhotoController alloc] initWithExposures:_exposures index:cell.tag] autorelease];
    [self.navigationController pushViewController:photo animated:YES];
}

- (void)close { [self.navigationController popViewControllerAnimated:YES]; }

- (void)dealloc {
    [_exposures release];
    [super dealloc];
}

@end
