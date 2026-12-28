# Changelog

## 1.0.3 (2026-12-28)

- The app uses much less memory when it makes the copies of large album art.
- A damaged saved queue or place does not stop the app at the start.
- When the app stops during the start, the next start does not load the last
  queue. The start after that one tries again.
- The last track and its place stay when the sound output is not ready, or
  when the app goes to the back during the start.

## 1.0.2 (2026-10-18)

- The length of an MP3 file comes from its Xing, Info, or VBRI header. iOS
  showed some low-bitrate files at 57% of their real length.
- Scan the library again, in Settings, reads each file again, so that the
  library gets the right lengths.

## 1.0.1 (2026-10-17)

- A song with an accent in its file name now shows in an M3U playlist.

## 1.0.0 (2026-10-17)

- The checks of all features on the iPhone 4S with iOS 6.1.3.
- The player screen has more room, and the volume has a margin.
- The knob of the volume is on the centre of the line.
- The ReplayGain factor of a track goes into the log.

## 0.7.0 (2026-10-17)

- ReplayGain from the tags, for each track or each album, in Settings.
- The sleep timer on the player screen: 15, 30, or 45 minutes, 1 hour, or
  the end of the track.
- Delete a track, an album, or a folder from the phone, from the menu of a
  long press.

## 0.6.0 (2026-10-17)

- Make playlists in the app. Add tracks or albums from the menu of a long
  press, change the order, remove tracks, rename, and delete.
- M3U and M3U8 files in the music directory show as playlists.
- The automatic playlists Recently Added, Most Played, and Recently Played.
- The app counts the plays of each track.

## 0.5.0 (2026-10-17)

- Upload over Wi-Fi: More, Upload shows an address. A browser on the same
  network drops files and folders on the page.
- "Open in Groovelet" from other apps puts the file in Imported.

## 0.4.0 (2026-10-17)

- A mini player above the tab bar shows the track, play or pause, and next.
- The player screen shows the art on a blurred copy of it, the scrubber,
  the controls, the volume, and the AirPlay button.
- Shuffle and repeat (all and one).
- The queue screen: move a track, remove a track, or play a track.
- A long press on a track or an album gives Play Next and Add to Queue.
- The album page has a Shuffle button.
- The queue and the place come back after a restart.
- The lock screen shows the art.

## 0.3.0 (2026-10-17)

- The app keeps an index of the music in SQLite, and scans the music
  directory at the start and when it comes back to the front.
- Five tabs: Artists, Albums, Songs, Playlists, and More. More holds Folders
  and Settings.
- The Albums tab is a grid of the art. An album page shows the tracks and a
  Play button.
- Each list has a search box, and the long lists have an index of letters.
- The app reads the tags of ID3, MP4, FLAC, Ogg, APE, WAV, and AIFF files,
  and the art in the file or in a cover image of the folder.
- A dark theme with the coral accent and the Inter font.
- With 10000 songs, the list of songs shows in 0.74 seconds after the launch.

## 0.2.0 (2026-10-17)

- The app plays FLAC, Opus, Ogg Vorbis, APE, and WavPack with an audio-only
  build of FFmpeg 7.1.
- Hi-res files and 5.1 files play as 44.1 kHz stereo.
- A seek in these formats goes to the exact frame.
- The CPU use during play is 1.5% to 6.2% of one core.

## 0.1.0 (2026-10-17)

- The app plays MP3, AAC, ALAC, WAV, and AIFF with the decoders of iOS.
- One AudioQueue plays the tracks, and the next track starts with no gap.
- The lock screen shows the track, and the remote controls and the buttons
  of the headphones work.
- Play pauses for a call and when the headphones come out.
- The music is in `/var/mobile/Media/Groovelet`. A computer copies files
  there over USB with an AFC tool.
- A plain list shows the audio files.
- `groovelet://` links play, pause, seek, and go to the next track.
