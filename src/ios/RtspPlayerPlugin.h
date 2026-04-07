#import <Cordova/CDVPlugin.h>

@class RtspPlayerViewController;

@interface RtspPlayerPlugin : CDVPlugin

@property (nonatomic, strong) NSString *statusCallbackId;
@property (nonatomic, strong) NSString *actionCallbackId;
@property (nonatomic, strong) RtspPlayerViewController *playerVC;

- (void)play:(CDVInvokedUrlCommand*)command;
- (void)playWithControls:(CDVInvokedUrlCommand*)command;
- (void)stop:(CDVInvokedUrlCommand*)command;
- (void)setActionCallback:(CDVInvokedUrlCommand*)command;

@end
