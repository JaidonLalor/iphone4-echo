#import <UIKit/UIKit.h>
#import "CameraController.h"
#import "GalleryController.h"
#import "Theme.h"

@interface AppDelegate : NSObject <UIApplicationDelegate> {
    UIWindow *_window;
    UINavigationController *_nav;
    CameraController *_camera;
}
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    _camera = [[CameraController alloc] init];
    _nav = [[UINavigationController alloc] initWithRootViewController:_camera];
    _nav.navigationBarHidden = YES;
    _window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _window.backgroundColor = Black();
    [_window addSubview:_nav.view];
    [_window makeKeyAndVisible];
    NSLog(@"Echo: launched, font %@", Sans(10) && Display(10) ? @"ok" : @"MISSING");
    return YES;
}

// echo:          the camera
// echo:shoot     the camera, and press the shutter (for testing over SSH with uiopen)
// echo:gallery   the saved photos
- (BOOL)open:(NSURL *)url {
    [_nav popToRootViewControllerAnimated:NO];
    NSString *what = [url resourceSpecifier];
    if ([what isEqualToString:@"shoot"]) [_camera performSelector:@selector(shoot) withObject:nil afterDelay:0.5];
    if ([what isEqualToString:@"gallery"]) [_nav pushViewController:[[[GalleryController alloc] init] autorelease] animated:NO];
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url sourceApplication:(NSString *)source annotation:(id)annotation {
    return [self open:url];
}

// iOS 4.2 calls this older one.
- (BOOL)application:(UIApplication *)application handleOpenURL:(NSURL *)url { return [self open:url]; }

@end

int main(int argc, char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    int result = UIApplicationMain(argc, argv, nil, @"AppDelegate");
    [pool release];
    return result;
}
