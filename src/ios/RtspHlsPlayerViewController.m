#import "RtspHlsPlayerViewController.h"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

// FFmpegKit headers (Objective-C)
#import <ffmpegkit/FFmpegKit.h>
#import <ffmpegkit/FFmpegKitConfig.h>
#import <ffmpegkit/FFmpegSession.h>
#import <ffmpegkit/ReturnCode.h>

@interface RtspHlsPlayerViewController ()

@property (nonatomic, strong) AVPlayerViewController *playerVC;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;

@property (nonatomic, copy) NSString *hlsDir;
@property (nonatomic, copy) NSString *m3u8Path;

@property (nonatomic, assign) long sessionId;
@property (nonatomic, strong) NSTimer *pollTimer;
@property (nonatomic, assign) NSTimeInterval startTs;

@end

@implementation RtspHlsPlayerViewController

- (instancetype)initWithRtspUrl:(NSString*)url title:(NSString*)title {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        self.rtspUrl = url ?: @"";
        self.playerTitle = title ?: @"Live";
        self.sessionId = -1;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.blackColor;

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];

    [NSLayoutConstraint activateConstraints:@[
        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
    ]];

    [self.spinner startAnimating];

    // simple close button
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont boldSystemFontOfSize:20];
    [close setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [close addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    [NSLayoutConstraint activateConstraints:@[
        [close.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:10],
        [close.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12],
        [close.widthAnchor constraintEqualToConstant:44],
        [close.heightAnchor constraintEqualToConstant:44],
    ]];

    if (self.rtspUrl.length == 0) {
        [self.spinner stopAnimating];
        [self.delegate rtspPlayerDidCloseWithError:@"No RTSP URL"];
        return;
    }

    [self.delegate rtspPlayerDidUpdateStatus:@"STARTING"];
    [self startFfmpegRtspToHls];
}

- (BOOL)prefersStatusBarHidden { return YES; }

- (void)onClose {
    [self stopPlaybackAndDismiss];
}

- (void)stopPlaybackAndDismiss {
    [self.pollTimer invalidate];
    self.pollTimer = nil;

    if (self.sessionId > 0) {
        // stop this session
        [FFmpegKit cancel:self.sessionId]; // official API :contentReference[oaicite:2]{index=2}
        self.sessionId = -1;
    }

    if (self.playerVC.player) {
        [self.playerVC.player pause];
        self.playerVC.player = nil;
    }

    [self cleanupHlsDir];

    [self dismissViewControllerAnimated:YES completion:^{
        [self.delegate rtspPlayerDidCloseWithError:nil];
    }];
}

- (void)cleanupHlsDir {
    if (!self.hlsDir) return;
    NSError *err = nil;
    [[NSFileManager defaultManager] removeItemAtPath:self.hlsDir error:&err];
}

- (NSString*)makeTempHlsDir {
    NSString *base = NSTemporaryDirectory();
    NSString *dir = [base stringByAppendingPathComponent:[NSString stringWithFormat:@"rtsp_hls_%@", [[NSUUID UUID] UUIDString]]];
    NSError *err = nil;
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&err];
    return dir;
}

- (void)startFfmpegRtspToHls {
    self.hlsDir = [self makeTempHlsDir];
    self.m3u8Path = [self.hlsDir stringByAppendingPathComponent:@"stream.m3u8"];

    // HLS settings tuned for low-latency preview
    // Important flags:
    // -rtsp_transport tcp: more stable for many dashcams
    // -hls_flags delete_segments+append_list: rolling playlist
    // -hls_list_size 4: short playlist
    // -hls_time 1: 1s segments
    // -c:v copy: if camera provides H264/H265 compatible stream (most do)
    // If copy fails on some cameras -> switch to -c:v h264_videotoolbox (heavier)
    NSString *cmd = [NSString stringWithFormat:
        @"-hide_banner "
         "-rtsp_transport tcp "
         "-stimeout 8000000 "
         "-fflags nobuffer "
         "-flags low_delay "
         "-i \"%@\" "
         "-an "
         "-c:v copy "
         "-f hls "
         "-hls_time 1 "
         "-hls_list_size 4 "
         "-hls_flags delete_segments+append_list+independent_segments "
         "\"%@\"",
        self.rtspUrl,
        self.m3u8Path
    ];

    self.startTs = [NSDate date].timeIntervalSince1970;

    __weak typeof(self) weakSelf = self;
    FFmpegSession *session = [FFmpegKit executeAsync:cmd
                                withCompleteCallback:^(FFmpegSession *s) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        ReturnCode *rc = [s getReturnCode];
        NSString *state = [FFmpegKitConfig sessionStateToString:[s getState]];

        if ([ReturnCode isSuccess:rc]) {
            // usually won't happen for live stream until stop, but just in case
            NSLog(@"[RtspHls] FFmpeg finished state=%@ rc=%@", state, rc);
        } else if ([ReturnCode isCancel:rc]) {
            NSLog(@"[RtspHls] FFmpeg cancelled");
        } else {
            NSLog(@"[RtspHls] FFmpeg failed state=%@ rc=%@ stack=%@", state, rc, [s getFailStackTrace]);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self.spinner stopAnimating];
                [self.delegate rtspPlayerDidUpdateStatus:@"ERROR"];
            });
        }
    }];

    self.sessionId = [session getSessionId];
    NSLog(@"[RtspHls] Started FFmpeg sessionId=%ld m3u8=%@", self.sessionId, self.m3u8Path);

    [self startPollingM3u8AndPlay];
}

- (void)startPollingM3u8AndPlay {
    [self.pollTimer invalidate];
    self.pollTimer = nil;

    __weak typeof(self) weakSelf = self;
    self.pollTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer * _Nonnull t) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        // timeout 12 seconds
        if ([NSDate date].timeIntervalSince1970 - self.startTs > 12.0) {
            [t invalidate];
            self.pollTimer = nil;
            [self.spinner stopAnimating];
            [self.delegate rtspPlayerDidUpdateStatus:@"ERROR"];
            return;
        }

        BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:self.m3u8Path];
        if (!exists) return;

        NSError *err = nil;
        NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:self.m3u8Path error:&err];
        unsigned long long size = attr ? [attr fileSize] : 0;

        if (size < 40) return; // wait until playlist has some content

        [t invalidate];
        self.pollTimer = nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            [self startAvPlayerWithM3u8];
        });
    }];
}

- (void)startAvPlayerWithM3u8 {
    NSURL *m3u8Url = [NSURL fileURLWithPath:self.m3u8Path];
    AVPlayer *player = [AVPlayer playerWithURL:m3u8Url];

    // reduce stalling for live
    if (@available(iOS 10.0, *)) {
        player.automaticallyWaitsToMinimizeStalling = NO;
    }

    self.playerVC = [[AVPlayerViewController alloc] init];
    self.playerVC.player = player;
    self.playerVC.showsPlaybackControls = NO;

    [self addChildViewController:self.playerVC];
    self.playerVC.view.frame = self.view.bounds;
    self.playerVC.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view insertSubview:self.playerVC.view atIndex:0];
    [self.playerVC didMoveToParentViewController:self];

    [self.spinner stopAnimating];
    [self.delegate rtspPlayerDidUpdateStatus:@"PLAYING"];
    [player play];
}

@end
