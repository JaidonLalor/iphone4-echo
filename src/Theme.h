#import <UIKit/UIKit.h>

// The look: warm black, soft rounded corners, and grays. Blur, a soft heavy sans, sets the few words
// that matter; Geist, in gray, everything small. Color is kept for the badge and one title (Palette.h).

UIColor *Black(void);   // backgrounds
UIColor *Raised(void);  // pills and empty photo frames
UIColor *Lit(void);     // the pill behind the chosen one in a row
UIColor *Line(void);    // hairlines
UIColor *Text(void);    // ivory: the words in Blur, and light pills
UIColor *Dim(void);     // gray: small text and button labels

UIFont *Sans(CGFloat size);
UIFont *Display(CGFloat size); // Blur
UILabel *AddLabel(UIView *view, CGRect frame, UIFont *font, UIColor *color);

// A rounded button. Light ones are filled with Text and lettered in black.
UIButton *AddPill(UIView *view, CGRect frame, NSString *title, BOOL light, id target, SEL action);
void StylePill(UIButton *pill, BOOL light);

// A bare icon with no background, for close and back: drawn large, and easy to hit (44 pt square).
typedef enum { GlyphClose, GlyphBack, GlyphCheck } Glyph;
UIImage *GlyphImage(Glyph glyph, UIColor *color);
UIButton *AddGhost(UIView *view, CGPoint center, UIImage *icon, id target, SEL action);

// Rounds a view's corners and clips what is inside it.
void Round(UIView *view, CGFloat radius);

// The picture drawn to fill size points, cropped in the middle, at scale pixels a point.
UIImage *Filled(UIImage *image, CGSize size, CGFloat scale);
// The picture upright and whole, its longer side longest points.
UIImage *Fitted(UIImage *image, CGFloat longest, CGFloat scale);
// A photo from its file, upright, its longer side at most pixels: far quicker than reading it whole.
UIImage *Reduced(NSData *photo, CGFloat pixels);
// The largest size of the same shape as aspect that fits in box.
CGSize FitSize(CGSize aspect, CGSize box);

NSString *DayString(NSDate *date);     // "26 Dec, 2026"
NSString *SectionString(NSDate *date); // "26 Dec at 6:57pm"
