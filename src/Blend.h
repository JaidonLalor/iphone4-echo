#import <UIKit/UIKit.h>

// The ways two exposures can be laid together. The second is drawn over the first.

enum { BlendCount = 11 };
NSString *BlendName(int blend);   // "Screen", for the pills
int BlendNamed(NSString *name);   // 0 if unknown
BOOL BlendIsOrdered(int blend);   // whether swapping the shots changes the picture

// How one shot has been edited.
typedef struct {
    CGFloat bright, contrast, color; // -1 to 1, 0 as shot; color is saturation
    CGFloat opacity;                 // 0 to 1
    CGFloat zoom;                    // 1 just fills the photo
    CGFloat x, y;                    // how far it is moved, in photo widths and heights
} Look;
extern const Look kPlain; // as shot
Look Settled(Look look, CGSize shot, CGSize photo); // zoomed and moved back so it leaves no gap at an edge
NSArray *LookToArray(Look look);
Look LookFromArray(NSArray *array); // plain if there isn't one

// The photo's shape, 3:4: wide only when both shots are.
CGSize PhotoShape(CGSize first, CGSize second);

// A shot, edited (all but its opacity) and filling size points at scale pixels a point. Quick is rougher,
// for while a finger is down. Release it with CGContextRelease.
CGContextRef NewLayer(UIImage *shot, Look look, CGSize size, CGFloat scale, BOOL quick);
// Lays the second layer over the first, into the first.
void Lay(CGContextRef first, CGContextRef second, CGFloat firstOpacity, CGFloat secondOpacity, int blend);
UIImage *LayerImage(CGContextRef layer, CGFloat scale);
