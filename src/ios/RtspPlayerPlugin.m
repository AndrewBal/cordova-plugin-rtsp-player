#import "RtspPlayerPlugin.h"
#import <Cordova/CDV.h>
#import "RtspHlsPlayerViewController.h"

@interface RtspPlayerPlugin () <RtspHlsPlayerDelegate>
@property (nonatomic, strong) RtspHlsPlayerViewController *playerVC;
@property (nonatomic, copy) NSString *callbackId;
@end

@implementation RtspPlayerPlugin

- (void)play:(CDVInvokedUrlCommand*)command {
    _eventCallbackId = command.callbackId;

    id arg0 = (command.arguments.count > 0) ? command.arguments[0] : nil;

    NSDictionary *opts = nil;
    NSString *url = @"";
    NSString *title = @"Live Stream";

    if ([arg0 isKindOfClass:[NSString class]]) {
        // play("rtsp://...")
        url = (NSString *)arg0;
        if (command.arguments.count > 1 && [command.arguments[1] isKindOfClass:[NSDictionary class]]) {
            opts = (NSDictionary *)command.arguments[1];
        }
    } else if ([arg0 isKindOfClass:[NSDictionary class]]) {
        // play({ frontUrl: "...", title: "..." })
        opts = (NSDictionary *)arg0;
    }

    if (opts) {
        // совместимость: frontUrl/url
        NSString *frontUrl = opts[@"frontUrl"];
        NSString *plainUrl = opts[@"url"];
        if (frontUrl.length > 0) url = frontUrl;
        else if (plainUrl.length > 0) url = plainUrl;

        NSString *t = opts[@"title"];
        if (t.length > 0) title = t;
    }

    // trim
    url = [url stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    if (url.length == 0) {
        CDVPluginResult *r = [CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:@"No RTSP URL"];
        [self.commandDelegate sendPluginResult:r callbackId:command.callbackId];
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        self.hlsVC = [[RtspHlsPlayerViewController alloc] initWithRtspUrl:url title:title];
        self.hlsVC.delegate = self;
        self.hlsVC.modalPresentationStyle = UIModalPresentationFullScreen;
        [self.viewController presentViewController:self.hlsVC animated:YES completion:nil];
    });

    CDVPluginResult *ok = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsString:@"OPENED"];
    [ok setKeepCallbackAsBool:YES];
    [self.commandDelegate sendPluginResult:ok callbackId:command.callbackId];
}


#pragma mark - RtspHlsPlayerDelegate

- (void)rtspPlayerDidUpdateStatus:(NSString*)status {
    if (!self.callbackId) return;

    NSDictionary *payload = @{ @"type": @"status", @"status": status ?: @"" };
    CDVPluginResult *r = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsDictionary:payload];
    [r setKeepCallbackAsBool:YES];
    [self.commandDelegate sendPluginResult:r callbackId:self.callbackId];
}

- (void)rtspPlayerDidCloseWithError:(NSString*)error {
    if (!self.callbackId) return;

    NSDictionary *payload = @{ @"type": @"closed", @"error": error ?: [NSNull null] };
    CDVPluginResult *r = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsDictionary:payload];
    [r setKeepCallbackAsBool:NO];
    [self.commandDelegate sendPluginResult:r callbackId:self.callbackId];

    self.callbackId = nil;
}

@end
