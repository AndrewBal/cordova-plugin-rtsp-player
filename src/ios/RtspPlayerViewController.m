#import "RtspPlayerViewController.h"
#import <MobileVLCKit/MobileVLCKit.h>

@interface RtspPlayerViewController ()

// Declare selector so compiler sees it even if header doesn’t expose it
- (NSString*)currentUrl;

@property (nonatomic, strong) UIView *videoContainer;
@property (nonatomic, strong) VLCMediaPlayer *vlcPlayer;

@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *cameraLabel;

@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *cameraSwitchButton;
@property (nonatomic, strong) UIButton *photoButton;
@property (nonatomic, strong) UIButton *recordButton;
@property (nonatomic, strong) UIButton *orientationButton;

@property (nonatomic, strong) UIView *recordDot;
@property (nonatomic, strong) UILabel *recordingLabel;

@property (nonatomic, assign) BOOL isLandscape;
@property (nonatomic, assign) BOOL isRecording;
@property (nonatomic, assign) BOOL isBusy;

@property (nonatomic, assign) NSInteger playAttempt;
@property (nonatomic, strong) NSTimer *playTimeoutTimer;
@property (nonatomic, assign) BOOL hasEverPlayed;

@property (nonatomic, copy) NSString *currentCamera; // "front"|"rear"

@end

@implementation RtspPlayerViewController

- (instancetype)initWithOptions:(NSDictionary*)options {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        self.frontUrl = [options objectForKey:@"frontUrl"] ?: @"";
        self.rearUrl = [options objectForKey:@"rearUrl"] ?: @"";
        self.initialCamera = [options objectForKey:@"initialCamera"] ?: @"front";
        self.playerTitle = [options objectForKey:@"title"] ?: @"Live Stream";
        self.apiBaseUrl = [options objectForKey:@"apiBaseUrl"] ?: @"http://192.168.0.1";

        self.currentCamera = ([self.initialCamera isEqualToString:@"rear"] ? @"rear" : @"front");
        self.isLandscape = NO;
        self.isRecording = NO;
        self.isBusy = NO;

        self.playAttempt = 0;
        self.hasEverPlayed = NO;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor blackColor];

    [self setupUI];
    [self setupVLC];
    [self updateCameraLabel];

    [self.delegate rtspPlayerDidUpdateStatus:@"STARTING"];
    [self startPlayback];
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAllButUpsideDown;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [[NSNotificationCenter defaultCenter] removeObserver:self];

    [self.playTimeoutTimer invalidate];
    self.playTimeoutTimer = nil;
}

#pragma mark - UI

- (void)setupUI {
    self.videoContainer = [[UIView alloc] initWithFrame:CGRectZero];
    self.videoContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.videoContainer.backgroundColor = [UIColor blackColor];
    [self.view addSubview:self.videoContainer];

    UIView *topBar = [[UIView alloc] initWithFrame:CGRectZero];
    topBar.translatesAutoresizingMaskIntoConstraints = NO;
    topBar.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
    [self.view addSubview:topBar];

    self.closeButton = [self makeIconButton:@"✕"];
    [self.closeButton addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:16.0];
    self.titleLabel.text = self.playerTitle;

    [topBar addSubview:self.closeButton];
    [topBar addSubview:self.titleLabel];

    UIView *bottomBar = [[UIView alloc] initWithFrame:CGRectZero];
    bottomBar.translatesAutoresizingMaskIntoConstraints = NO;
    bottomBar.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.55];
    [self.view addSubview:bottomBar];

    self.cameraSwitchButton = [self makeIconButton:@"⇄"];
    [self.cameraSwitchButton addTarget:self action:@selector(onSwitchCamera) forControlEvents:UIControlEventTouchUpInside];

    self.photoButton = [self makeIconButton:@"📷"];
    [self.photoButton addTarget:self action:@selector(onPhoto) forControlEvents:UIControlEventTouchUpInside];

    self.recordButton = [self makeIconButton:@"●"];
    [self.recordButton addTarget:self action:@selector(onRecord) forControlEvents:UIControlEventTouchUpInside];

    self.orientationButton = [self makeIconButton:@"⤢"];
    [self.orientationButton addTarget:self action:@selector(onToggleOrientation) forControlEvents:UIControlEventTouchUpInside];

    [bottomBar addSubview:self.cameraSwitchButton];
    [bottomBar addSubview:self.photoButton];
    [bottomBar addSubview:self.recordButton];
    [bottomBar addSubview:self.orientationButton];

    self.cameraLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.cameraLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.cameraLabel.textColor = [UIColor whiteColor];
    self.cameraLabel.font = [UIFont systemFontOfSize:12.0];
    self.cameraLabel.textAlignment = NSTextAlignmentCenter;
    [bottomBar addSubview:self.cameraLabel];

    UIView *recWrap = [[UIView alloc] initWithFrame:CGRectZero];
    recWrap.translatesAutoresizingMaskIntoConstraints = NO;
    recWrap.backgroundColor = [UIColor clearColor];
    [self.view addSubview:recWrap];

    self.recordDot = [[UIView alloc] initWithFrame:CGRectZero];
    self.recordDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.recordDot.backgroundColor = [UIColor redColor];
    self.recordDot.layer.cornerRadius = 4.0;
    self.recordDot.hidden = YES;

    self.recordingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.recordingLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.recordingLabel.textColor = [UIColor whiteColor];
    self.recordingLabel.font = [UIFont boldSystemFontOfSize:12.0];
    self.recordingLabel.text = @"REC";
    self.recordingLabel.hidden = YES;

    [recWrap addSubview:self.recordDot];
    [recWrap addSubview:self.recordingLabel];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.hidesWhenStopped = YES;
    [self.view addSubview:self.spinner];
    [self.spinner startAnimating];

    UILayoutGuide *g = self.view.safeAreaLayoutGuide;

    [NSLayoutConstraint activateConstraints:@[
        [self.videoContainer.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.videoContainer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.videoContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.videoContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [topBar.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [topBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [topBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [topBar.heightAnchor constraintEqualToConstant:56.0],

        [self.closeButton.leadingAnchor constraintEqualToAnchor:topBar.leadingAnchor constant:12.0],
        [self.closeButton.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [self.closeButton.widthAnchor constraintEqualToConstant:40.0],
        [self.closeButton.heightAnchor constraintEqualToConstant:40.0],

        [self.titleLabel.leadingAnchor constraintEqualToAnchor:self.closeButton.trailingAnchor constant:8.0],
        [self.titleLabel.centerYAnchor constraintEqualToAnchor:topBar.centerYAnchor],
        [self.titleLabel.trailingAnchor constraintEqualToAnchor:topBar.trailingAnchor constant:-12.0],

        [bottomBar.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [bottomBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [bottomBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [bottomBar.heightAnchor constraintEqualToConstant:86.0],

        [self.cameraSwitchButton.leadingAnchor constraintEqualToAnchor:bottomBar.leadingAnchor constant:16.0],
        [self.cameraSwitchButton.topAnchor constraintEqualToAnchor:bottomBar.topAnchor constant:10.0],
        [self.cameraSwitchButton.widthAnchor constraintEqualToConstant:46.0],
        [self.cameraSwitchButton.heightAnchor constraintEqualToConstant:46.0],

        [self.photoButton.centerXAnchor constraintEqualToAnchor:bottomBar.centerXAnchor constant:-60.0],
        [self.photoButton.centerYAnchor constraintEqualToAnchor:self.cameraSwitchButton.centerYAnchor],
        [self.photoButton.widthAnchor constraintEqualToConstant:46.0],
        [self.photoButton.heightAnchor constraintEqualToConstant:46.0],

        [self.recordButton.centerXAnchor constraintEqualToAnchor:bottomBar.centerXAnchor constant:0.0],
        [self.recordButton.centerYAnchor constraintEqualToAnchor:self.cameraSwitchButton.centerYAnchor],
        [self.recordButton.widthAnchor constraintEqualToConstant:46.0],
        [self.recordButton.heightAnchor constraintEqualToConstant:46.0],

        [self.orientationButton.centerXAnchor constraintEqualToAnchor:bottomBar.centerXAnchor constant:60.0],
        [self.orientationButton.centerYAnchor constraintEqualToAnchor:self.cameraSwitchButton.centerYAnchor],
        [self.orientationButton.widthAnchor constraintEqualToConstant:46.0],
        [self.orientationButton.heightAnchor constraintEqualToConstant:46.0],

        [self.cameraLabel.topAnchor constraintEqualToAnchor:self.cameraSwitchButton.bottomAnchor constant:4.0],
        [self.cameraLabel.centerXAnchor constraintEqualToAnchor:self.cameraSwitchButton.centerXAnchor],
        [self.cameraLabel.widthAnchor constraintEqualToConstant:80.0],

        [recWrap.topAnchor constraintEqualToAnchor:g.topAnchor constant:64.0],
        [recWrap.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16.0],
        [recWrap.heightAnchor constraintEqualToConstant:18.0],

        [self.recordDot.leadingAnchor constraintEqualToAnchor:recWrap.leadingAnchor],
        [self.recordDot.centerYAnchor constraintEqualToAnchor:recWrap.centerYAnchor],
        [self.recordDot.widthAnchor constraintEqualToConstant:8.0],
        [self.recordDot.heightAnchor constraintEqualToConstant:8.0],

        [self.recordingLabel.leadingAnchor constraintEqualToAnchor:self.recordDot.trailingAnchor constant:6.0],
        [self.recordingLabel.centerYAnchor constraintEqualToAnchor:recWrap.centerYAnchor],
        [self.recordingLabel.trailingAnchor constraintEqualToAnchor:recWrap.trailingAnchor],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor]
    ]];
}

- (UIButton*)makeIconButton:(NSString*)title {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.12];
    btn.layer.cornerRadius = 10.0;
    btn.clipsToBounds = YES;
    return btn;
}

#pragma mark - VLC

- (void)setupVLC {
    NSArray *opts = @[
        @"--network-caching=800",
        @"--clock-jitter=0",
        @"--clock-synchro=0",
        @"--no-ipv6"
    ];

    self.vlcPlayer = [[VLCMediaPlayer alloc] initWithOptions:opts];
    self.vlcPlayer.drawable = self.videoContainer;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onVLCStateChanged:)
                                                 name:VLCMediaPlayerStateChanged
                                               object:self.vlcPlayer];
}

- (void)recreatePlayerWithOptions:(NSArray *)options {
    if (self.vlcPlayer) {
        [self.vlcPlayer stop];
        self.vlcPlayer.media = nil;

        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:VLCMediaPlayerStateChanged
                                                      object:self.vlcPlayer];
    }

    self.vlcPlayer = [[VLCMediaPlayer alloc] initWithOptions:options];
    self.vlcPlayer.drawable = self.videoContainer;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onVLCStateChanged:)
                                                 name:VLCMediaPlayerStateChanged
                                               object:self.vlcPlayer];
}

- (NSString*)currentUrl {
    if ([self.currentCamera isEqualToString:@"rear"]) {
        return (self.rearUrl.length > 0 ? self.rearUrl : self.frontUrl);
    }
    return self.frontUrl;
}

- (void)startPlayback {
    self.playAttempt = 0;
    self.hasEverPlayed = NO;
    [self startPlaybackAttempt];
}

- (void)startPlaybackAttempt {
    NSString *urlStr = [self currentUrl];
    if (urlStr.length == 0) return;

    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return;

    [self.playTimeoutTimer invalidate];
    self.playTimeoutTimer = nil;

    NSArray *opts;

    if (self.playAttempt == 0) {
        opts = @[
            @"--network-caching=800",
            @"--clock-jitter=0",
            @"--clock-synchro=0",
            @"--no-ipv6"
        ];
        NSLog(@"[RtspPlayer] Attempt 0: UDP");
    } else {
        opts = @[
            @"--network-caching=1200",
            @"--rtsp-tcp",
            @"--clock-jitter=0",
            @"--clock-synchro=0",
            @"--no-ipv6"
        ];
        NSLog(@"[RtspPlayer] Attempt 1: TCP");
    }

    [self recreatePlayerWithOptions:opts];

    VLCMedia *media = [VLCMedia mediaWithURL:url];
    self.vlcPlayer.media = media;

    [self.spinner startAnimating];
    [self.delegate rtspPlayerDidUpdateStatus:@"STARTING"];
    [self.vlcPlayer play];

    __weak RtspPlayerViewController *weakSelf = self;
    self.playTimeoutTimer = [NSTimer scheduledTimerWithTimeInterval:6.0 repeats:NO block:^(NSTimer * _Nonnull timer) {
        RtspPlayerViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf.hasEverPlayed) return;

        VLCMediaPlayerState st = strongSelf.vlcPlayer.state;
        if (st == VLCMediaPlayerStateOpening || st == VLCMediaPlayerStateBuffering) {
            if (strongSelf.playAttempt == 0) {
                strongSelf.playAttempt = 1;
                [strongSelf startPlaybackAttempt];
            } else {
                NSLog(@"[RtspPlayer] All attempts failed");
                [strongSelf.spinner stopAnimating];
                [strongSelf.delegate rtspPlayerDidUpdateStatus:@"ERROR"];
            }
        }
    }];
}

- (void)onVLCStateChanged:(NSNotification*)note {
    VLCMediaPlayerState st = self.vlcPlayer.state;

    switch (st) {
        case VLCMediaPlayerStateOpening:
        case VLCMediaPlayerStateBuffering:
            [self.spinner startAnimating];
            [self.delegate rtspPlayerDidUpdateStatus:@"STARTING"];
            break;

        case VLCMediaPlayerStatePlaying:
            self.hasEverPlayed = YES;
            [self.playTimeoutTimer invalidate];
            self.playTimeoutTimer = nil;
            [self.spinner stopAnimating];
            [self.delegate rtspPlayerDidUpdateStatus:@"PLAYING"];
            break;

        case VLCMediaPlayerStateStopped:
        case VLCMediaPlayerStateEnded:
            [self.spinner stopAnimating];
            break;

        case VLCMediaPlayerStateError:
            [self.spinner stopAnimating];
            [self.delegate rtspPlayerDidUpdateStatus:@"ERROR"];
            break;

        default:
            break;
    }
}

#pragma mark - Actions

- (void)sendAction:(NSString*)action extra:(NSDictionary*)extra {
    NSMutableDictionary *payload = [NSMutableDictionary dictionary];
    [payload setObject:action forKey:@"action"];
    [payload setObject:self.currentCamera ?: @"front" forKey:@"camera"];
    if (extra) {
        [payload addEntriesFromDictionary:extra];
    }
    [self.delegate rtspPlayerDidSendAction:payload];
}

- (void)onClose {
    [self stopAndDismiss];
}

- (void)stopAndDismiss {
    [self.playTimeoutTimer invalidate];
    self.playTimeoutTimer = nil;

    if (self.vlcPlayer) {
        [self.vlcPlayer stop];
        self.vlcPlayer.media = nil;
    }

    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:^{
            [self.delegate rtspPlayerDidCloseWithError:nil];
        }];
    } else {
        [self.delegate rtspPlayerDidCloseWithError:nil];
    }
}

- (void)updateCameraLabel {
    self.cameraLabel.text = ([self.currentCamera isEqualToString:@"rear"] ? @"Rear" : @"Front");
}

- (void)onSwitchCamera {
    if (self.rearUrl.length == 0) {
        [self sendAction:@"CAMERA_SWITCHED" extra:@{ @"camera": self.currentCamera ?: @"front" }];
        return;
    }

    self.currentCamera = ([self.currentCamera isEqualToString:@"front"] ? @"rear" : @"front");
    [self updateCameraLabel];

    [self.spinner startAnimating];
    [self startPlayback];

    [self sendAction:@"CAMERA_SWITCHED" extra:@{ @"camera": self.currentCamera }];
}

- (void)onToggleOrientation {
    self.isLandscape = !self.isLandscape;
    [self sendAction:@"ORIENTATION_CHANGED" extra:@{ @"isLandscape": @(self.isLandscape) }];
}

- (void)onPhoto {
    if (self.isBusy) return;
    self.isBusy = YES;

    [self sendAction:@"PHOTO" extra:nil];

    NSString *photoUrl = [NSString stringWithFormat:@"%@/cgi-bin/hisnet/workmodecmd.cgi?-cmd=trigger", self.apiBaseUrl ?: @"http://192.168.0.1"];
    [self simpleGET:photoUrl completion:^(BOOL ok) {
        self.isBusy = NO;
        if (ok) {
            [self sendAction:@"PHOTO_SUCCESS" extra:nil];
        } else {
            [self sendAction:@"PHOTO_FAILED" extra:nil];
        }
    }];
}

- (void)onRecord {
    if (self.isBusy) return;
    self.isBusy = YES;

    BOOL toStart = !self.isRecording;
    self.isRecording = toStart;

    [self updateRecordingUI];

    NSString *action = toStart ? @"RECORD_START" : @"RECORD_STOP";
    [self sendAction:action extra:nil];

    NSString *cmd = toStart ? @"start" : @"stop";
    NSString *recordUrl = [NSString stringWithFormat:@"%@/cgi-bin/hisnet/workmodecmd.cgi?-cmd=%@", self.apiBaseUrl ?: @"http://192.168.0.1", cmd];

    [self simpleGET:recordUrl completion:^(BOOL ok) {
        self.isBusy = NO;
        if (ok) {
            [self sendAction:@"RECORD_SUCCESS" extra:nil];
        } else {
            self.isRecording = !toStart;
            [self updateRecordingUI];
            [self sendAction:@"RECORD_FAILED" extra:nil];
        }
    }];
}

- (void)updateRecordingUI {
    self.recordDot.hidden = !self.isRecording;
    self.recordingLabel.hidden = !self.isRecording;

    if (self.isRecording) {
        [self startBlink:self.recordDot];
    } else {
        [self.recordDot.layer removeAllAnimations];
    }
}

- (void)startBlink:(UIView*)view {
    CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"opacity"];
    anim.fromValue = @(1.0);
    anim.toValue = @(0.3);
    anim.duration = 0.5;
    anim.autoreverses = YES;
    anim.repeatCount = HUGE_VALF;
    [view.layer addAnimation:anim forKey:@"blink"];
}

#pragma mark - Networking

- (void)simpleGET:(NSString*)urlStr completion:(void(^)(BOOL ok))completion {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(NO); });
        return;
    }

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
    cfg.timeoutIntervalForRequest = 5.0;
    cfg.timeoutIntervalForResource = 5.0;

    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];
    NSURLSessionDataTask *task = [session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        BOOL ok = NO;
        if (error == nil && [response isKindOfClass:[NSHTTPURLResponse class]]) {
            NSInteger code = [(NSHTTPURLResponse*)response statusCode];
            if (code == 200) {
                ok = YES;
                if (data && data.length > 0) {
                    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                    if (text.length > 0) {
                        ok = ([text rangeOfString:@"Success" options:NSCaseInsensitiveSearch].location != NSNotFound) || YES;
                    }
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ok);
        });
    }];
    [task resume];
}

@end
