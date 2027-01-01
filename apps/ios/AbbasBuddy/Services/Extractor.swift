import Foundation

// MARK: - Extractor boundary ("Python extracts; Swift downloads")
//
// iOS apps cannot spawn subprocesses, so yt-dlp on iOS must run
// in-process and only *resolve* formats/direct media URLs. Transfer,
// mux and verification are native Swift (BackgroundTransferDownloader,
// TVSafeMedia). Anything that needs yt-dlp to shell out to ffmpeg is
// out of bounds by design — the strict avc1 + mp4a.40.2 selector below
// exists so AVFoundation passthrough is enough.

/// One downloadable format as reported by the extractor (yt-dlp fields,
/// reduced to what selection/transfer need).
struct ExtractedFormat: Equatable, Sendable {
    var formatID: String
    var url: URL
    var containerExtension: String?     // "mp4", "m4a", "webm", ...
    var videoCodec: String?             // "avc1.640028", "vp09...", nil/"none" = no video
    var audioCodec: String?             // "mp4a.40.2", "opus", nil/"none" = no audio
    var width: Int?
    var height: Int?
    var fps: Double?
    var audioSampleRate: Int?
    var audioChannels: Int?
    var fileSizeBytes: Int64?
    var averageBitrateKbps: Double?
    /// Headers the media URL was issued for (User-Agent etc.). YouTube
    /// media URLs can 403 if the transfer does not replay these.
    var httpHeaders: [String: String] = [:]

    var hasVideo: Bool { Self.isPresent(videoCodec) }
    var hasAudio: Bool { Self.isPresent(audioCodec) }
    var isVideoOnly: Bool { hasVideo && !hasAudio }
    var isAudioOnly: Bool { hasAudio && !hasVideo }
    var isCombined: Bool { hasVideo && hasAudio }

    var isH264: Bool { videoCodec?.lowercased().hasPrefix("avc1") == true }
    /// AAC-LC specifically (mp4a.40.2). mp4a.40.5 (HE-AAC) and plain
    /// "mp4a" do NOT count — that distinction is the whole TV-audio bug.
    var isAACLC: Bool { audioCodec?.lowercased().hasPrefix("mp4a.40.2") == true }

    private static func isPresent(_ codec: String?) -> Bool {
        guard let codec else { return false }
        let value = codec.lowercased()
        return !value.isEmpty && value != "none"
    }
}

struct ExtractedMedia: Sendable {
    var title: String
    var thumbnailURL: URL?
    var durationSeconds: Double?
    var formats: [ExtractedFormat]
}

protocol MediaExtractor: Sendable {
    /// Engine version string for Settings → About / update prompts.
    var engineVersion: String { get }
    /// Resolve a public page URL to formats. Must never ask for login,
    /// cookies or credentials: private/restricted → .privateOrRestricted.
    func extract(url: URL) async throws -> ExtractedMedia
}

// MARK: - Strict TV-safe format selection (README §5, step 1)
//
// Mirrors the helper's selector: avc1 video + mp4a.40.2 audio only,
// height capped by the quality chip, fps <= 30, stepping height DOWN
// before ever accepting a non-TV codec. Never unrestricted bestaudio
// (that is how Opus got into TV-silent files), never VP9/AV1 in TV mode.

enum FormatSelector {
    struct Selection: Equatable {
        var video: ExtractedFormat?     // video-only, or combined
        var audio: ExtractedFormat?     // audio-only; nil when combined/audio-only job
        var isCombined: Bool { video?.isCombined == true }
        var estimatedBytes: Int64? {
            let parts = [video?.fileSizeBytes, audio?.fileSizeBytes].compactMap { $0 }
            return parts.isEmpty ? nil : parts.reduce(0, +)
        }
    }

    static func select(from formats: [ExtractedFormat],
                       quality: QualityOption,
                       tvSafe: Bool) throws -> Selection {
        if quality == .audioOnly {
            guard let audio = bestAudio(in: formats, tvSafe: tvSafe, audioOnlyJob: true)
            else { throw DownloaderError.noTVSafeFormat }
            return Selection(video: nil, audio: audio)
        }

        let maxHeight = quality.maxHeight ?? 1080
        let videoCandidates = formats.filter { format in
            guard format.hasVideo else { return false }
            if let height = format.height, height > maxHeight { return false }
            if tvSafe {
                guard format.isH264 else { return false }
                if let fps = format.fps, fps > 30.5 { return false }
                // A combined format is only TV-safe if its audio is too.
                if format.isCombined && !format.isAACLC { return false }
            }
            return true
        }.sorted(by: videoIsBetter)

        // Highest acceptable height first; at each height a separate
        // video+audio pair and a combined file compete on height, with
        // combined preferred on a tie (one transfer, no mux risk).
        for video in videoCandidates {
            if video.isCombined {
                return Selection(video: video, audio: nil)
            }
            if let audio = bestAudio(in: formats, tvSafe: tvSafe, audioOnlyJob: false) {
                return Selection(video: video, audio: audio)
            }
            // No acceptable audio at all: keep scanning lower combined
            // formats instead of pairing this video with a bad codec.
        }
        throw DownloaderError.noTVSafeFormat
    }

    private static func bestAudio(in formats: [ExtractedFormat],
                                  tvSafe: Bool,
                                  audioOnlyJob: Bool) -> ExtractedFormat? {
        let candidates = formats.filter { format in
            // For a video job the audio must be its own track; for an
            // audio-only job a combined file is acceptable (audio track
            // is extracted during normalize).
            guard audioOnlyJob ? format.hasAudio : format.isAudioOnly else { return false }
            if tvSafe && !format.isAACLC { return false }
            return true
        }
        return candidates.sorted { lhs, rhs in
            // Prefer already-48kHz stereo (skips the repair transcode),
            // then AAC-LC, then bitrate/size.
            let lhsScore = audioScore(lhs), rhsScore = audioScore(rhs)
            if lhsScore != rhsScore { return lhsScore > rhsScore }
            return (lhs.averageBitrateKbps ?? 0) > (rhs.averageBitrateKbps ?? 0)
        }.first
    }

    private static func audioScore(_ format: ExtractedFormat) -> Int {
        var score = 0
        if format.isAACLC { score += 4 }
        if format.audioSampleRate == 48_000 { score += 2 }
        if format.audioChannels == 2 { score += 1 }
        if format.isAudioOnly { score += 1 }
        return score
    }

    private static func videoIsBetter(_ lhs: ExtractedFormat,
                                      _ rhs: ExtractedFormat) -> Bool {
        let lhsHeight = lhs.height ?? 0, rhsHeight = rhs.height ?? 0
        if lhsHeight != rhsHeight { return lhsHeight > rhsHeight }
        if lhs.isCombined != rhs.isCombined { return lhs.isCombined }
        if lhs.isH264 != rhs.isH264 { return lhs.isH264 }
        let lhsFPS = lhs.fps ?? 0, rhsFPS = rhs.fps ?? 0
        if lhsFPS != rhsFPS { return lhsFPS > rhsFPS }
        return (lhs.averageBitrateKbps ?? 0) > (rhs.averageBitrateKbps ?? 0)
    }
}

// MARK: - BeeWare CPython + yt-dlp extractor (STUB — Phase 2 spike)
//
// TODO(Phase 2): this is the #1 technical risk in README §3 and is
// deliberately not faked. Wiring it up needs a Mac + the BeeWare
// Python-Apple-support XCFramework; none of that can be built or
// verified in this workspace. The implementation, when it lands, must:
//
//  1. Embed CPython (BeeWare XCFramework; stdlib binary modules shipped
//     as signed frameworks — iOS refuses unsigned .so), bundle yt-dlp
//     as a zipapp + certifi (no system CA store; set SSL_CERT_FILE).
//     App grows ~20–40 MB. No external Swift deps: bridge via the
//     CPython C API from a small C/ObjC shim target, or vendor a
//     minimal bridge — PythonKit would be an external dependency.
//  2. Initialise the interpreter ONCE, on a dedicated serial queue/
//     thread, and run every extraction there (GIL; yt-dlp is not
//     thread-safe to call concurrently). Map the returned info dict to
//     ExtractedMedia/ExtractedFormat above; pass http_headers through.
//  3. yt-dlp options: skip_download, noplaylist, socket_timeout,
//     format selection done in Swift (FormatSelector) — ask yt-dlp for
//     the full format list, never let it download or post-process
//     (no subprocess/ffmpeg exists to shell out to).
//  4. JS-challenge risk (validate FIRST in the spike, with 5 public
//     videos): modern YouTube extraction needs a JS runtime for the
//     n-parameter/signature challenges (yt-dlp-ejs). There is no Deno/
//     Node on iOS; options are JavaScriptCore (system framework, via a
//     small bridge yt-dlp-ejs can call) or a pure-Python solver path.
//     If neither passes, on-device YouTube extraction is not viable
//     and companion mode becomes the engine — do not sink weeks.
//     Related breakage to expect: PO-token requirements, SABR-only
//     formats, player-client changes. Surface these as
//     DownloaderError.engineOutdated, never as raw yt-dlp output.
//  5. Media URLs expire (hours) and may be bound to the extraction
//     User-Agent/IP: extract immediately before transfer (probe cache
//     TTL in OnDeviceDownloader is minutes, not hours), replay headers.
//  6. yt-dlp self-update (sideload/TestFlight-internal only; App Store
//     guideline 2.5.2 forbids downloaded code there): fetch the new
//     zipapp, verify signature/hash against yt-dlp's signing key
//     before swapping, keep the previous version for rollback.
//  7. Public videos only: no cookies, no login, no age-gate bypass.
//     Private/age-restricted/members-only → .privateOrRestricted.

struct BeeWareYTDlpExtractor: MediaExtractor {
    var engineVersion: String { "yt-dlp (not bundled yet)" }

    func extract(url: URL) async throws -> ExtractedMedia {
        throw DownloaderError.extractorUnavailable
    }
}

// MARK: - Direct media link extractor (works today, no Python)
//
// A pasted link that already points at a media file (.mp4/.m4v/.mov/
// .m4a/.mp3) needs no extraction: one combined format, codecs unknown
// until TVSafeVerifier inspects the downloaded file. This keeps the
// transfer/mux/verify pipeline exercisable before Phase 2 and covers
// "download this file" links honestly. Codec fields are left nil, so
// FormatSelector's TV-safe path would reject it — OnDeviceDownloader
// therefore handles direct media as its own selection and lets the
// verifier (not the selector) be the gate, repairing audio if needed.

struct DirectMediaExtractor: MediaExtractor {
    var engineVersion: String { "direct link" }

    static let supportedExtensions: Set<String> = ["mp4", "m4v", "mov", "m4a", "mp3"]

    static func isDirectMediaURL(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    func extract(url: URL) async throws -> ExtractedMedia {
        guard Self.isDirectMediaURL(url) else {
            throw DownloaderError.unsupportedLink
        }
        let ext = url.pathExtension.lowercased()
        let audioOnly = ext == "m4a" || ext == "mp3"
        let name = url.deletingPathExtension().lastPathComponent
        let format = ExtractedFormat(
            formatID: "direct",
            url: url,
            containerExtension: ext,
            // Unknown until verified; presence flags only.
            videoCodec: audioOnly ? nil : "unknown",
            audioCodec: "unknown")
        return ExtractedMedia(
            title: name.isEmpty ? "Downloaded file" : name,
            thumbnailURL: nil,
            durationSeconds: nil,
            formats: [format])
    }
}
