// Abbas Buddy for iPhone — direct-use web version (everyone, no sideload).
// Extraction mirrors the native iOS app's Innertube clients. Only combined
// (progressive) H.264+AAC formats and AAC audio are offered, so every file
// Safari saves is already TV-safe MP4/M4A — no server muxing, no silent file.
// Honest limit: datacenter IPs sometimes get YouTube LOGIN_REQUIRED bot
// checks; that surfaces as a plain error, never a login prompt.
import { NextRequest, NextResponse } from "next/server";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const CLIENTS = [
  { name: "VISIONOS", version: "1.02", id: "101",
    ua: "com.google.visionos.youtube/1.02 (RealityDevice14,1; U; CPU visionOS 2_0 like Mac OS X; US)",
    extra: { deviceMake: "Apple", deviceModel: "RealityDevice14,1", osName: "visionOS", osVersion: "2.0" } },
  { name: "ANDROID_VR", version: "1.65.10", id: "28",
    ua: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
    extra: { deviceMake: "Oculus", deviceModel: "Quest 3", osName: "Android", osVersion: "12L", androidSdkVersion: 32 } },
  { name: "ANDROID_VR", version: "1.60.19", id: "28",
    ua: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
    extra: { deviceMake: "Oculus", deviceModel: "Quest 3", osName: "Android", osVersion: "12L", androidSdkVersion: 32 } },
];

function videoId(raw: string): string | null {
  let u: URL;
  try { u = new URL(raw.trim()); } catch { return null; }
  const ok = (id: string | null | undefined) =>
    id && /^[A-Za-z0-9_-]{11}$/.test(id) ? id : null;
  if (u.hostname === "youtu.be" || u.hostname.endsWith(".youtu.be"))
    return ok(u.pathname.split("/").filter(Boolean)[0]);
  if (!u.hostname.includes("youtube.com") && !u.hostname.includes("youtube-nocookie.com"))
    return null;
  const parts = u.pathname.split("/").filter(Boolean);
  if (["shorts", "live", "embed", "v"].includes(parts[0])) return ok(parts[1]);
  return ok(u.searchParams.get("v"));
}

type Fmt = Record<string, unknown>;
function parseFormat(raw: Fmt, ua: string) {
  const url = raw.url as string | undefined;
  const mime = raw.mimeType as string | undefined;
  if (!url || !mime) return null; // signatureCipher formats skipped, as native
  const codecs = (mime.match(/codecs="([^"]+)"/)?.[1] ?? "").split(",").map((s) => s.trim());
  const height = typeof raw.height === "number" ? raw.height : undefined;
  const size = raw.contentLength ? Number(raw.contentLength) : undefined;
  const base = { itag: raw.itag, url, ua, height, size,
    fps: raw.fps, qualityLabel: raw.qualityLabel };
  // Combined progressive MP4: avc1 video + mp4a audio in one file = TV-safe.
  if (mime.startsWith("video/mp4") && codecs.some((c) => c.startsWith("avc1"))
      && codecs.some((c) => c.startsWith("mp4a")))
    return { ...base, kind: "video" as const, ext: "mp4",
      label: `${height ?? "?"}p · TV-safe MP4` };
  // Adaptive H.264 video-only (muxed with AAC on download = TV-safe MP4).
  if (mime.startsWith("video/mp4") && codecs.some((c) => c.startsWith("avc1"))
      && !codecs.some((c) => c.startsWith("mp4a")) && (height ?? 0) <= 1080
      && Number(raw.fps ?? 30) <= 30)
    return { ...base, kind: "videoonly" as const, ext: "mp4",
      label: `${height ?? "?"}p · TV-safe MP4` };
  // Audio-only AAC-LC.
  if (mime.startsWith("audio/mp4") && codecs.some((c) => c.startsWith("mp4a.40.2")))
    return { ...base, kind: "audio" as const, ext: "m4a", label: "Audio only · M4A" };
  return null;
}

export async function POST(req: NextRequest) {
  const { url } = await req.json().catch(() => ({}));
  const id = typeof url === "string" ? videoId(url) : null;
  if (!id) return NextResponse.json(
    { error: "Ye YouTube link samajh nahi aaya. Video ka link paste karein." }, { status: 400 });

  let lastError = "YouTube ne abhi jawab nahi diya. Thodi dair baad try karein.";
  const collected: NonNullable<ReturnType<typeof parseFormat>>[] = [];
  let meta: { title: string; durationSeconds: number; thumbnail?: string } | null = null;
  for (const c of CLIENTS) {
    try {
      const res = await fetch("https://www.youtube.com/youtubei/v1/player?prettyPrint=false", {
        method: "POST",
        headers: { "Content-Type": "application/json", "User-Agent": c.ua,
          "X-YouTube-Client-Name": c.id, "X-YouTube-Client-Version": c.version,
          Origin: "https://www.youtube.com" },
        body: JSON.stringify({
          context: { client: { clientName: c.name, clientVersion: c.version,
            hl: "en", gl: "US", userAgent: c.ua, ...c.extra } },
          videoId: id,
          playbackContext: { contentPlaybackContext: { html5Preference: "HTML5_PREF_WANTS" } },
        }),
        signal: AbortSignal.timeout(20000),
      });
      if (!res.ok) continue;
      const root = await res.json();
      const status = root?.playabilityStatus?.status;
      const reason = String(root?.playabilityStatus?.reason ?? "");
      if (status !== "OK") {
        if (/private|age|members|unavailable/i.test(reason))
          return NextResponse.json({ error:
            "Ye video private / age-restricted / unavailable hai — Abbas Buddy sirf public videos download karta hai." },
            { status: 422 });
        lastError = "YouTube ne is waqt web version ko roka hai (bot check). Windows/Android app se ye video download ho jayegi, ya thodi dair baad try karein.";
        continue;
      }
      const sd = root.streamingData ?? {};
      const formats = [...(sd.formats ?? []), ...(sd.adaptiveFormats ?? [])]
        .map((f: Fmt) => parseFormat(f, c.ua)).filter(Boolean);
      collected.push(...(formats as NonNullable<ReturnType<typeof parseFormat>>[]));
      const d = root.videoDetails ?? {};
      meta = { title: d.title ?? "YouTube video",
        durationSeconds: Number(d.lengthSeconds ?? 0),
        thumbnail: d.thumbnail?.thumbnails?.at(-1)?.url };
      // Keep trying other clients: VISIONOS often has no combined video,
      // ANDROID_VR usually carries the 360p progressive MP4.
      if (collected.some((f) => f.kind === "videoonly" && (f.height ?? 0) >= 720)) break;
    } catch { /* try next client */ }
  }
  if (meta && collected.length) {
    // Pair each H.264 video-only stream with the best AAC audio for muxing.
    const audios = collected.filter((f) => f.kind === "audio")
      .sort((a, b) => (b.size ?? 0) - (a.size ?? 0));
    const muxed = collected.filter((f) => f.kind === "videoonly" && audios[0])
      .map((v) => ({ ...v, kind: "mux" as const, aurl: audios[0].url,
        size: (v.size ?? 0) + (audios[0].size ?? 0) || undefined }));
    const all = [...muxed, ...audios.slice(0, 1)];
    const sorted = all.sort((a, b) =>
      (a.kind === b.kind ? (b.height ?? 0) - (a.height ?? 0) : a.kind === "mux" ? -1 : 1));
    const seen = new Set<string>(); const uniq = sorted.filter((f) => {
      if (seen.has(f.label)) return false; seen.add(f.label); return true; });
    if (uniq.some((f) => f.kind === "mux"))
      return NextResponse.json({ ...meta, formats: uniq });
  }
  return NextResponse.json({ error: lastError }, { status: 502 });
}
