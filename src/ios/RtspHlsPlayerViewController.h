#import <UIKit/UIKit.h>

@protocol RtspHlsPlayerDelegate <NSObject>
- (void)rtspPlayerDidUpdateStatus:(NSString*)status;
- (void)rtspPlayerDidCloseWithError:(NSString*)error;
@end

@interface RtspHlsPlayerViewController : UIViewController

@property (nonatomic, weak) id<RtspHlsPlayerDelegate> delegate;

@property (nonatomic, copy) NSString *rtspUrl;
@property (nonatomic, copy) NSString *playerTitle;

- (instancetype)initWithRtspUrl:(NSString*)url title:(NSString*)title;
- (void)stopPlaybackAndDismiss;

@end
