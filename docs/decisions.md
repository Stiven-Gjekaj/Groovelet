# Decisions

This file records each choice of the owner and each technical decision.
Each entry gives the reason. The owner made these choices on 2026-10-17.

## What the app is

- **Groovelet is a music player for the iPhone 4S on iOS 6.1.3.**
  It plays the audio files that the app keeps on the phone. It is a native
  Objective-C app with ARC, installed as a .deb package on a jailbroken
  phone.
- **The app plays only its own files.** It does not read the iPod library
  of iTunes. Files that the app owns are the reason for a player on a
  jailbroken phone: they can be in any format, and no sync is necessary.
- **The app does not use the network**, except for the Wi-Fi upload page on
  the local network. It reads no online metadata and does no scrobbling.
- **The repository is public.** The licence is GPL-3.0-or-later. The owner changed it
  from MIT on 2026-12-07.

## Identity

- Bundle ID `io.github.stivengjekaj.groovelet`, display name `Groovelet`.
- iPhone only. iOS 6.0 or later. Portrait only.
- URL scheme `groovelet://`, for later use.

## Integration with the system

- Play continues when the screen locks (`UIBackgroundModes` audio).
- The lock screen and the multitasking bar show the title, the artist, and
  the art, with play, pause, next, and previous (`MPNowPlayingInfoCenter`
  and remote control events).
- The buttons of the headphones work.
- AirPlay audio works.
- Play pauses for a call or for Siri, and starts again after it.
- Play stops when the headphones come out.

## How files get onto the phone

- **The music is in `/var/mobile/Media/Groovelet`** (decided during 0.1,
  2026-10-17). The app is in `/Applications`, so iOS runs it as a system
  app with the home directory `/var/mobile`. All such apps share
  `/var/mobile/Documents`. Another app already keeps a video there.
  `/var/mobile/Media` is the root of AFC, the file service of iOS over USB.
- **USB copy with an AFC tool replaces iTunes File Sharing.** A test on the
  iPhone 4S (2026-10-17) showed that iTunes File Sharing cannot reach an app
  in `/Applications`: the house_arrest service of iOS answers
  `InstallationLookupFailed`, also for ZettaLite, which has
  `UIFileSharingEnabled`. Plain AFC shows `Media/Groovelet` with no
  jailbreak tool. iFunBox, iMazing, 3uTools, and `afcclient` of
  libimobiledevice copy files there.
- **A Wi-Fi upload page.** The app runs a small HTTP server that serves one
  page. A browser on the same network drops files and folders on it.
  - The server runs only while the Upload screen is open. The screen stays
    on.
  - The screen shows `http://<ip>:<port>`.
  - The page has no password. It is open only on the local network, and
    only while the owner watches the screen.
  - The page cannot download or delete files.
  - The index scans the new files when the upload ends.
  - The page sends one file at a time with `PUT /upload?path=PATH` and the
    bytes as the body (0.5). A plain PUT needs no multipart parser on the
    phone. The page shows the progress of each file.
  - The server writes to `NAME.part`, and gives the file its name at the
    end. The scan does not see a file that is not complete.
  - The server takes only audio files, JPEG and PNG images, and M3U
    playlists. It refuses a path with `..` or a hidden name.
  - The port is 8080, or a free port when 8080 is in use.
  - The app scans 3 seconds after the last file, and when the screen closes.
  - A test on 2026-10-17 sent a WAV file from a browser on the Mac to the
    iPhone 4S over Wi-Fi, and the page showed the refusal of `../evil.sh`.
- **"Open in Groovelet"** from Mail, Safari, and other apps
  (`CFBundleDocumentTypes`). iOS puts the file in `Documents/Inbox`. The app
  moves it into `Imported/`. The app declares the types of FLAC, Opus,
  Vorbis, APE, and WavPack, because iOS 6 does not know them.
- Files that scp copies into `/var/mobile/Media/Groovelet` also work.
- **No download from a URL.** It needs the TLS of mbedTLS, because the TLS
  of iOS 6 fails with many servers. ZettaLite shows this.

## Formats

- **MP3, AAC (M4A), ALAC, WAV, and AIFF use the decoders of Apple.** The
  AAC path uses the hardware, so it saves the battery.
- **FLAC, Opus, Ogg Vorbis, APE, and WavPack use FFmpeg.** The build is
  FFmpeg 7.1, LGPL only, with only the audio decoders and demuxers. It ships
  as a dylib inside the app, so that the licence of the app stays clean.
- **Hi-res files are resampled** to the rate of the output.
- **The FFmpeg build holds only audio** (0.2, 2026-10-17). It has the
  demuxers flac, ogg, ape, wv, and matroska, the decoders flac, opus, vorbis,
  ape, and wavpack, and libswresample. The dylib is 1.6 MB. It has no
  network and no zlib. `scripts/ffmpeg.sh` keeps the fix of the `movrelx`
  macro from ZettaLite, because the new Apple linker stops without it.
- **A seek in FFmpeg is exact.** The demuxer lands on a packet before the
  target. The decoder drops the frames before the target.
- **Both decoders feed one audio output**, so all formats act the same.
  Gapless play and ReplayGain need this. The app cannot use `AVPlayer` for
  this reason.

## Playback

- **One AudioQueue plays all tracks.** `GLRenderer` reads the decoders and
  fills the buffers of the queue. When a track ends inside a buffer, the next
  track starts in the same buffer. The renderer counts the frames, and the
  time of the queue tells which track plays now.
- **4 buffers of 8192 frames** (0.74 seconds). A larger buffer wakes the CPU
  less often. A seek makes a new queue and fills it at once.
- **The decoders of Apple drop the priming frames and the padding of AAC.**
  A test on the iPhone 4S (2026-10-17) decoded 3 seconds of AAC from
  ExtAudioFile as exactly 132300 frames.

- **Shuffle keeps the played tracks** (0.4). It puts only the tracks after
  the current track in a random order. When shuffle goes off, the queue
  goes back to the order of the source.
- **Repeat one plays the same entry again.** The renderer gives each play of
  an item its own start frame, so the player sees a new start.
- **A next track can come after the end of the stream.** A track that is
  shorter than the buffers (0.74 seconds) ends before the player knows the
  next track. The renderer then continues with the next track, and the
  player fills the buffers that came back empty.
- **The queue and the place stay in two property lists** in the support
  directory: `queue.plist` with the paths, and `place.plist` with the place.
  A keyed archive of 10000 tracks is slow on the A5 chip. With 10000
  entries on the iPhone 4S (2026-10-17), the save took 0.27 seconds away
  from the main thread, and the restore 0.96 seconds at the start, also
  away from the main thread. The app saves on each new track, at a pause,
  when it goes to the back, and each 15 seconds during play.
- **A saved state must never stop the app.** The restore ignores each value of
  the wrong type, and a time that is not in the track. When the sound output
  does not open, the current track stays, and the app does not try the other
  tracks.
- **A launch that stops during the restore makes the next launch skip it.** The
  file `restoring` in the support directory marks a restore. The app removes it
  after 10 seconds, or when it goes to the back. The launch after a skipped
  restore tries again, because the cause can be gone. The files of the queue
  stay until the owner plays something else.
- **Each copy of the art has its own autorelease pool.** The blocks of a busy
  queue do not free their objects between them. On a Mac (2026-12-28), 24 FLAC
  files with a picture of 5.8 MB held 139 MB without the pool and 10 MB with it.

Version 1.0 has these features:

- a queue with "play next" and "add to queue"
- shuffle, repeat all, and repeat one
- gapless play between tracks
- ReplayGain from the tags, for each track or for each album
- resume of the position and the queue after a restart
- a sleep timer

**These features are never built:** an equalizer, crossfade, play speed,
lyrics, and scrobbling.

## The library

- The app reads the tags from ID3, MP4 atoms, and Vorbis comments.
- The art comes from the art in the file, or from `cover.jpg` or
  `folder.jpg` in the folder of the track. The app does not get art online.
- The index is in SQLite (`libsqlite3` is on iOS 6). A fast scan compares
  the size and the date of each file. The scan runs in the background.
- **Group and sort rules:**
  - Artists group by the album artist, then by the artist. So a "Various
    Artists" compilation stays one album.
  - The sort ignores "The " and "A ", and uses the sort tags when a file has
    them.
  - Albums of one artist sort by year.
  - Tracks sort by disc, then by track number.
  - A file with no tags uses its folder as the album and its file name as
    the title.
  - The app does not read CUE sheets.

- **The app reads the tags with its own reader, `GLTags`** (0.3). It reads
  ID3v2 (2.2 to 2.4), ID3v1, MP4 atoms, Vorbis comments in FLAC and Ogg,
  APEv2, and the chunks of WAV and AIFF. It seeks past the bytes of a
  picture during a scan. A scan that read the art of 10000 files would read
  gigabytes on the flash of the phone. FFmpeg could read the tags, but only
  for its own formats, and a file opens slower.
- **The duration comes from the decoder.** The scan opens each new file with
  the decoder that plays it. A first scan of 10000 short MP3 files on the
  iPhone 4S took 103 seconds (2026-10-17). A scan with no change took 7
  seconds. It walks the directory and compares the size and the date.
- **Covering indexes make the long lists fast** (0.3). With 10000 tracks on
  the iPhone 4S (2026-10-17):

  | Query | Before | After |
  | --- | --- | --- |
  | All songs, by title | 1.19 s | 0.34 s |
  | The grid of the albums | 0.56 s | 0.14 s |
  | The top folder | 0.73 s | 0.24 s |

  SQLite sorted the songs in a temporary table. An index that holds all the
  columns of the list gives the rows in order. The list of songs reads only
  the columns that it shows. The folder reads only the paths, and then the
  full rows of the files in the folder.
- **The start time** with 10000 tracks (2026-10-17): the full list of songs
  shows 0.74 seconds after the launch of the app. iOS takes 0.58 seconds more
  to start the process.
- **The art of an album changes with its files.** The scan gives the keys of
  the albums that it changed. The art cache removes their copies, and makes
  them again when a list asks.

## Playlists

- The owner makes playlists in the app. A playlist can get tracks, lose
  tracks, and change its order.
- The app reads `.m3u` and `.m3u8` files in the music directory as playlists that
  cannot change.
- Three playlists are automatic: Recently Added, Most Played, and Recently
  Played. The index keeps a play count and the date of the last play of
  each track.

- **A playlist of the app keeps the paths of its tracks** (0.6), not the IDs
  of the rows. A scan gives a new ID to a file that went away and came back.
  A path that has no file now is left out of the list, and stays in the
  playlist for when the file comes back.
- **The library keeps each path decomposed** (1.0.1, 2026-10-17). The file
  system of the phone gives "A" and U+0301 for "\u00c1". An M3U file from a
  computer has "\u00c1". SQLite compares the bytes, so a song with an accent
  was missing from its playlist. The library changes each path into the
  decomposed form before it stores or looks up the path.
- **The scan finds the M3U files.** The app reads an M3U file when the
  owner opens it, so a change to the file shows at once.
- **A play counts** when the track plays to its end, or when the owner
  leaves it after more than half. The automatic playlists hold at most 100
  tracks.

## ReplayGain and the sleep timer

- **ReplayGain multiplies the samples in a decoder wrapper** (0.7). The
  factor comes from the album gain or the track gain, with the other as the
  fallback. The peak of the tag limits the factor, so the sound does not
  clip. The lists load light tracks with no gain, so the player reads the
  full row when a track starts. A change of the setting acts from the next
  track.
- **The sleep timer** pauses after 15, 30, or 45 minutes, after 1 hour, or at
  the end of the track. It lowers the volume over 3 seconds first. At the
  end of the track, the player gets no next track, and it waits at the next
  track when the sound ends.

## File management

- The app deletes a track, an album, or a folder from the phone, after a
  second question (0.7). A folder that becomes empty goes too. The music
  directory itself stays. A delete cannot go out of the music directory. A
  playlist has no delete in its menu, because it only points to its files.
- The app does not edit tags, rename files, or move files. A computer does
  that.

## The interface

- **A dark theme on the stock iOS 6 bars.** The bars have a tint. The app
  bundles the Inter font with `UIAppFonts`.
- **The colors:** the accent is coral `#FF6B4A`, and the background is
  `#111111`. They are different from the green of Spotify and the red of
  Apple Music.
- **Five tabs:** Artists, Albums, Songs, Playlists, and More. More holds
  Folders, Upload, and Settings.
- **A mini player** sits above the tab bar. A tap on it opens the full
  now-playing screen.
- **Each list has a search box** at the top.
- **The now-playing screen:**
  - large art, then the title, the artist, and the album
  - a scrubber with the elapsed time and the time left
  - previous, play or pause, and next
  - an `MPVolumeView` with the AirPlay route button
  - shuffle, repeat, the queue (with reorder by drag), and the sleep timer
  - a blurred and dark copy of the art as the background. The app makes it
    one time for each album and keeps it on disk, because a live blur is
    too slow on the A5 chip.
- **Drawing:** the views use `CALayer`, not `drawRect`, so that the lists
  scroll fast.
- **Settings:** ReplayGain (Off, Track, or Album, with Track as the
  default), rescan the library, the sort that ignores "The" (on), the
  Folders tab (on), and About with the version, the licences, and a link to
  GitHub. Nothing more.

## The brand

- The logo is a small vinyl or groove mark. The owner picks it from SVG
  drafts.
- The icon has its own round corners and gloss. iOS 6 does not add them for
  an app in `/Applications`, because it takes that app for a system app.
  RetroTube found this.
- `assets/cover.svg` is the art for a track with no art.

## Targets for speed and size

These are measured on the iPhone 4S with the tools in `probe/`.

- The library holds 10,000 tracks.
- A cold start shows the last screen in less than 1 second, before the scan.
- The lists scroll at 60 frames per second.
- The art thumbnails are made at the size of the cell and kept on disk.
- During play, the CPU use is less than 5% for MP3 and AAC, and less than
  10% for FLAC.

## Measured speed

`probe/cpu.m` measured the CPU use on the iPhone 4S during play
(2026-10-17). The value is the share of one core, over 8 seconds.

| File | Groovelet | mediaserverd |
| --- | --- | --- |
| MP3, 192 kbit/s | 2.1% | 6.3% |
| AAC, 128 kbit/s | 1.6% | 6.3% |
| FLAC, 44.1 kHz | 1.5% | 6.3% |
| FLAC, 96 kHz, 24-bit | 5.3% | 6.3% |
| Opus, 48 kHz | 6.2% | 6.2% |

The targets were less than 5% for MP3 and AAC, and less than 10% for FLAC.
mediaserverd mixes the sound for all apps. Its share does not change with
the format. The resampler causes the most cost, for 96 kHz and for the
48 kHz of Opus.

On iOS 6, `proc_pidinfo` gives the CPU time in Mach ticks, not in
nanoseconds. A busy loop showed 2.4% before the probe changed the ticks
into seconds.

## Checks on the phone

The phone has no tool that makes a touch. A debug build
(`scripts/install.sh --debug`) adds `groovelet://debug` links that run the
paths of the screens: delete, the playlists, and a scroll test. The scroll
test moves the visible list at 2000 points each second with a display link,
and logs the frames. A normal build has no debug links, because another app
must never delete music through a link.

The scroll test on the iPhone 4S (2026-10-17) with 10014 songs: the list of
songs and the grid of the albums showed 60 frames each second, with no
dropped frame.

## The checks of 1.0.0

The checks on the iPhone 4S with iOS 6.1.3 (2026-10-17) gave these results:

| Check | Result |
| --- | --- |
| MP3, AAC, ALAC, WAV, AIFF, FLAC (also 96 kHz 24-bit), Opus, Vorbis, WavPack | Each one plays. |
| APE | Not checked on the phone. No APE encoder was at hand to make a file. |
| Gapless | The second half of a FLAC sweep starts in the same buffer. The log shows no gap. |
| ReplayGain | A track with -9 dB gets the factor 0.355. |
| Lock screen | It shows the art, the title, and the artist. Play continues when the phone locks, also into the next track. |
| Sleep timer | It pauses after the time, with a fade. |
| Resume | The queue and the place come back after the app is killed. |
| Wi-Fi upload | A browser on the Mac sent a file to the phone. |
| Delete | A track, the track that plays, and a folder go away, with their rows. |
| 10000 tracks | The list of songs shows 0.74 seconds after the launch. The lists scroll at 60 frames each second. |
| CPU | 1.5% to 6.2% of one core during play. |
| The .deb | `dpkg -i` installs it, and the app starts and plays. |

These need a person with the phone: the buttons of the headphones, the
pause when the headphones come out, a call, AirPlay, "Open in" from Mail or
Safari, the long press menus, and the sound of the gapless join.

## Toolchain

- The app builds with the iOS 9.3 SDK of Theos and the clang of the current
  Xcode, as RetroTube and ZettaLite do.
- `build.sh` and `fix-sdk.sh` come from ZettaLite in their newer form:
  - `-I` and `-D` options
  - objects in `build/obj`
  - `-Werror=unguarded-availability`
  - the C string functions in the libsystem_c stub
- All code is ARM mode (`-marm`). The new Apple linker makes Thumb code that
  crashes on iOS 6 before `main` starts.
- The scripts, the packaging, and the test runner come from ZettaLite with
  the prefix `GL`. Each app stays self-contained.

## Process

- Commit subjects start with `feat:`, `fix:`, `docs:`, `chore:`, `build:`,
  `refactor:`, or `test:`. The first 4 commits have no prefix. They stay as
  they are, because the history is public.
- Releases are 0.x versions up to 1.0.0. Each release gets a tag `vX.Y.Z`,
  notes in `CHANGELOG.md`, and the .deb as an asset on GitHub. Then the
  package goes into the Cydia repository `Stiven-Gjekaj/cydia`.
- On iOS 6, a person installs the .deb with `dpkg -i`. The APT of Cydia on
  iOS 6 supports TLS 1.0 only, and GitHub Pages accepts only TLS 1.2.
