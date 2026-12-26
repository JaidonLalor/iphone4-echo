#import "GalleryController.h"
#import "Exposure.h"
#import "Palette.h"
#import "PhotoController.h"
#import "Theme.h"

static const CGFloat kColumn = 141, kGap = 6, kSide = 16;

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
    AddGhost(_scroll, CGPointMake(320 - kSide - 8, 29), GlyphImage(GlyphClose, Text()), self, @selector(close));
    UILabel *title = AddLabel(_scroll, CGRectMake(kSide, 14, 200, 30), Display(24), Text());
    title.text = @"Exposures";
    title.frame = CGRectMake(kSide, 14, [title.text sizeWithFont:title.font].width + 4, 30); // so the colors land on the word
    title.textColor = Rose(title.bounds.size); // the one colored word in the app
    int count = [_exposures count];
    AddLabel(_scroll, CGRectMake(kSide, 43, 200, 16), Sans(12), Dim()).text =
        count == 1 ? @"1 photo" : [NSString stringWithFormat:@"%d photos", count];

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
