#import "CObjCException.h"

BOOL CLCatchObjCException(NS_NOESCAPE void (^block)(void), NSError *_Nullable *_Nullable error) {
    @try {
        block();
        return YES;
    } @catch (NSException *exception) {
        if (error) {
            *error = [NSError errorWithDomain:@"CaptainsLog.ObjCException"
                                         code:1
                                     userInfo:@{
                                         NSLocalizedDescriptionKey: exception.reason ?: exception.name,
                                         @"ExceptionName": exception.name,
                                     }];
        }
        return NO;
    }
}
