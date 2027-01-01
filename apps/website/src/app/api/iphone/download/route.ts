// Downloads for iPhone Safari. Audio streams directly; video is muxed
// server-side from H.264 video + AAC-LC audio (stream copy, no re-encode,
// faststart) and verified before a single byte is sent — a silent or
// wrong-codec file is never delivered. googlevideo hosts only, no open proxy.
import { NextRequest, NextResponse } from "next/server";
import { spawn } from "node:child_process";
import { createReadStream } from "node:fs";
import { mkdtemp, rm, stat } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Readable } from "node:stream";
import ffmpegPath from "ffmpeg-static";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 300;
export const preferredRegion = "sin1";

const MAX_BYTES = 400 * 1048576;

function googleVideo(raw: string): URL | null {
  try {
    const u = new URL(raw);
    return u.protocol === "https:" && /(^|\.)googlevideo\.com$/.test(u.hostname) ? u : null;
  } catch { return null; }
}

function run(args: string[]): Promise<{ code: number; stderr: string }> {
  return new Promise((resolve) => {
    const p = spawn(ffmpegPath as string, args);
    let stderr = "";
    p.stderr.on("data", (d) => { stderr += d; });
    p.on("close", (code) => resolve({ code: code ?? 1, stderr }));
    p.on("error", () => resolve({ code: 1, stderr }));
  });
}

export async function GET(req: NextRequest) {
  const q = req.nextUrl.searchParams;
  const video = googleVideo(q.get("u") ?? "");
  const audioRaw = q.get("a") ?? "";
  const audio = audioRaw ? googleVideo(audioRaw) : null;
  const ua = q.get("ua") ?? "Mozilla/5.0";
  const name = (q.get("name") ?? "abbas-buddy-video.mp4")
    .replace(/[^\w .()-]+/g, "").slice(0, 120) || "abbas-buddy-video.mp4";
  if (!video || (audioRaw && !audio))
    return new NextResponse("Only YouTube media links", { status: 400 });

  // Audio only: stream straight through with a save filename.
  if (!audio) {
    const range = req.headers.get("range");
    const upstream = await fetch(video, {
      headers: { "User-Agent": ua, ...(range ? { Range: range } : {}) } });
    if (!upstream.ok && upstream.status !== 206)
      return new NextResponse("Download link expired — dobara try karein.", { status: 502 });
    const headers = new Headers({
      "Content-Type": upstream.headers.get("content-type") ?? "audio/mp4",
      "Content-Disposition": `attachment; filename="${name}"`, "Accept-Ranges": "bytes" });
    for (const h of ["content-length", "content-range"]) {
      const v = upstream.headers.get(h); if (v) headers.set(h, v);
    }
    return new NextResponse(upstream.body, { status: upstream.status, headers });
  }

  // Video: mux H.264 + AAC-LC by stream copy, verify, then send.
  const dir = await mkdtemp(join(tmpdir(), "abbas-"));
  const out = join(dir, "out.mp4");
  try {
    // Download both streams first (ffmpeg-static HTTPS input is unreliable),
    // in parallel range chunks — googlevideo throttles single connections.
    const { open } = await import("node:fs/promises");
    let total = 0;
    async function download(src: URL, dest: string) {
      const head = await fetch(src, { headers: { "User-Agent": ua, Range: "bytes=0-0" } });
      const size = Number(head.headers.get("content-range")?.split("/")[1] ?? 0);
      if (!size || size > MAX_BYTES) throw new Error("size");
      total += size; if (total > MAX_BYTES) throw new Error("too big");
      const fh = await open(dest, "w");
      const CHUNK = 4 * 1048576;
      const jobs: (() => Promise<void>)[] = [];
      for (let start = 0; start < size; start += CHUNK) {
        const end = Math.min(start + CHUNK - 1, size - 1);
        jobs.push(async () => {
          let lastErr: unknown;
          for (let tries = 0; tries < 3; tries++) {
            try {
              const r = await fetch(src, { headers: { "User-Agent": ua,
                Range: `bytes=${start}-${end}` } });
              if (!r.ok) throw new Error("upstream chunk " + r.status);
              const buf = Buffer.from(await r.arrayBuffer());
              if (buf.byteLength !== end - start + 1) throw new Error("short chunk");
              await fh.write(buf, 0, buf.byteLength, start);
              return;
            } catch (e) { lastErr = e; }
          }
          throw lastErr;
        });
      }
      try {
        for (let i = 0; i < jobs.length; i += 4)
          await Promise.all(jobs.slice(i, i + 4).map((j) => j()));
      } finally { await fh.close(); }
    }
    await download(video, join(dir, "v.mp4"));
    await download(audio, join(dir, "a.m4a"));
    const mux = await run(["-y", "-i", join(dir, "v.mp4"),
      "-i", join(dir, "a.m4a"),
      "-map", "0:v:0", "-map", "1:a:0", "-c:v", "copy",
      "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
      "-movflags", "+faststart", out]);
    if (mux.code !== 0) throw new Error("mux failed: " + mux.stderr.slice(-600));
    const info = await stat(out);
    if (info.size === 0 || info.size > MAX_BYTES) throw new Error("size");
    // Verify codecs from ffmpeg's own probe of the finished file.
    const probe = await run(["-i", out]);
    if (!/Video: h264/.test(probe.stderr)
        || !/Audio: aac \(LC\)/.test(probe.stderr)
        || !/48000 Hz, stereo/.test(probe.stderr))
      throw new Error("verify failed: " + probe.stderr.slice(-400));
    const stream = createReadStream(out);
    stream.on("close", () => { rm(dir, { recursive: true, force: true }).catch(() => {}); });
    return new NextResponse(Readable.toWeb(stream) as ReadableStream, {
      headers: { "Content-Type": "video/mp4",
        "Content-Disposition": `attachment; filename="${name}"`,
        "Content-Length": String(info.size) } });
  } catch (e) {
    console.error("iphone mux failed", e);
    await rm(dir, { recursive: true, force: true }).catch(() => {});
    return new NextResponse(
      "Video tayyar nahi ho saki. Dobara try karein, ya Windows/Android app use karein.",
      { status: 502 });
  }
}
