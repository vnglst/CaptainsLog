#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs `block` and reports an Objective-C exception it raises as an error.
/// Swift cannot catch these; AVFoundation raises them for invalid audio taps.
/// Returns NO and sets `error` when the block raised.
BOOL CLCatchObjCException(NS_NOESCAPE void (^block)(void), NSError *_Nullable *_Nullable error);

NS_ASSUME_NONNULL_END
