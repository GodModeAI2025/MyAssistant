#import <Foundation/Foundation.h>

// Keep the same unannotated Objective-C block boundary as WCSession.
// A Swift-only mock can optimize away the runtime executor checks.
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, TestActivation) {
    TestActivationInactive,
    TestActivationActivated
};
@protocol WatchVoiceTransport <NSObject>
@property (nonatomic, readonly) TestActivation activationState;
@property (nonatomic, readonly) BOOL isReachable;
- (void)sendMessageData:(NSData *)data
           replyHandler:(nullable void (^)(NSData *))replyHandler
           errorHandler:(nullable void (^)(NSError *))errorHandler;
@end
NS_ASSUME_NONNULL_END
