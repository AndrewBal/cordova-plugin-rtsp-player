#import <UIKit/UIKit.h>

@protocol RtspPlayerViewControllerDelegate <NSObject>
- (void)rtspPlayerDidUpdateStatus:(NSString*)status;
- (void)rtspPlayerDidSendAction:(NSDictionary*)action;
- (void)rtspPlayerDidCloseWithError:(NSString*)error;
@end

@interface RtspPlayerViewController : UIViewController

@property (nonatomic, weak) id<RtspPlayerViewControllerDelegate> delegate;

@property (nonatomic, copy) NSString *frontUrl;
@property (nonatomic, copy) NSString *rearUrl;
@property (nonatomic, copy) NSString *initialCamera; // "front"|"rear"
@property (nonatomic, copy) NSString *playerTitle;
@property (nonatomic, copy) NSString *apiBaseUrl;

- (instancetype)initWithOptions:(NSDictionary*)options;

- (void)stopAndDismiss;

@end
