#import <UIKit/UIKit.h>

// The ways two exposures can be laid together. The second is drawn over the first.

enum { BlendCount = 11 };
NSString *BlendName(int blend);   // "Screen", for the pills
int BlendNamed(NSString *name);   // 0 if unknown
BOOL BlendIsOrdered(int blend);   // whether swapping the shots changes the picture

// Both pictures drawn to fill size points, at scale pixels a point, then laid together.
UIImage *Blend(UIImage *first, UIImage *second, int blend, CGSize size, CGFloat scale);
