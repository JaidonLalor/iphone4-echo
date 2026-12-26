#import <UIKit/UIKit.h>

// Color, used sparingly: the brand is Rose (dusty pink, peach, coral and mauve, in four broad corners
// smoothed together), and it only colors the badge and the gallery's title. Everything else is gray.

UIColor *Rose(CGSize size);        // paints Rose across a view of this size
UIImage *GrayFrom(UIImage *photo); // a photo's light, in gray: shrunk to four pixels and smoothed out
