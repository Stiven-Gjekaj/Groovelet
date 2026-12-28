// Stops a saved state that crashes the app from doing so at each launch.
// A file marks that a restore runs. When the file is still there at the next
// launch, the app stopped during the last restore, and this restore is skipped.
// The launch after that one tries again, because the cause can be gone.

#import <Foundation/Foundation.h>

@interface GLRestoreGuard : NSObject

- (instancetype)initWithPath:(NSString *)path;
// Marks the start of a restore. Returns NO when the last restore did not end.
- (BOOL)begin;
// Marks that the app is in good order after the restore.
- (void)end;

@end
