import Foundation

// MARK: - Pure-Swift YouTube extractor (Innertube, no Python)
//
// Spike result (2027-01-01, live-tested from the build sandbox):
// the ANDROID_VR Innertube client returns plain googlevideo URLs —
// no signature cipher, no n-parameter JS challenge, no PO token —
// including avc1 video up to 1080p and mp4a.40.2 (AAC-LC) audio,
// which is exactly the strict TV-safe pair FormatSelector wants.
// Range requests against those URLs returned 206 with the client
// User-Agent replayed. VISIONOS is tried first (same plain-URL
// behaviour per yt-dlp/YouTube.js, Nov–Dec 2026); ANDROID_VR
// 1.65.10 / 1.60.19 are fallbacks. Some videos answer
// LOGIN_REQUIRED ("confirm you're not a bot") from datacenter IPs;
// on a phone connection this is the exception, and it surfaces as
// .engineOutdated, never a login prompt. Public videos only:
// no cookies, no account, no age-gate bypass.
//
// This replaces the BeeWare/yt-dlp plan for YouTube: no embedded
// CPython (~30 MB), no JS solver, no PO-token minter. If YouTube
// closes these clients, the chain fails honestly and the extractor
// versions below are the one place to update.

struct YouTubeInnertubeExtractor: MediaExtractor {
    var engineVersion: String { "YouTube on-device (Innertube)" }

    struct ClientProfile: Sendable {
        var name: String
        var version: String
        var clientID: Int
        var userAgent: String
        var extraContext: [String: Any] {
            var context: [String: Any] = [:]
            for (key, value) in extra { context[key] = value }
            return context
        }
        var extra: [(String, Any)]
    }

    static let clients: [ClientProfile] = [
        ClientProfile(
            name: "VISIONOS", version: "1.02", clientID: 101,
            userAgent: "com.google.visionos.youtube/1.02 (RealityDevice14,1; U; CPU visionOS 2_0 like Mac OS X; US)",
            extra: [("deviceMake", "Apple"), ("deviceModel", "RealityDevice14,1"),
                    ("osName", "visionOS"), ("osVersion", "2.0")]),
        ClientProfile(
            name: "ANDROID_VR", version: "1.65.10", clientID: 28,
            userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
            extra: [("deviceMake", "Oculus"), ("deviceModel", "Quest 3"),
                    ("osName", "Android"), ("osVersion", "12L"),
                    ("androidSdkVersion", 32)]),
        ClientProfile(
            name: "ANDROID_VR", version: "1.60.19", clientID: 28,
            userAgent: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
            extra: [("deviceMake", "Oculus"), ("deviceModel", "Quest 3"),
                    ("osName", "Android"), ("osVersion", "12L"),
                    ("androidSdkVersion", 32)]),
    ]

    private let session: URLSession
    init(session: URLSession = .shared) { self.session = session }

    static func isYouTubeURL(_ url: URL) -> Bool { videoID(from: url) != nil }

    static func videoID(from url: URL) -> String? {
        let host = (url.host ?? "").lowercased()
        let parts = url.pathComponents.filter { $0 != "/" }
        func valid(_ id: String?) -> String? {
            guard let id, id.count == 11,
                  id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
            else { return nil }
            return id
        }
        if host == "youtu.be" || host.hasSuffix(".youtu.be") {
            return valid(parts.first)
        }
        guard host.contains("youtube.com") || host.contains("youtube-nocookie.com")
        else { return nil }
        if let first = parts.first,
           ["shorts", "live", "embed", "v"].contains(first) {
            return valid(parts.dropFirst().first)
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        return valid(query?.first(where: { $0.name == "v" })?.value)
    }

    func extract(url: URL) async throws -> ExtractedMedia {
        guard let videoID = Self.videoID(from: url) else {
            throw DownloaderError.unsupportedLink
        }
        var lastError: Error = DownloaderError.engineOutdated
        for client in Self.clients {
            do {
                return try await extract(videoID: videoID, client: client)
            } catch let error as DownloaderError {
                // Private/restricted is a final answer, not a client problem.
                if case .privateOrRestricted = error { throw error }
                lastError = error
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    private func extract(videoID: String, client: ClientProfile) async throws -> ExtractedMedia {
        var clientContext: [String: Any] = [
            "clientName": client.name,
            "clientVersion": client.version,
            "hl": "en", "gl": "US",
            "userAgent": client.userAgent,
        ]
        for (key, value) in client.extra { clientContext[key] = value }
        let body: [String: Any] = [
            "context": ["client": clientContext],
            "videoId": videoID,
            "playbackContext": ["contentPlaybackContext":
                                    ["html5Preference": "HTML5_PREF_WANTS"]],
        ]
        var request = URLRequest(
            url: URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(String(client.clientID), forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.version, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
        request.timeoutInterval = 30

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw DownloaderError.engineOutdated
        }
        return try Self.parsePlayerResponse(data, userAgent: client.userAgent)
    }

    /// Pure parsing, unit-testable without network.
    static func parsePlayerResponse(_ data: Data, userAgent: String) throws -> ExtractedMedia {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw DownloaderError.invalidResponse }
        let status = (root["playabilityStatus"] as? [String: Any])?["status"] as? String
        let reason = ((root["playabilityStatus"] as? [String: Any])?["reason"] as? String) ?? ""
        guard status == "OK" else {
            let lowered = reason.lowercased()
            if lowered.contains("private") || lowered.contains("age")
                || lowered.contains("members") || lowered.contains("unavailable") {
                throw DownloaderError.privateOrRestricted
            }
            // LOGIN_REQUIRED bot check, UNPLAYABLE, live/upcoming, etc.
            throw DownloaderError.engineOutdated
        }
        let streaming = root["streamingData"] as? [String: Any] ?? [:]
        let rawFormats = (streaming["adaptiveFormats"] as? [[String: Any]] ?? [])
            + (streaming["formats"] as? [[String: Any]] ?? [])
        let formats = rawFormats.compactMap { parseFormat($0, userAgent: userAgent) }
        guard !formats.isEmpty else { throw DownloaderError.noTVSafeFormat }

        let details = root["videoDetails"] as? [String: Any] ?? [:]
        let thumbs = ((details["thumbnail"] as? [String: Any])?["thumbnails"]
                      as? [[String: Any]]) ?? []
        return ExtractedMedia(
            title: (details["title"] as? String) ?? "YouTube video",
            thumbnailURL: (thumbs.last?["url"] as? String).flatMap(URL.init(string:)),
            durationSeconds: (details["lengthSeconds"] as? String).flatMap(Double.init),
            formats: formats)
    }

    static func parseFormat(_ raw: [String: Any], userAgent: String) -> ExtractedFormat? {
        // Plain URL only. signatureCipher formats need the JS solver
        // this extractor deliberately does not ship; skip them.
        guard let urlString = raw["url"] as? String,
              let url = URL(string: urlString),
              let mime = raw["mimeType"] as? String else { return nil }
        let isVideo = mime.hasPrefix("video/")
        let isAudio = mime.hasPrefix("audio/")
        guard isVideo || isAudio else { return nil }
        let container = mime.split(separator: "/").dropFirst().first?
            .split(separator: ";").first.map(String.init)
        let codecs = mime.components(separatedBy: "codecs=\"").dropFirst().first?
            .split(separator: "\"").first.map(String.init)?
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
        // Combined formats list "avc1..., mp4a..." in one mimeType.
        let videoCodec = codecs.first { !$0.hasPrefix("mp4a") && !$0.hasPrefix("opus") }
        let audioCodec = codecs.first { $0.hasPrefix("mp4a") || $0.hasPrefix("opus") }
        func int(_ key: String) -> Int? {
            if let value = raw[key] as? Int { return value }
            if let value = raw[key] as? String { return Int(value) }
            return nil
        }
        return ExtractedFormat(
            formatID: String(int("itag") ?? 0),
            url: url,
            containerExtension: container,
            videoCodec: isVideo ? (videoCodec ?? "unknown") : nil,
            audioCodec: isAudio ? (audioCodec ?? "unknown") : audioCodec,
            width: int("width"), height: int("height"),
            fps: (raw["fps"] as? NSNumber)?.doubleValue,
            audioSampleRate: int("audioSampleRate"),
            audioChannels: int("audioChannels"),
            fileSizeBytes: (raw["contentLength"] as? String).flatMap(Int64.init),
            averageBitrateKbps: (raw["averageBitrate"] as? NSNumber)
                .map { $0.doubleValue / 1000 },
            httpHeaders: ["User-Agent": userAgent])
    }
}

// MARK: - Composite: YouTube + direct media links, standalone

struct StandaloneExtractor: MediaExtractor {
    var engineVersion: String { "On-device engine v1 (YouTube + direct links)" }
    private let youtube = YouTubeInnertubeExtractor()
    private let direct = DirectMediaExtractor()

    func extract(url: URL) async throws -> ExtractedMedia {
        if DirectMediaExtractor.isDirectMediaURL(url) {
            return try await direct.extract(url: url)
        }
        if YouTubeInnertubeExtractor.isYouTubeURL(url) {
            return try await youtube.extract(url: url)
        }
        throw DownloaderError.unsupportedLink
    }
}
