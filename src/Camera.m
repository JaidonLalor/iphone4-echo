#import "Camera.h"

@implementation Camera {
    AVCaptureSession *_session;
    AVCaptureDevice *_device;
    AVCaptureDeviceInput *_input;
    AVCaptureStillImageOutput *_still;
    AVCaptureVideoPreviewLayer *_preview;
    UIDeviceOrientation _held; // the last way up the phone was held, ignoring flat
}

@synthesize ready = _ready, front = _front, flash = _flash;

- (id)init {
    if (!(self = [super init])) return nil;
    [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];
    _held = UIDeviceOrientationPortrait;
    _session = [[AVCaptureSession alloc] init];
    if ([_session canSetSessionPreset:AVCaptureSessionPresetPhoto]) _session.sessionPreset = AVCaptureSessionPresetPhoto;
    _device = [[self deviceAt:AVCaptureDevicePositionBack] retain];
    NSError *error = nil;
    AVCaptureDeviceInput *input = _device ? [AVCaptureDeviceInput deviceInputWithDevice:_device error:&error] : nil;
    if (input && [_session canAddInput:input]) [_session addInput:input];
    _input = [input retain];
    _still = [[AVCaptureStillImageOutput alloc] init];
    _still.outputSettings = [NSDictionary dictionaryWithObject:AVVideoCodecJPEG forKey:AVVideoCodecKey];
    if ([_session canAddOutput:_still]) [_session addOutput:_still];
    _preview = [[AVCaptureVideoPreviewLayer alloc] initWithSession:_session];
    _preview.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _ready = input && [[self connection] isEnabled];
    [self applyFlash];
    NSLog(@"Echo: camera %@ %@", _ready ? @"ready" : @"UNAVAILABLE", error ? [error localizedDescription] : @"");
    return self;
}

- (AVCaptureConnection *)connection {
    for (AVCaptureConnection *connection in _still.connections)
        for (AVCaptureInputPort *port in connection.inputPorts)
            if ([port.mediaType isEqualToString:AVMediaTypeVideo]) return connection;
    return nil;
}

- (AVCaptureDevice *)deviceAt:(AVCaptureDevicePosition)position {
    for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo])
        if (device.position == position) return device;
    return nil;
}

- (CALayer *)preview { return _preview; }

- (BOOL)flip {
    AVCaptureDevice *device = [self deviceAt:_front ? AVCaptureDevicePositionBack : AVCaptureDevicePositionFront];
    AVCaptureDeviceInput *input = device ? [AVCaptureDeviceInput deviceInputWithDevice:device error:NULL] : nil;
    if (!input) return NO;
    [_session beginConfiguration];
    [_session removeInput:_input];
    // The front camera can't take Photo size stills, so drop to a size both can, then go back up if it allows.
    _session.sessionPreset = AVCaptureSessionPresetHigh;
    BOOL ok = [_session canAddInput:input];
    [_session addInput:ok ? input : _input];
    if ([_session canSetSessionPreset:AVCaptureSessionPresetPhoto]) _session.sessionPreset = AVCaptureSessionPresetPhoto;
    [_session commitConfiguration];
    if (!ok) return NO;
    [_input release];
    _input = [input retain];
    [_device release];
    _device = [device retain];
    _front = !_front;
    [self applyFlash];
    NSLog(@"Echo: %@ camera, %@", _front ? @"front" : @"back", _session.sessionPreset);
    return YES;
}

// Flips a shot across the phone, so it matches the mirrored preview: left to right if it was held
// upright, top to bottom if sideways.
static NSData *Mirrored(NSData *jpeg, BOOL sideways) {
    UIImage *image = [UIImage imageWithData:jpeg];
    if (!image) return jpeg;
    UIGraphicsBeginImageContextWithOptions(image.size, YES, 1);
    CGContextRef c = UIGraphicsGetCurrentContext();
    if (sideways) {
        CGContextTranslateCTM(c, 0, image.size.height);
        CGContextScaleCTM(c, 1, -1);
    } else {
        CGContextTranslateCTM(c, image.size.width, 0);
        CGContextScaleCTM(c, -1, 1);
    }
    [image drawInRect:CGRectMake(0, 0, image.size.width, image.size.height)];
    UIImage *mirrored = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return UIImageJPEGRepresentation(mirrored, 0.92);
}

- (BOOL)hasFlash { return [_device hasFlash] && [_device isFlashModeSupported:AVCaptureFlashModeOn]; }

- (void)setFlash:(BOOL)flash {
    _flash = flash;
    [self applyFlash];
}

// Only while the camera is running. A flash set before it starts still fires on the first shot, but
// that shot is metered for it and taken without it, and comes out nearly black. Each start sets it
// again from off, since setting the mode it already has does nothing.
- (void)applyFlash {
    if (![_session isRunning] || ![_device hasFlash] || ![_device lockForConfiguration:NULL]) return;
    _device.flashMode = AVCaptureFlashModeOff;
    if (_flash && [_device isFlashModeSupported:AVCaptureFlashModeOn]) _device.flashMode = AVCaptureFlashModeOn;
    [_device unlockForConfiguration];
}

- (void)start {
    if ([_session isRunning]) return;
    [_session startRunning];
    [self applyFlash];
}
- (void)stop { if ([_session isRunning]) [_session stopRunning]; }

- (void)focusAt:(CGPoint)point {
    // The sensor lies on its side: its x runs down the upright preview, its y from right to left.
    CGPoint sensor = CGPointMake(point.y, 1 - point.x);
    if (![_device lockForConfiguration:NULL]) return;
    if ([_device isFocusPointOfInterestSupported] && [_device isFocusModeSupported:AVCaptureFocusModeAutoFocus]) {
        _device.focusPointOfInterest = sensor;
        _device.focusMode = AVCaptureFocusModeAutoFocus;
    }
    if ([_device isExposurePointOfInterestSupported] && [_device isExposureModeSupported:AVCaptureExposureModeContinuousAutoExposure]) {
        _device.exposurePointOfInterest = sensor;
        _device.exposureMode = AVCaptureExposureModeContinuousAutoExposure;
    }
    [_device unlockForConfiguration];
}

- (void)shoot:(void (^)(NSData *jpeg, UIImageOrientation turn))done {
    AVCaptureConnection *connection = [self connection];
    if (!connection) {
        done(nil, UIImageOrientationUp);
        return;
    }
    UIDeviceOrientation now = [UIDevice currentDevice].orientation;
    if (UIDeviceOrientationIsPortrait(now) || UIDeviceOrientationIsLandscape(now)) _held = now;
    // The device's landscape left, home button on the right, is the camera's landscape right.
    AVCaptureVideoOrientation way = AVCaptureVideoOrientationPortrait;
    UIImageOrientation turn = UIImageOrientationUp;
    switch (_held) {
        case UIDeviceOrientationLandscapeLeft: way = AVCaptureVideoOrientationLandscapeRight; turn = UIImageOrientationRight; break;
        case UIDeviceOrientationLandscapeRight: way = AVCaptureVideoOrientationLandscapeLeft; turn = UIImageOrientationLeft; break;
        case UIDeviceOrientationPortraitUpsideDown: way = AVCaptureVideoOrientationPortraitUpsideDown; turn = UIImageOrientationDown; break;
        default: break;
    }
    if ([connection respondsToSelector:@selector(isVideoOrientationSupported)] && connection.supportsVideoOrientation)
        connection.videoOrientation = way;
    done = [[done copy] autorelease];
    BOOL front = _front, sideways = UIDeviceOrientationIsLandscape(_held);
    [_still captureStillImageAsynchronouslyFromConnection:connection completionHandler:^(CMSampleBufferRef buffer, NSError *error) {
        NSData *jpeg = buffer ? [AVCaptureStillImageOutput jpegStillImageNSDataRepresentation:buffer] : nil;
        if (!jpeg) NSLog(@"Echo: shot failed %@", [error localizedDescription]);
        if (jpeg && front) jpeg = Mirrored(jpeg, sideways);
        dispatch_async(dispatch_get_main_queue(), ^{ done(jpeg, turn); });
    }];
}

- (void)dealloc {
    [self stop];
    [_preview release];
    [_still release];
    [_device release];
    [_input release];
    [_session release];
    [super dealloc];
}

@end
