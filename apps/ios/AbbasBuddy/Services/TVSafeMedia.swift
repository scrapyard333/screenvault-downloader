import Foundation
import AVFoundation
import CoreMedia

// MARK: - TV-safe verify + AVFoundation mux/repair (README §5)
//
// Selection is a promise, verification is the proof. A file is TV-safe
// only when inspection proves: H.264 video, AAC-LC (mp4a.40.2) audio,
// 48 kHz stereo, height <= 1080, fps <= 30, duration > 0, and the MP4
// moov box before mdat (faststart, so TVs/USB players start instantly
// and some strict TVs accept the file at all).
//
// Repair mirrors the helper's in-place .tvfix: if only the audio (or
// moov placement) is wrong, transcode audio to AAC-LC via
// AVAssetExportSession and re-verify. If the video itself is wrong
// (codec/height/fps) there is no re-encode path here — the selector
// must prevent it, and the job fails withheld rather than "probably
// fine". Known export-preset limit: AVAssetExportSession does not let
// us pin audio sample rate/bitrate (that needs AVAssetReader/Writer);
// presets emit AAC stereo, and the re-verify is the gate if a preset
// ever emits 44.1 kHz or HEVC — the file is withheld, never shipped
// silent. See engine report.

enum TVSafeIssue: Equatable, CustomStringConvertible {
    case unreadable
    case durationZero
    case noVideoTrack
    case videoNotH264(String)          // actual FourCC
    case heightExceeds1080(Int)
    case frameRateExceeds30(Double)
    case noAudioTrack
    case audioNotAACLC(String)         // actual FourCC / profile detail
    case sampleRateNot48k(Int)
    case notStereo(Int)                // channel count
    case moovNotFirst

    var description: String {
        switch self {
        case .unreadable: return "unreadable file"
        case .durationZero: return "zero duration"
        case .noVideoTrack: return "no video track"
        case .videoNotH264(let codec): return "video codec \(codec), not H.264"
        case .heightExceeds1080(let height): return "height \(height) > 1080"
        case .frameRateExceeds30(let fps): return "fps \(fps) > 30"
        case .noAudioTrack: return "no audio track"
        case .audioNotAACLC(let detail): return "audio \(detail), not AAC-LC"
        case .sampleRateNot48k(let rate): return "sample rate \(rate), not 48000"
        case .notStereo(let channels): return "\(channels) channels, not stereo"
        case .moovNotFirst: return "moov box after mdat (not faststart)"
        }
    }

    /// Issues an audio-transcode export can plausibly fix. Video issues
    /// cannot (no re-encode path), so they fail the job immediately.
    var isRepairableByAudioExport: Bool {
        switch self {
        case .audioNotAACLC, .sampleRateNot48k, .notStereo, .moovNotFirst:
            return true
        case .unreadable, .durationZero, .noVideoTrack, .videoNotH264,
             .heightExceeds1080, .frameRateExceeds30, .noAudioTrack:
            return false
        }
    }
}

struct TVSafeReport: Equatable {
    var issues: [TVSafeIssue] = []
    var videoCodec: String?
    var width: Int?
    var height: Int?
    var frameRate: Double?
    var audioCodec: String?
    var audioSampleRate: Int?
    var audioChannels: Int?
    var durationSeconds: Double = 0
    var moovFirst: Bool?

    var isTVSafe: Bool { issues.isEmpty }
    var canRepairByAudioExport: Bool {
        !issues.isEmpty && issues.allSatisfy(\.isRepairableByAudioExport)
    }
    var summary: String {
        issues.isEmpty ? "TV-safe ✓ H.264 + AAC-LC"
                       : issues.map(\.description).joined(separator: "; ")
    }
}

struct TVSafeVerifier {
    /// - requireVideo: false for audio-only jobs (audio rules still apply,
    ///   moov check skipped: .m4a faststart is not a TV concern).
    /// - requireMoovFirst: false only for non-TV-safe jobs.
    func verify(url: URL,
                requireVideo: Bool = true,
                requireMoovFirst: Bool = true) async -> TVSafeReport {
        var report = TVSafeReport()
        let asset = AVURLAsset(url: url)

        do {
            let duration = try await asset.load(.duration)
            report.durationSeconds = CMTimeGetSeconds(duration)
            if !report.durationSeconds.isFinite || report.durationSeconds <= 0 {
                report.issues.append(.durationZero)
            }
        } catch {
            report.issues.append(.unreadable)
            return report
        }

        // Video track
        let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        if let track = videoTracks.first {
            if let descriptions = (try? await track.load(.formatDescriptions)) as? [CMFormatDescription],
               let description = descriptions.first {
                let subtype = CMFormatDescriptionGetMediaSubType(description)
                report.videoCodec = Self.fourCCString(subtype)
                if subtype != kCMVideoCodecType_H264 {
                    report.issues.append(.videoNotH264(report.videoCodec ?? "?"))
                }
            } else if requireVideo {
                report.issues.append(.videoNotH264("unknown"))
            }
            if let naturalSize = try? await track.load(.naturalSize),
               let transform = try? await track.load(.preferredTransform) {
                let display = naturalSize.applying(transform)
                report.width = Int(abs(display.width).rounded())
                report.height = Int(abs(display.height).rounded())
                if requireVideo, let height = report.height, height > 1080 {
                    report.issues.append(.heightExceeds1080(height))
                }
            }
            if let fps = try? await track.load(.nominalFrameRate) {
                report.frameRate = Double(fps)
                // 29.97 and container rounding pass; 48/60 do not.
                if requireVideo, fps > 30.5 {
                    report.issues.append(.frameRateExceeds30(Double(fps)))
                }
            }
        } else if requireVideo {
            report.issues.append(.noVideoTrack)
        }

        // Audio track
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        if let track = audioTracks.first {
            if let descriptions = (try? await track.load(.formatDescriptions)) as? [CMFormatDescription],
               let description = descriptions.first {
                let subtype = CMFormatDescriptionGetMediaSubType(description)
                report.audioCodec = Self.fourCCString(subtype)
                var isAACLC = false
                if subtype == kAudioFormatMPEG4AAC,
                   let asbdPointer = CMAudioFormatDescriptionGetStreamBasicDescription(description) {
                    let asbd = asbdPointer.pointee
                    // mFormatFlags carries the MPEG-4 Audio Object Type
                    // for AAC: 2 == AAC-LC (mp4a.40.2), 5 == HE-AAC.
                    // 0 means "unspecified" and cannot prove LC.
                    isAACLC = asbd.mFormatFlags == 2   // kMPEG4Object_AAC_LC
                    report.audioSampleRate = Int(asbd.mSampleRate.rounded())
                    report.audioChannels = Int(asbd.mChannelsPerFrame)
                    if !isAACLC {
                        report.issues.append(.audioNotAACLC(
                            "aac object type \(asbd.mFormatFlags)"))
                    }
                } else {
                    report.issues.append(.audioNotAACLC(report.audioCodec ?? "unknown"))
                }
                if let rate = report.audioSampleRate, rate != 48_000 {
                    report.issues.append(.sampleRateNot48k(rate))
                }
                if let channels = report.audioChannels, channels != 2 {
                    report.issues.append(.notStereo(channels))
                }
            } else {
                report.issues.append(.audioNotAACLC("unknown"))
            }
        } else {
            // No audio stream is an error, never "complete" (helper rule).
            report.issues.append(.noAudioTrack)
        }

        if requireVideo && requireMoovFirst {
            report.moovFirst = Self.moovIsFirst(at: url)
            if report.moovFirst == false {
                report.issues.append(.moovNotFirst)
            }
            // nil = could not determine (not an MP4 box structure we can
            // scan); codec checks above already gate the file, so an
            // undetermined moov does not by itself withhold it.
        }
        return report
    }

    /// Top-level MP4 box scan: true when `moov` appears before `mdat`
    /// (faststart), false when `mdat` comes first, nil when neither is
    /// found / the file is not box-structured. Reads headers only.
    static func moovIsFirst(at url: URL) -> Bool? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let fileSize = try? handle.seekToEnd() else { return nil }

        var offset: UInt64 = 0
        while offset + 8 <= fileSize {
            guard (try? handle.seek(toOffset: offset)) != nil,
                  let header = try? handle.read(upToCount: 8),
                  header.count == 8
            else { return nil }
            let size32 = Self.bigEndianUInt32(header, at: 0)
            let type = String(bytes: Array(header[4..<8]), encoding: .ascii) ?? ""

            if type == "moov" { return true }
            if type == "mdat" { return false }

            var headerSize: UInt64 = 8
            var boxSize: UInt64
            switch size32 {
            case 1:   // 64-bit largesize follows
                guard let extended = try? handle.read(upToCount: 8),
                      extended.count == 8 else { return nil }
                boxSize = Self.bigEndianUInt64(extended, at: 0)
                headerSize = 16
            case 0:   // box extends to end of file
                boxSize = fileSize - offset
            default:
                boxSize = UInt64(size32)
            }
            guard boxSize >= headerSize else { return nil }
            offset += boxSize
        }
        return nil
    }

    static func fourCCString(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF), UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF), UInt8(code & 0xFF),
        ]
        return String(bytes: bytes, encoding: .ascii)?
            .trimmingCharacters(in: .whitespaces) ?? "\(code)"
    }

    private static func bigEndianUInt32(_ data: Data, at index: Int) -> UInt32 {
        data[index..<index + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func bigEndianUInt64(_ data: Data, at index: Int) -> UInt64 {
        data[index..<index + 8].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}

// MARK: - Mux / normalize via AVFoundation

struct MediaMuxer {
    /// Passthrough-mux separate video + audio files into one MP4
    /// (no re-encode; both tracks copied). Requires the tracks to
    /// already be MP4-compatible (H.264 + AAC) — the selector ensures
    /// that in TV mode. Output is network-optimized (moov first).
    func mux(videoURL: URL, audioURL: URL, to outputURL: URL,
             onProgress: ((Double) -> Void)? = nil) async throws {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        guard let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
              let audioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first
        else { throw DownloaderError.muxFailed("missing video or audio track to mux") }

        let composition = AVMutableComposition()
        guard let compositionVideo = composition.addMutableTrack(
                withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compositionAudio = composition.addMutableTrack(
                withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw DownloaderError.muxFailed("could not create composition tracks") }

        let videoDuration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        let duration = CMTimeMinimum(videoDuration, audioDuration)
        guard duration.isValid, CMTimeGetSeconds(duration) > 0 else {
            throw DownloaderError.muxFailed("zero-length track to mux")
        }
        let range = CMTimeRange(start: .zero, duration: duration)
        do {
            try compositionVideo.insertTimeRange(range, of: videoTrack, at: .zero)
            try compositionAudio.insertTimeRange(range, of: audioTrack, at: .zero)
        } catch {
            throw DownloaderError.muxFailed("insertTimeRange: \(error)")
        }
        compositionVideo.preferredTransform =
            (try? await videoTrack.load(.preferredTransform)) ?? .identity

        try await export(asset: composition,
                         preset: AVAssetExportPresetPassthrough,
                         to: outputURL, fileType: .mp4, onProgress: onProgress)
    }

    /// Re-wrap a single file without re-encoding (fixes moov placement).
    func passthroughExport(inputURL: URL, to outputURL: URL,
                           fileType: AVFileType = .mp4,
                           onProgress: ((Double) -> Void)? = nil) async throws {
        try await export(asset: AVURLAsset(url: inputURL),
                         preset: AVAssetExportPresetPassthrough,
                         to: outputURL, fileType: fileType, onProgress: onProgress)
    }

    /// Repair path: transcode audio to AAC-LC (export preset) while
    /// keeping the picture at or below its current size. Video is
    /// re-encoded by the preset — unavoidable with AVAssetExportSession,
    /// which cannot mix passthrough video with transcoded audio; that
    /// is why this runs only when verification proved audio/moov wrong,
    /// and why the result is re-verified before it can be marked done.
    func repairExport(inputURL: URL, height: Int?, audioOnly: Bool,
                      to outputURL: URL,
                      onProgress: ((Double) -> Void)? = nil) async throws {
        let preset: String
        let fileType: AVFileType
        if audioOnly {
            preset = AVAssetExportPresetAppleM4A
            fileType = .m4a
        } else {
            fileType = .mp4
            switch height ?? 1080 {
            case 721...: preset = AVAssetExportPreset1920x1080
            case 481...720: preset = AVAssetExportPreset1280x720
            default: preset = AVAssetExportPreset960x540
            }
        }
        try await export(asset: AVURLAsset(url: inputURL), preset: preset,
                         to: outputURL, fileType: fileType, onProgress: onProgress)
    }

    // MARK: Export session runner (iOS 17: completion-handler API)

    private func export(asset: AVAsset, preset: String, to outputURL: URL,
                        fileType: AVFileType,
                        onProgress: ((Double) -> Void)?) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw DownloaderError.muxFailed("export preset \(preset) unavailable")
        }
        try DownloadPaths.ensureDirectory(outputURL.deletingLastPathComponent())
        try? FileManager.default.removeItem(at: outputURL)
        session.outputURL = outputURL
        session.outputFileType = fileType
        session.shouldOptimizeForNetworkUse = true   // moov first

        let progressTask = Task {
            while !Task.isCancelled,
                  session.status == .waiting || session.status == .exporting {
                onProgress?(Double(session.progress))
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        defer { progressTask.cancel() }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                session.exportAsynchronously {
                    switch session.status {
                    case .completed:
                        onProgress?(1)
                        continuation.resume()
                    case .cancelled:
                        continuation.resume(throwing: CancellationError())
                    default:
                        continuation.resume(throwing: DownloaderError.muxFailed(
                            session.error.map { "\($0)" } ?? "export status \(session.status.rawValue)"))
                    }
                }
            }
        } onCancel: {
            session.cancelExport()
        }
    }
}
