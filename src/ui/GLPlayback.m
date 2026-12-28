#import "GLPlayback.h"
#import <MediaPlayer/MediaPlayer.h>
#import "GLArtCache.h"
#import "GLAudioPlayer.h"
#import "GLLibrary.h"
#import "GLLog.h"
#import "GLPaths.h"
#import "GLReplayGain.h"
#import "GLRestoreGuard.h"
#import "GLSettings.h"

NSString *const GLPlaybackDidChangeNotification = @"GLPlaybackDidChange";

@interface GLPlayback () <GLAudioPlayerDelegate>
@property (nonatomic, strong) GLPlayQueue *queue;
@property (nonatomic, strong) GLAudioPlayer *player;
@property (nonatomic) BOOL queueChanged;
@property (nonatomic, strong) NSTimer *saveTimer;
@property (nonatomic, strong) GLRestoreGuard *restoreGuard;
@property (nonatomic, strong) MPMediaItemArtwork *artwork;
@property (nonatomic, copy) NSString *artworkKey;
// YES while the player starts an entry because of a command, not because the
// track before it ended.
@property (nonatomic) BOOL manualStart;
// The time where the current entry waits, after the sound output did not open.
@property (nonatomic) double waitTime;
@property (nonatomic, strong) NSDate *sleepDate;
@property (nonatomic) BOOL sleepAtEndOfTrack;
@property (nonatomic, strong) NSTimer *sleepTimer;
@end

@implementation GLPlayback

+ (instancetype)shared {
    static GLPlayback *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [GLPlayback new]; });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _queue = [GLPlayQueue new];
        _player = [GLAudioPlayer new];
        _player.delegate = self;
        // Save the place now and then, for a stop that gives no warning.
        _saveTimer = [NSTimer scheduledTimerWithTimeInterval:15 target:self selector:@selector(saveIfPlaying)
                                                    userInfo:nil repeats:YES];
    }
    return self;
}

- (BOOL)playing {
    return self.player.playing;
}

- (GLTrack *)currentTrack {
    return self.queue.currentEntry.track;
}

- (double)currentTime {
    return self.player.currentItem ? self.player.currentTime : self.waitTime;
}

- (double)duration {
    return self.player.duration ?: self.currentTrack.duration;
}

- (BOOL)shuffle {
    return self.queue.shuffle;
}

- (void)setShuffle:(BOOL)shuffle {
    self.queue.shuffle = shuffle;
    [self queueDidChange];
}

- (GLRepeatMode)repeat {
    return self.queue.repeat;
}

- (void)setRepeat:(GLRepeatMode)repeat {
    self.queue.repeat = repeat;
    [self queueDidChange];
}

#pragma mark The queue

#pragma mark Play counts

// A play counts when the track ends, or when the owner leaves it after more
// than half of it.
- (void)countPlayOfEntry:(GLQueueEntry *)entry {
    NSString *path = entry.track.path;
    if (!path) return;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        [[GLLibrary shared] recordPlayOfPath:path];
    });
}

- (void)countCurrentIfMostlyPlayed {
    double duration = self.duration;
    if (self.player.currentItem && duration > 0 && self.currentTime >= duration / 2) {
        [self countPlayOfEntry:self.queue.currentEntry];
    }
}

#pragma mark The queue

- (void)playTracks:(NSArray *)tracks startAtIndex:(NSUInteger)index {
    [self countCurrentIfMostlyPlayed];
    [self.queue setTracks:tracks currentIndex:index];
    self.queueChanged = YES;
    [self startCurrentAtTime:0 paused:NO];
}

- (void)shuffleTracks:(NSArray *)tracks {
    if (!tracks.count) return;
    self.queue.shuffle = YES;
    [self playTracks:tracks startAtIndex:arc4random_uniform((uint32_t)tracks.count)];
}

- (void)playNext:(NSArray *)tracks {
    BOOL wasEmpty = !self.queue.currentEntry;
    [self.queue insertNext:tracks];
    [self afterAdding:wasEmpty];
}

- (void)addToQueue:(NSArray *)tracks {
    BOOL wasEmpty = !self.queue.currentEntry;
    [self.queue append:tracks];
    [self afterAdding:wasEmpty];
}

- (void)afterAdding:(BOOL)wasEmpty {
    if (wasEmpty) {
        self.queueChanged = YES;
        [self startCurrentAtTime:0 paused:NO];
    } else {
        [self queueDidChange];
    }
}

- (void)moveEntryAtIndex:(NSUInteger)from toIndex:(NSUInteger)to {
    [self.queue moveEntryAtIndex:from toIndex:to];
    [self queueDidChange];
}

- (void)removeEntryAtIndex:(NSUInteger)index {
    if ([self.queue removeEntryAtIndex:index]) [self queueDidChange];
}

- (void)forgetPaths:(NSArray *)paths {
    if (!paths.count) return;
    BOOL currentGone = [self.queue removeEntriesWithPaths:[NSSet setWithArray:paths]];
    self.queueChanged = YES;
    if (currentGone) {
        [self.player stop];
        if (self.queue.currentEntry) [self startCurrentAtTime:0 paused:YES];
    } else {
        [self prepareNext];
    }
    [self changed];
    [self save];
}

- (void)playEntryAtIndex:(NSUInteger)index {
    if (index >= self.queue.entries.count) return;
    [self countCurrentIfMostlyPlayed];
    [self.queue moveToEntry:self.queue.entries[index]];
    [self startCurrentAtTime:0 paused:NO];
}

// The entry after the current one can be another now. Tell the player.
- (void)queueDidChange {
    self.queueChanged = YES;
    [self prepareNext];
    [self changed];
}

- (void)prepareNext {
    if (!self.player.currentItem) return;
    // With the sleep timer at the end of the track, nothing follows.
    GLQueueEntry *next = self.sleepAtEndOfTrack ? nil : self.queue.entryAfterCurrent;
    [self.player setNextItem:next path:next ? GLAbsolutePath(next.track.path) : nil gain:[self gainOfEntry:next]];
}

// The ReplayGain factor of an entry. The lists load light tracks with no
// gain, so the gain comes from the full row of the library.
- (double)gainOfEntry:(GLQueueEntry *)entry {
    GLReplayGainMode mode = [GLSettings shared].replayGainMode;
    if (!entry || mode == GLReplayGainOff) return 1;
    GLTrack *full = [[GLLibrary shared] trackWithPath:entry.track.path];
    double factor = GLReplayGainFactor(full ?: entry.track, mode);
    if (factor != 1) GLLog(@"gain %.3f for %@", factor, entry.track.path);
    return factor;
}

// Starts the current entry. A file that does not open is skipped. When the sound
// output does not open, the entry stays and waits for the play button.
- (void)startCurrentAtTime:(double)seconds paused:(BOOL)paused {
    self.waitTime = 0;
    NSUInteger tries = self.queue.entries.count;
    while (self.queue.currentEntry && tries-- > 0) {
        GLQueueEntry *entry = self.queue.currentEntry;
        self.manualStart = YES;
        BOOL started = [self.player playItem:entry path:GLAbsolutePath(entry.track.path) gain:[self gainOfEntry:entry]
                                      atTime:seconds paused:paused];
        self.manualStart = NO;
        if (started) return;
        if (self.player.outputFailed) {
            GLLog(@"cannot open the sound output for %@", entry.track.path);
            self.waitTime = seconds;
            break;
        }
        GLLog(@"cannot open %@", entry.track.path);
        GLQueueEntry *next = self.queue.entryForNext;
        if (!next) break;
        [self.queue moveToEntry:next];
        seconds = 0;
    }
    [self.player stop];
    [self changed];
}

#pragma mark Commands

- (void)togglePlay {
    if (self.playing) [self pause];
    else [self play];
}

- (void)play {
    if (!self.player.currentItem) {
        [self startCurrentAtTime:self.waitTime paused:NO];
        return;
    }
    [self.player resume];
    [self changed];
}

- (void)pause {
    [self.player pause];
    [self changed];
    [self save];
}

- (void)next {
    GLQueueEntry *next = self.queue.entryForNext;
    if (!next) return;
    [self countCurrentIfMostlyPlayed];
    [self.queue moveToEntry:next];
    [self startCurrentAtTime:0 paused:!self.playing];
}

- (void)previous {
    GLQueueEntry *before = self.queue.entryBeforeCurrent;
    if (self.currentTime >= 3 || !before) {
        [self seekToTime:0];
        return;
    }
    [self countCurrentIfMostlyPlayed];
    [self.queue moveToEntry:before];
    [self startCurrentAtTime:0 paused:!self.playing];
}

- (void)seekToTime:(double)seconds {
    [self.player seekToTime:seconds];
    [self changed];
}

- (void)handleRemoteControlEvent:(UIEvent *)event {
    if (event.type != UIEventTypeRemoteControl) return;
    switch (event.subtype) {
        case UIEventSubtypeRemoteControlPlay: [self play]; break;
        case UIEventSubtypeRemoteControlPause: [self pause]; break;
        case UIEventSubtypeRemoteControlStop: [self pause]; break;
        case UIEventSubtypeRemoteControlTogglePlayPause: [self togglePlay]; break;
        case UIEventSubtypeRemoteControlNextTrack: [self next]; break;
        case UIEventSubtypeRemoteControlPreviousTrack: [self previous]; break;
        default: break;
    }
}

#pragma mark The audio player

- (void)audioPlayer:(GLAudioPlayer *)player didStartItem:(id)item {
    // The track before this one played to its end.
    if (!self.manualStart) [self countPlayOfEntry:self.queue.currentEntry];
    [self.queue moveToEntry:item];
    GLLog(@"start %@ at %.2f", ((GLQueueEntry *)item).track.path, player.currentTime);
    [self prepareNext];
    [self changed];
    [self save];
}

- (void)audioPlayerDidFinish:(GLAudioPlayer *)player {
    GLLog(@"the queue ended");
    [self countPlayOfEntry:self.queue.currentEntry];
    // The sleep timer stopped the play at the end of the track. Wait at the
    // next track. Else go back to the first track of the queue, and wait.
    GLQueueEntry *wait = self.sleepAtEndOfTrack ? self.queue.entryForNext : self.queue.entries.firstObject;
    self.sleepAtEndOfTrack = NO;
    if (wait) {
        [self.queue moveToEntry:wait];
        [self startCurrentAtTime:0 paused:YES];
    }
    [self changed];
    [self save];
}

- (void)audioPlayerDidChangeState:(GLAudioPlayer *)player {
    [self changed];
}

#pragma mark The sleep timer

- (void)cancelSleep {
    [self.sleepTimer invalidate];
    self.sleepTimer = nil;
    self.sleepDate = nil;
    if (self.sleepAtEndOfTrack) {
        self.sleepAtEndOfTrack = NO;
        [self prepareNext];
    }
}

- (void)sleepAfterSeconds:(double)seconds {
    [self cancelSleep];
    if (seconds > 0) {
        self.sleepDate = [NSDate dateWithTimeIntervalSinceNow:seconds];
        self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:seconds target:self selector:@selector(sleepNow)
                                                         userInfo:nil repeats:NO];
    }
    [self changed];
}

- (void)sleepAtEndOfCurrentTrack {
    [self cancelSleep];
    self.sleepAtEndOfTrack = YES;
    [self prepareNext];
    [self changed];
}

// Lowers the volume over 3 seconds, and then pauses.
- (void)sleepNow {
    self.sleepTimer = nil;
    self.sleepDate = nil;
    GLLog(@"sleep timer");
    [self fadeStep:@0];
}

- (void)fadeStep:(NSNumber *)step {
    int n = step.intValue;
    if (n >= 30) {
        [self pause];
        self.player.volume = 1;
        [self changed];
        return;
    }
    self.player.volume = 1 - (n + 1) / 30.0;
    [self performSelector:@selector(fadeStep:) withObject:@(n + 1) afterDelay:0.1];
}

#pragma mark The lock screen

- (void)changed {
    GLTrack *track = self.currentTrack;
    NSMutableDictionary *info = nil;
    if (track) {
        info = [NSMutableDictionary dictionary];
        info[MPMediaItemPropertyTitle] = track.title ?: @"";
        info[MPMediaItemPropertyArtist] = track.displayArtist;
        info[MPMediaItemPropertyAlbumTitle] = track.displayAlbum;
        info[MPMediaItemPropertyPlaybackDuration] = @(self.duration);
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(self.currentTime);
        info[MPNowPlayingInfoPropertyPlaybackRate] = @(self.playing ? 1 : 0);
        info[MPNowPlayingInfoPropertyPlaybackQueueIndex] = @(self.queue.index);
        info[MPNowPlayingInfoPropertyPlaybackQueueCount] = @(self.queue.entries.count);
        if ([self.artworkKey isEqualToString:track.albumKey]) {
            if (self.artwork) info[MPMediaItemPropertyArtwork] = self.artwork;
        } else {
            [self loadArtworkOfTrack:track];
        }
    }
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
    [[NSNotificationCenter defaultCenter] postNotificationName:GLPlaybackDidChangeNotification object:self];
}

// Loads the art for the lock screen at 320 pixels, away from the main thread.
- (void)loadArtworkOfTrack:(GLTrack *)track {
    NSString *key = track.albumKey;
    self.artworkKey = key;
    self.artwork = nil;
    NSString *path = GLAbsolutePath(track.path);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSString *file = [[GLArtCache shared] thumbnailForKey:key audioPath:path pixels:320];
        UIImage *image = file ? [UIImage imageWithContentsOfFile:file] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![self.artworkKey isEqualToString:key] || !image) return;
            self.artwork = [[MPMediaItemArtwork alloc] initWithImage:image];
            [self changed];
        });
    });
}

#pragma mark The state for the next start

- (NSString *)queuePath {
    return [GLSupportDirectory() stringByAppendingPathComponent:@"queue.plist"];
}

- (NSString *)placePath {
    return [GLSupportDirectory() stringByAppendingPathComponent:@"place.plist"];
}

- (NSString *)restoreMarkPath {
    return [GLSupportDirectory() stringByAppendingPathComponent:@"restoring"];
}

- (void)saveIfPlaying {
    if (self.playing) [self save];
}

- (void)save {
    // The app can go to the back before the restore ends. The queue is empty
    // then, and the files hold the state that the restore reads.
    if (!self.queueChanged && !self.queue.currentEntry) return;
    // The queue is large and changes less often than the place, so it has its
    // own file.
    if (self.queueChanged) {
        self.queueChanged = NO;
        GLPlayQueue *copy = [self.queue copy];
        NSString *path = [self queuePath];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            NSData *data = [NSPropertyListSerialization dataWithPropertyList:copy.state
                                                                      format:NSPropertyListBinaryFormat_v1_0
                                                                     options:0 error:NULL];
            [data writeToFile:path atomically:YES];
        });
    }
    NSDictionary *place = @{ @"index": @(self.queue.index == NSNotFound ? -1 : (NSInteger)self.queue.index),
                             @"time": @(self.currentTime) };
    [place writeToFile:[self placePath] atomically:YES];
}

- (void)leave {
    [self save];
    [self.restoreGuard end];
}

- (void)restore {
    self.restoreGuard = [[GLRestoreGuard alloc] initWithPath:[self restoreMarkPath]];
    if (![self.restoreGuard begin]) {
        // The files stay, so that the launch after this one can try again.
        GLLog(@"skip the restore, because the app stopped during the last one");
        return;
    }
    // The art and the lists still load after the restore. When the app runs 10
    // seconds later, the launch is good.
    [self.restoreGuard performSelector:@selector(end) withObject:nil afterDelay:10];
    NSString *queuePath = [self queuePath];
    NSString *placePath = [self placePath];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSData *data = [NSData dataWithContentsOfFile:queuePath];
        // The files can be damaged. The queue ignores the values that are wrong.
        id saved = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable
                                                                     format:NULL error:NULL] : nil;
        NSDictionary *place = [NSDictionary dictionaryWithContentsOfFile:placePath];
        if (![saved isKindOfClass:[NSDictionary class]]) return;
        NSMutableDictionary *state = [saved mutableCopy];
        if (place[@"index"]) state[@"index"] = place[@"index"];
        NSMutableDictionary *tracks = [NSMutableDictionary dictionary];
        for (GLTrack *track in [[GLLibrary shared] allTracks]) tracks[track.path] = track;
        GLPlayQueue *queue = [GLPlayQueue queueWithState:state lookup:^GLTrack *(NSString *path) {
            return tracks[path];
        }];
        double time = [GLPlayQueue timeOfPlace:place duration:queue.currentEntry.track.duration];
        dispatch_async(dispatch_get_main_queue(), ^{
            // A play that the owner started during the load wins.
            if (self.player.currentItem || !queue.currentEntry) return;
            self.queue = queue;
            [self startCurrentAtTime:time paused:YES];
            GLLog(@"restored %lu entries at %.1f s", (unsigned long)queue.entries.count, time);
        });
    });
}

@end
