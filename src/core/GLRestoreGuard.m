#import "GLRestoreGuard.h"

@interface GLRestoreGuard ()
@property (nonatomic, copy) NSString *path;
@end

@implementation GLRestoreGuard

- (instancetype)initWithPath:(NSString *)path {
    if ((self = [super init])) _path = [path copy];
    return self;
}

- (BOOL)begin {
    if ([[NSFileManager defaultManager] fileExistsAtPath:self.path]) {
        [self end];
        return NO;
    }
    // If the file cannot be written, there is no guard, and the restore runs.
    [[NSData data] writeToFile:self.path atomically:NO];
    return YES;
}

- (void)end {
    [[NSFileManager defaultManager] removeItemAtPath:self.path error:NULL];
}

@end
