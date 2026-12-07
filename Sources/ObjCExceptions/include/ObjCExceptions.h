#import <Foundation/Foundation.h>

/// Runs a block and turns an Objective-C exception into an NSError.
/// Swift cannot catch Objective-C exceptions, and AVAudioEngine raises them
/// (for example a tap on a device that changed format), which would abort the app.
BOOL ObjCTry(NS_NOESCAPE void (^_Nonnull block)(void), NSError *_Nullable *_Nullable error);
