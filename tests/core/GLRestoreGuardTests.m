// Tests of GLRestoreGuard. A new guard with the same path is a new launch.

#import "GLRestoreGuard.h"
#import "GLTest.h"

GL_TEST(test_restore_guard_lets_a_restore_run_after_one_that_ended) {
    NSString *path = [GLTestTemporaryDirectory() stringByAppendingPathComponent:@"restoring"];
    for (int launch = 0; launch < 3; launch++) {
        GLRestoreGuard *guard = [[GLRestoreGuard alloc] initWithPath:path];
        GL_EXPECT([guard begin]);
        [guard end];
    }
}

GL_TEST(test_restore_guard_skips_one_restore_after_one_that_did_not_end) {
    NSString *path = [GLTestTemporaryDirectory() stringByAppendingPathComponent:@"restoring"];
    GL_EXPECT([[[GLRestoreGuard alloc] initWithPath:path] begin]);
    GL_EXPECT(![[[GLRestoreGuard alloc] initWithPath:path] begin]);
    GL_EXPECT([[[GLRestoreGuard alloc] initWithPath:path] begin]);
}

GL_TEST(test_restore_guard_lets_the_restore_run_when_it_cannot_write) {
    NSString *path = [GLTestTemporaryDirectory() stringByAppendingPathComponent:@"missing/restoring"];
    GL_EXPECT([[[GLRestoreGuard alloc] initWithPath:path] begin]);
    GL_EXPECT([[[GLRestoreGuard alloc] initWithPath:path] begin]);
}
