#import "RtspPlayerPlugin.h"
#import "RtspPlayerViewController.h"
#import <Cordova/CDV.h>

@interface RtspPlayerPlugin () <RtspPlayerViewControllerDelegate>
@end

@implementation RtspPlayerPlugin

- (void)pluginInitialize {
    [super pluginInitialize];
    self.statusCallbackId = nil;
    self.actionCallbackId = nil;
    self.playerVC = nil;
}

- (void)setActionCallback:(CDVInvokedUrlCommand*)command {
    self.actionCallbackId = command.callbackId;

    // Keep callback alive
    CDVPluginResult* pluginResult = [CDVPluginResult resultWithStatus:CDVCommandStatus_NO_RESULT];
    [pluginResult setKeepCallbackAsBool:YES];
    [self.commandDelegate sendPluginResult:pluginResult callbackId:self.actionCallbackId];
}

- (void)play:(CDVInvokedUrlCommand*)command {
    NSString *url = (command.arguments.count > 0) ? [command.arguments objectAtIndex:0] : nil;
    NSString *title = (command.arguments.count > 1) ? [command.arguments objectAtIndex:1] : @"";

    if (url == nil || url.length == 0) {
        [self.commandDelegate sendPluginResult:[CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:@"URL is required"] callbackId:command.callbackId];
        return;
    }
    if (![[url lowercaseString] hasPrefix:@"rtsp://"]) {
        [self.commandDelegate sendPluginResult:[CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:@"Invalid URL: must start with rtsp://"] callbackId:command.callbackId];
        return;
    }

    NSDictionary *options = @{
        @"frontUrl": url,
        @"rearUrl": @"",
        @"initialCamera": @"front",
        @"title": (title ?: @""),
        @"apiBaseUrl": @"http://192.168.0.1"
    };

    [self presentPlayerWithOptions:options callbackId:command.callbackId];
}

- (void)playWithControls:(CDVInvokedUrlCommand*)command {
    if (command.arguments.count < 1 || ![[command.arguments objectAtIndex:0] isKindOfClass:[NSDictionary class]]) {
        [self.commandDelegate sendPluginResult:[CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:@"Options object is required"] callbackId:command.callbackId];
        return;
    }

    NSDictionary *options = [command.arguments objectAtIndex:0];

    NSString *frontUrl = [options objectForKey:@"frontUrl"];
    NSString *rearUrl = [options objectForKey:@"rearUrl"];

    if ((frontUrl == nil || frontUrl.length == 0) && (rearUrl == nil || rearUrl.length == 0)) {
        [self.commandDelegate sendPluginResult:[CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:@"At least frontUrl or rearUrl is required"] callbackId:command.callbackId];
        return;
    }

    // If only rear provided, map to front and start "rear" for UI label parity
    NSMutableDictionary *mutable = [options mutableCopy];
    if ((frontUrl == nil || frontUrl.length == 0) && (rearUrl != nil && rearUrl.length > 0)) {
        [mutable setObject:rearUrl forKey:@"frontUrl"];
        [mutable setObject:@"rear" forKey:@"initialCamera"];
    }

    // Defaults
    if (![mutable objectForKey:@"initialCamera"]) [mutable setObject:@"front" forKey:@"initialCamera"];
    if (![mutable objectForKey:@"title"]) [mutable setObject:@"Live Stream" forKey:@"title"];
    if (![mutable objectForKey:@"apiBaseUrl"]) [mutable setObject:@"http://192.168.0.1" forKey:@"apiBaseUrl"];
    if (![mutable objectForKey:@"rearUrl"]) [mutable setObject:@"" forKey:@"rearUrl"];

    [self presentPlayerWithOptions:mutable callbackId:command.callbackId];
}

- (void)presentPlayerWithOptions:(NSDictionary*)options callbackId:(NSString*)callbackId {
    self.statusCallbackId = callbackId;

    dispatch_async(dispatch_get_main_queue(), ^{
        // If already presented, close first
        if (self.playerVC != nil) {
            [self.playerVC stopAndDismiss];
            self.playerVC = nil;
        }

        self.playerVC = [[RtspPlayerViewController alloc] initWithOptions:options];
        self.playerVC.delegate = self;

        UIViewController *rootVC = self.viewController;
        if (rootVC == nil) {
            [self.commandDelegate sendPluginResult:[CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:@"No view controller"] callbackId:self.statusCallbackId];
            self.statusCallbackId = nil;
            return;
        }

        self.playerVC.modalPresentationStyle = UIModalPresentationFullScreen;
        [rootVC presentViewController:self.playerVC animated:YES completion:^{
            // Send initial status
            CDVPluginResult* pluginResult = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsString:@"STARTING"];
            [pluginResult setKeepCallbackAsBool:YES];
            [self.commandDelegate sendPluginResult:pluginResult callbackId:self.statusCallbackId];
        }];
    });
}

- (void)stop:(CDVInvokedUrlCommand*)command {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.playerVC != nil) {
            [self.playerVC stopAndDismiss];
            self.playerVC = nil;
        }
        [self.commandDelegate sendPluginResult:[CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsString:@"STOPPED"] callbackId:command.callbackId];
    });
}

#pragma mark - RtspPlayerViewControllerDelegate

- (void)rtspPlayerDidUpdateStatus:(NSString*)status {
    if (self.statusCallbackId == nil || status == nil) return;

    CDVPluginResult* pluginResult = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsString:status];
    [pluginResult setKeepCallbackAsBool:YES];
    [self.commandDelegate sendPluginResult:pluginResult callbackId:self.statusCallbackId];
}

- (void)rtspPlayerDidSendAction:(NSDictionary*)action {
    if (self.actionCallbackId == nil || action == nil) return;

    CDVPluginResult* pluginResult = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsDictionary:action];
    [pluginResult setKeepCallbackAsBool:YES];
    [self.commandDelegate sendPluginResult:pluginResult callbackId:self.actionCallbackId];
}

- (void)rtspPlayerDidCloseWithError:(NSString*)error {
    if (self.statusCallbackId != nil) {
        if (error != nil && error.length > 0) {
            CDVPluginResult* pluginResult = [CDVPluginResult resultWithStatus:CDVCommandStatus_ERROR messageAsString:error];
            [pluginResult setKeepCallbackAsBool:NO];
            [self.commandDelegate sendPluginResult:pluginResult callbackId:self.statusCallbackId];
        } else {
            CDVPluginResult* pluginResult = [CDVPluginResult resultWithStatus:CDVCommandStatus_OK messageAsString:@"CLOSED"];
            [pluginResult setKeepCallbackAsBool:NO];
            [self.commandDelegate sendPluginResult:pluginResult callbackId:self.statusCallbackId];
        }
        self.statusCallbackId = nil;
    }

    self.playerVC = nil;
}

@end
