#import <UIKit/UIKit.h>

// Color, used sparingly. The brand is Rose (pink, peach, coral and mauve, in four broad corners
// smoothed together), and it only colors the badge and the gallery's title. While a shot is being
// edited, Done and the ring around it take a color from the photo itself. Everything else is gray.

UIColor *Rose(CGSize size);        // paints Rose across a view of this size
UIColor *Accent(UIImage *photo);   // the photo's strongest color, made bright enough for black letters
