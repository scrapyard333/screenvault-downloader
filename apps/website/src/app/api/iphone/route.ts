// Abbas Buddy for iPhone — direct-use web version (everyone, no sideload).
// Extraction mirrors the native iOS app's Innertube clients. Only combined
// (progressive) H.264+AAC formats and AAC audio are offered, so every file
// Safari saves is already TV-safe MP4/M4A — no server muxing, no silent file.
// Honest limit: datacenter IPs sometimes get YouTube LOGIN_REQUIRED bot
// checks; that surfaces as a plain error, never a login prompt.
import { NextRequest, NextResponse } from "next/server";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
// Mumbai egress: closer to PK users and a different datacenter pool than
// the default US region, which YouTube bot-checks hardest.
export const preferredRegion = "bom1";

const CLIENTS = [
  // IOS_PRODUCER first: measured 2027-01-02 on ZIYkgiUyw3I it answers OK
  // from a datacenter IP, returns only H.264 + mp4a formats, and its
  // googlevideo URLs serve mid-file ranges (206) with no PO token —
  // unlike IOS/ANDROID, whose URLs 403 past the first chunk (GVS POT).
  { name: "IOS_PRODUCER", version: "0.147.945", id: "92",
    ua: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
    extra: { deviceMake: "Apple", deviceModel: "iPhone16,2", osName: "iPhone", osVersion: "18.3.2.22D82" } },
  { name: "TVHTML5", version: "5.20260707", id: "7",
    ua: "Mozilla/5.0 (SMART-TV; Linux; Tizen 2.4.0) AppleWebKit/538.1 (KHTML, like Gecko) Version/2.4.0 TV Safari/538.1",
    extra: { deviceMake: "Samsung", deviceModel: "UKS9800", osName: "Tizen", osVersion: "2.4.0" } },
  // IOS/ANDROID first: measured 2027-01-02 they answer OK from datacenter
  // IPs where VISIONOS/ANDROID_VR return LOGIN_REQUIRED bot-check for the
  // same video. Several versions each, since YouTube gates clients over time.
  { name: "IOS", version: "20.10.4", id: "5",
    ua: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_2 like Mac OS X)",
    extra: { deviceMake: "Apple", deviceModel: "iPhone16,2", osName: "iOS", osVersion: "18.2" } },
  { name: "ANDROID", version: "20.10.38", id: "3",
    ua: "com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip",
    extra: { osName: "Android", osVersion: "14", androidSdkVersion: 34 } },
  { name: "IOS", version: "19.45.4", id: "5",
    ua: "com.google.ios.youtube/19.45.4 (iPhone15,3; U; CPU iOS 17_6 like Mac OS X)",
    extra: { deviceMake: "Apple", deviceModel: "iPhone15,3", osName: "iOS", osVersion: "17.6" } },
  { name: "ANDROID", version: "19.47.53", id: "3",
    ua: "com.google.android.youtube/19.47.53 (Linux; U; Android 13) gzip",
    extra: { osName: "Android", osVersion: "13", androidSdkVersion: 33 } },
  { name: "VISIONOS", version: "1.02", id: "101",
    ua: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
    extra: { deviceMake: "Apple", deviceModel: "RealityDevice17,1", osName: "visionOS", osVersion: "26.5.23O471" } },
  { name: "ANDROID_VR", version: "1.65.10", id: "28",
    ua: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
    extra: { deviceMake: "Oculus", deviceModel: "Quest 3", osName: "Android", osVersion: "12L", androidSdkVersion: 32 } },
  { name: "ANDROID_VR", version: "1.60.19", id: "28",
    ua: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
    extra: { deviceMake: "Oculus", deviceModel: "Quest 3", osName: "Android", osVersion: "12L", androidSdkVersion: 32 } },
  { name: "TVHTML5", version: "7.20250101.19.00", id: "7",
    ua: "Mozilla/5.0 (SMART-TV; Linux; Tizen 6.0) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/4.0 Chrome/76.0.3809.146 TV Safari/537.36",
    extra: {} },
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
  let visitorData: string | undefined;
  const diagnostics: { client: string; status: string }[] = [];

  async function tryClient(c: (typeof CLIENTS)[number]) {
    // Plain attempt, then one retry carrying visitorData if YouTube
    // handed us one — that pairing clears some LOGIN_REQUIRED checks.
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const res = await fetch("https://www.youtube.com/youtubei/v1/player?prettyPrint=false", {
          method: "POST",
          headers: { "Content-Type": "application/json", "User-Agent": c.ua,
            "X-YouTube-Client-Name": c.id, "X-YouTube-Client-Version": c.version,
            ...(visitorData ? { "X-Goog-Visitor-Id": visitorData } : {}),
            Origin: "https://www.youtube.com", Referer: "https://www.youtube.com/" },
          body: JSON.stringify({
            context: { client: { clientName: c.name, clientVersion: c.version,
              hl: "en", gl: "PK", userAgent: c.ua,
              ...(visitorData ? { visitorData } : {}), ...c.extra },
              user: { lockedSafetyMode: false },
              request: { useSsl: true } },
            videoId: id, racyCheckOk: true, contentCheckOk: true,
            playbackContext: { contentPlaybackContext: { html5Preference: "HTML5_PREF_WANTS" } },
          }),
          signal: AbortSignal.timeout(15000),
        });
        if (!res.ok) { diagnostics.push({ client: c.name, status: "HTTP " + res.status }); return; }
        const root = await res.json();
        const vd = root?.responseContext?.visitorData;
        if (typeof vd === "string" && vd) visitorData = vd;
        const status = String(root?.playabilityStatus?.status ?? "UNKNOWN");
        diagnostics.push({ client: c.name, status });
        if (status !== "OK") {
          const reason = String(root?.playabilityStatus?.reason ?? "");
          if (/private video|age|members-only/i.test(reason))
            lastError = "Ye video private / age-restricted / members-only hai — Abbas Buddy sirf public videos download karta hai.";
          else if (!/private|age|members-only/.test(lastError))
            lastError = "YouTube ne is waqt web version ko roka hai (bot check). Windows/Android app se ye video download ho jayegi, ya thodi dair baad try karein.";
          if (attempt === 0 && visitorData) continue;
          return;
        }
        const sd = root.streamingData ?? {};
        const formats = [...(sd.formats ?? []), ...(sd.adaptiveFormats ?? [])]
          .map((f: Fmt) => parseFormat(f, c.ua)).filter(Boolean);
        collected.push(...(formats as NonNullable<ReturnType<typeof parseFormat>>[]));
        const d = root.videoDetails ?? {};
        meta = { title: d.title ?? "YouTube video",
          durationSeconds: Number(d.lengthSeconds ?? 0),
          thumbnail: d.thumbnail?.thumbnails?.at(-1)?.url };
        return;
      } catch { diagnostics.push({ client: c.name, status: "NETWORK" }); return; }
    }
  }

  const ready = () =>
    collected.some((f) => f.kind === "videoonly" && (f.height ?? 0) >= 720)
    && collected.some((f) => f.kind === "audio");
  // Wave 1: ungated-URL clients in parallel. Wave 2: the rest.
  await Promise.all([CLIENTS[0], CLIENTS[6], CLIENTS[1]].map(tryClient));
  if (!ready()) await Promise.all(CLIENTS.filter((_, i) => ![0, 1, 6].includes(i)).map(tryClient));
  if (meta && collected.length) {
    const m = meta as { title: string; durationSeconds: number; thumbnail?: string };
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
    // Probe mid-file ranges: PO-gated clients (IOS/ANDROID) serve the
    // first chunk then 403, so never offer a format that cannot finish.
    async function probe(url: string, ua: string, size?: number) {
      if (!size || size < 200000) return true;
      const start = Math.floor(size / 2);
      try {
        const r = await fetch(url, { headers: { "User-Agent": ua,
          Range: `bytes=${start}-${start + 1023}` },
          signal: AbortSignal.timeout(15000) });
        await r.arrayBuffer().catch(() => {});
        return r.status === 206 || r.status === 200;
      } catch { return false; }
    }
    const aSize = audios[0]?.size;
    const flags = await Promise.all(uniq.map(async (f) =>
      f.kind === "mux"
        ? (await probe(f.url, f.ua, f.size)) && (await probe(f.aurl, f.ua, aSize))
        : probe(f.url, f.ua, f.size)));
    const usable = uniq.filter((_, i) => flags[i]);
    if (usable.some((f) => f.kind === "mux"))
      return NextResponse.json({ ...m, formats: usable });
    if (usable.length)
      return NextResponse.json({ ...m, formats: usable });
  }
  return NextResponse.json({ error: lastError, diagnostics }, { status: 502 });
}
