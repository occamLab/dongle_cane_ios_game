//
//  MusicSources.swift
//  MusicalCaneGame
//
//  Where the music for Music Mode comes from.
//
//  A profile's song is stored in the `music` (display title) and `music_id`
//  columns of the users table. Historically `music_id` was always a
//  comma-separated list of Apple Music library persistent IDs. Built-in songs
//  are stored as `builtin:<id>` so no database migration is needed, and other
//  sources (e.g. a streaming service) can claim their own prefix later.
//
//  Music Mode only ever needs to play and pause on cue, so every source is
//  wrapped in a `CaneMusicPlayer`.
//

import Foundation
import AVFoundation
import MediaPlayer

// MARK: - Built-in (bundled, public domain) songs

/// A song that ships inside the app, so Music Mode works without Apple Music or
/// any other subscription. Only public-domain or suitably licensed recordings
/// should be added; the licence fields are kept for an in-app credits screen.
struct BuiltInSong: Decodable {
    /// Stable identifier saved in profiles. Never change it once released.
    let id: String
    let title: String
    /// Audio file name (with extension) inside the BuiltInSongs folder.
    let file: String
    let composer: String?
    let performer: String?
    let license: String?
    let source: String?

    var url: URL? {
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: BuiltInSongCatalog.folder)
    }
}

/// Loads the list of bundled songs from `BuiltInSongs/songs.json`.
///
/// To add a song: drop the audio file into the BuiltInSongs folder and add an
/// entry to songs.json. The folder is a folder reference in Xcode, so no
/// project changes are needed.
final class BuiltInSongCatalog {
    static let shared = BuiltInSongCatalog()
    static let folder = "BuiltInSongs"

    /// Songs whose audio file is actually present in the app bundle.
    let songs: [BuiltInSong]

    private init() {
        guard let url = Bundle.main.url(forResource: "songs", withExtension: "json", subdirectory: BuiltInSongCatalog.folder),
              let data = try? Data(contentsOf: url) else {
            songs = []
            return
        }
        do {
            let all = try JSONDecoder().decode([BuiltInSong].self, from: data)
            songs = all.filter { song in
                if song.url == nil {
                    print("BuiltInSongCatalog: missing audio file \(song.file) for \(song.id)")
                    return false
                }
                return true
            }
        } catch {
            print("BuiltInSongCatalog: could not read songs.json: \(error)")
            songs = []
        }
    }

    func song(withID id: String) -> BuiltInSong? {
        return songs.first { $0.id == id }
    }
}

// MARK: - Profile music selection

/// The music choice saved in a profile.
enum MusicSelection {
    case none
    case appleMusicLibrary(persistentIDs: [UInt64])
    case builtIn(id: String)
    /// Music the user plays in any other app (Tidal, Spotify, YouTube Music…).
    case otherApp

    private static let builtInPrefix = "builtin:"
    private static let otherAppID = "otherapp"
    /// Profile title shown for `.otherApp`.
    static let otherAppTitle = "Music from another app"

    /// Decodes the `music_id` column.
    init(musicID: String) {
        if musicID == MusicSelection.otherAppID {
            self = .otherApp
            return
        }
        if musicID.hasPrefix(MusicSelection.builtInPrefix) {
            self = .builtIn(id: String(musicID.dropFirst(MusicSelection.builtInPrefix.count)))
            return
        }
        let ids = musicID.split(separator: ",").compactMap { UInt64(String($0)) }
        self = ids.isEmpty ? .none : .appleMusicLibrary(persistentIDs: ids)
    }

    /// Encodes the selection for the `music_id` column.
    var musicID: String {
        switch self {
        case .none:
            return ""
        case .appleMusicLibrary(let ids):
            return ids.map { String($0) }.joined(separator: ",")
        case .builtIn(let id):
            return MusicSelection.builtInPrefix + id
        case .otherApp:
            return MusicSelection.otherAppID
        }
    }

    var needsAppleMusic: Bool {
        if case .appleMusicLibrary = self { return true }
        return false
    }
}

// MARK: - Players

/// What Music Mode needs from a music source.
protocol CaneMusicPlayer: AnyObject {
    /// False when the saved selection can't be played on this device (for
    /// example, Apple Music songs that aren't in the on-device library).
    var canPlay: Bool { get }
    func play()
    func pause()
    /// Stops playback and gets ready to start again from the beginning.
    func stop()
    /// Called when a Music Mode session starts, before the first sweep.
    func prepareForSession()
}

extension CaneMusicPlayer {
    func prepareForSession() {}
}

/// Plays songs from the user's Apple Music library through the system player.
final class AppleMusicLibraryPlayer: CaneMusicPlayer {
    private let player = MPMusicPlayerController.systemMusicPlayer
    /// Number of the saved songs that were found in the on-device library.
    let loadedItemCount: Int

    init(persistentIDs: [UInt64]) {
        var items = [MPMediaItem]()
        for persistentID in persistentIDs {
            let predicate = MPMediaPropertyPredicate(value: persistentID, forProperty: MPMediaItemPropertyPersistentID)
            if let item = MPMediaQuery(filterPredicates: [predicate]).items?.first {
                items.append(item)
            }
        }
        loadedItemCount = items.count
        player.setQueue(with: MPMediaItemCollection(items: items))
        player.repeatMode = .all
        player.prepareToPlay()
    }

    var canPlay: Bool { return loadedItemCount > 0 }
    var nowPlayingTitle: String? { return player.nowPlayingItem?.title }

    func play() { player.play() }
    func pause() { player.pause() }
    func stop() {
        player.stop()
        player.prepareToPlay()
    }
}

/// Plays a bundled song on a loop. Pausing and resuming continue from the same
/// spot, matching the Apple Music behaviour.
final class BuiltInSongPlayer: CaneMusicPlayer {
    let song: BuiltInSong
    private var player: AVAudioPlayer?

    init(song: BuiltInSong) {
        self.song = song
        // Play even when the ring/silent switch is set to silent.
        try? AVAudioSession.sharedInstance().setCategory(AVAudioSessionCategoryPlayback)
        if let url = song.url {
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.prepareToPlay()
        }
    }

    var canPlay: Bool { return player != nil }

    func play() {
        try? AVAudioSession.sharedInstance().setActive(true)
        player?.play()
    }
    func pause() { player?.pause() }
    func stop() {
        player?.stop()
        player?.currentTime = 0
        player?.prepareToPlay()
    }
}

// MARK: - Another music app

/// Controls music playing in another app (Tidal, Spotify, YouTube Music…)
/// without any service-specific integration.
///
/// iOS lets only one non-mixable audio session play at a time. To "pause" the
/// other app we activate our own playback session and play silence, which
/// interrupts it. To "play" we deactivate our session with
/// `.notifyOthersOnDeactivation`; apps that follow Apple's guidelines then
/// receive an interruption-ended notification with `.shouldResume` and resume
/// on their own. How quickly (and whether) each app resumes is up to that app,
/// so this needs to be tested per service on a real device.
final class OtherAppMusicPlayer: CaneMusicPlayer {
    private let session = AVAudioSession.sharedInstance()
    private var silencePlayer: AVAudioPlayer?
    /// True while we hold the audio session (i.e. the other app is paused).
    private var holdingSession = false
    /// What the game currently wants, used to retry a failed deactivation.
    private var wantsPlaying = false
    private var lastChange = Date()

    init() {
        silencePlayer = try? AVAudioPlayer(data: OtherAppMusicPlayer.silentWAV(seconds: 1))
        silencePlayer?.numberOfLoops = -1
        silencePlayer?.prepareToPlay()
    }

    var canPlay: Bool { return silencePlayer != nil }

    /// Pause the other app as soon as the session starts, so music only plays
    /// once the student is sweeping.
    func prepareForSession() {
        wantsPlaying = false
        grabSession()
    }

    func play() {
        wantsPlaying = true
        releaseSession(letOthersResume: true)
    }

    func pause() {
        wantsPlaying = false
        grabSession()
    }

    /// End of session: leave the other app paused.
    func stop() {
        wantsPlaying = false
        releaseSession(letOthersResume: false)
    }

    private func grabSession() {
        guard !holdingSession else { return }
        do {
            // Not mixable, so activating it interrupts the other app.
            try session.setCategory(AVAudioSessionCategoryPlayback)
            try session.setActive(true)
            silencePlayer?.play()
            holdingSession = true
            log("paused other app")
        } catch {
            log("could not grab audio session: \(error)")
        }
    }

    private func releaseSession(letOthersResume: Bool, attempt: Int = 0) {
        guard holdingSession else { return }
        silencePlayer?.pause()
        do {
            try session.setActive(false, with: letOthersResume ? .notifyOthersOnDeactivation : [])
            holdingSession = false
            log(letOthersResume ? "released audio session; other app may resume" : "released audio session quietly")
        } catch {
            // Deactivation fails while our own audio (e.g. a spoken prompt) is
            // still running. Retry briefly if the game still wants music.
            log("could not release audio session (attempt \(attempt)): \(error)")
            guard attempt < 10 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self = self, self.wantsPlaying == letOthersResume else { return }
                self.releaseSession(letOthersResume: letOthersResume, attempt: attempt + 1)
            }
        }
    }

    private func log(_ message: String) {
        let now = Date()
        print(String(format: "OtherAppMusicPlayer: %@ (+%.2fs)", message, now.timeIntervalSince(lastChange)))
        lastChange = now
    }

    /// A mono 16-bit PCM WAV file containing only silence.
    static func silentWAV(seconds: Double, sampleRate: Int = 44100) -> Data {
        let dataSize = Int(Double(sampleRate) * seconds) * 2
        var data = Data()
        func append<T>(_ value: T) {
            var v = value
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + dataSize).littleEndian)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16).littleEndian)
        append(UInt16(1).littleEndian)                 // PCM
        append(UInt16(1).littleEndian)                 // mono
        append(UInt32(sampleRate).littleEndian)
        append(UInt32(sampleRate * 2).littleEndian)    // byte rate
        append(UInt16(2).littleEndian)                 // block align
        append(UInt16(16).littleEndian)                // bits per sample
        data.append(contentsOf: Array("data".utf8)); append(UInt32(dataSize).littleEndian)
        data.append(Data(count: dataSize))
        return data
    }
}
