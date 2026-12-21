"use client";

import { useMemo, useState } from "react";
import {
  Captions,
  Check,
  Clapperboard,
  Download,
  FileAudio,
  HardDrive,
  History,
  ImageDown,
  Link2,
  ListVideo,
  LockKeyhole,
  MonitorPlay,
  Settings,
  ShieldCheck,
  Sparkles,
  Tv,
} from "lucide-react";
import {
  RESOLUTION_OPTIONS,
  type QualityMode,
  type ResolutionHeight,
} from "@screenvault/contracts";

const modes: Array<{
  value: QualityMode;
  title: string;
  detail: string;
  icon: typeof Tv;
  badge?: string;
}> = [
  {
    value: "tv-mp4",
    title: "TV-compatible MP4",
    detail: "Highest suitable H.264 video with AAC audio for TVs, LCDs and older Dell screens.",
    icon: Tv,
    badge: "Recommended",
  },
  {
    value: "maximum",
    title: "Maximum quality",
    detail: "Highest available stream, even when VP9/AV1 and MKV are required.",
    icon: Sparkles,
  },
  {
    value: "audio-only",
    title: "Audio only",
    detail: "Save the soundtrack as a compact audio file.",
    icon: FileAudio,
  },
];

export function DownloaderShell() {
  const [url, setUrl] = useState("");
  const [resolution, setResolution] = useState<ResolutionHeight>(1080);
  const [mode, setMode] = useState<QualityMode>("tv-mp4");
  const [subtitles, setSubtitles] = useState(false);
  const [thumbnail, setThumbnail] = useState(false);
  const [notice, setNotice] = useState("");

  const selectedResolution = useMemo(
    () => RESOLUTION_OPTIONS.find((option) => option.height === resolution),
    [resolution],
  );

  function analyse() {
    if (!url.trim()) {
      setNotice("Paste a video link first.");
      return;
    }
    setNotice(
      "Foundation ready. Step 4 will pair this interface with the private helper on your other laptop and analyse the real formats.",
    );
  }

  return (
    <div className="min-h-screen overflow-hidden bg-[#07070b] text-white">
      <div className="pointer-events-none fixed inset-0 bg-[radial-gradient(circle_at_top_right,rgba(249,115,22,.24),transparent_34rem),radial-gradient(circle_at_bottom_left,rgba(124,58,237,.20),transparent_32rem)]" />
      <header className="relative z-10 border-b border-white/10 bg-black/30 backdrop-blur">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center gap-4 px-5 py-4 sm:px-8">
          <div className="flex items-center gap-3">
            <span className="grid size-11 place-items-center rounded-2xl bg-orange-500 text-orange-950 shadow-lg shadow-orange-500/25">
              <Clapperboard className="size-6" aria-hidden />
            </span>
            <span>
              <span className="block text-lg font-black tracking-tight">ScreenVault</span>
              <span className="block text-xs font-semibold text-slate-400">Private downloader · v0.1.0</span>
            </span>
          </div>
          <nav className="ml-auto flex items-center gap-1 text-sm font-bold text-slate-300" aria-label="ScreenVault">
            <span className="hidden rounded-full bg-white px-4 py-2 text-slate-950 sm:inline-flex">Downloader</span>
            <span className="hidden items-center gap-2 rounded-full px-4 py-2 hover:bg-white/10 md:inline-flex"><ListVideo className="size-4" aria-hidden /> Queue</span>
            <span className="hidden items-center gap-2 rounded-full px-4 py-2 hover:bg-white/10 md:inline-flex"><History className="size-4" aria-hidden /> History</span>
            <span className="inline-flex items-center gap-2 rounded-full px-4 py-2 hover:bg-white/10"><Settings className="size-4" aria-hidden /> Settings</span>
          </nav>
        </div>
      </header>

      <main className="relative z-10 mx-auto grid max-w-7xl gap-8 px-5 py-10 sm:px-8 lg:grid-cols-[1.25fr_.75fr] lg:py-16">
        <section>
          <p className="inline-flex items-center gap-2 rounded-full bg-orange-500/15 px-3 py-1.5 text-xs font-black uppercase tracking-widest text-orange-300 ring-1 ring-orange-400/30">
            <LockKeyhole className="size-4" aria-hidden /> Personal use only
          </p>
          <h1 className="mt-6 max-w-3xl text-5xl font-black leading-[.95] tracking-tight sm:text-7xl">
            Your video, in the quality your screen deserves.
          </h1>
          <p className="mt-6 max-w-2xl text-lg leading-8 text-slate-300">
            Paste a link, choose the resolution, and save it through the private helper on your
            other laptop — from 360p for a small file to 2160p when the source provides it.
          </p>

          <div className="mt-9 rounded-[2rem] border border-white/10 bg-white/[.06] p-5 shadow-2xl backdrop-blur sm:p-7">
            <label htmlFor="video-url" className="text-sm font-black">Video link</label>
            <div className="mt-3 flex flex-col gap-3 sm:flex-row">
              <div className="relative flex-1">
                <Link2 className="pointer-events-none absolute left-4 top-1/2 size-5 -translate-y-1/2 text-slate-500" aria-hidden />
                <input
                  id="video-url"
                  type="url"
                  value={url}
                  onChange={(event) => setUrl(event.target.value)}
                  placeholder="Paste a YouTube video, Shorts or playlist link…"
                  className="w-full rounded-2xl border border-white/15 bg-black/50 py-4 pl-12 pr-4 text-white placeholder:text-slate-500 focus:border-orange-400 focus:outline-none"
                />
              </div>
              <button
                type="button"
                onClick={analyse}
                className="inline-flex items-center justify-center gap-2 rounded-2xl bg-orange-500 px-6 py-4 font-black text-orange-950 shadow-xl shadow-orange-500/20 transition hover:bg-orange-400"
              >
                <Sparkles className="size-5" aria-hidden /> Analyse link
              </button>
            </div>
            {notice && (
              <p role="status" className="mt-4 rounded-2xl bg-orange-500/10 p-4 text-sm font-semibold leading-6 text-orange-200 ring-1 ring-orange-400/20">
                {notice}
              </p>
            )}

            <fieldset className="mt-8">
              <legend className="text-sm font-black">Maximum resolution</legend>
              <div className="mt-3 grid grid-cols-2 gap-3 sm:grid-cols-3">
                {RESOLUTION_OPTIONS.map((option) => {
                  const selected = resolution === option.height;
                  return (
                    <button
                      key={option.height}
                      type="button"
                      onClick={() => setResolution(option.height)}
                      aria-pressed={selected}
                      className={`rounded-2xl border p-4 text-left transition ${selected ? "border-orange-400 bg-orange-500 text-orange-950" : "border-white/10 bg-black/30 hover:bg-white/10"}`}
                    >
                      <span className="flex items-center justify-between font-black">
                        {option.label}
                        {selected && <Check className="size-4" aria-hidden />}
                      </span>
                      <span className={`mt-1 block text-xs font-semibold ${selected ? "text-orange-900" : "text-slate-400"}`}>
                        {option.detail}
                      </span>
                    </button>
                  );
                })}
              </div>
            </fieldset>

            <fieldset className="mt-8">
              <legend className="text-sm font-black">Quality mode</legend>
              <div className="mt-3 grid gap-3 md:grid-cols-3">
                {modes.map((item) => {
                  const selected = mode === item.value;
                  return (
                    <button
                      key={item.value}
                      type="button"
                      onClick={() => setMode(item.value)}
                      aria-pressed={selected}
                      className={`rounded-3xl border p-5 text-left transition ${selected ? "border-violet-400 bg-violet-500/20 ring-1 ring-violet-400/40" : "border-white/10 bg-black/30 hover:bg-white/10"}`}
                    >
                      <item.icon className="size-6 text-orange-300" aria-hidden />
                      <span className="mt-4 block font-black">{item.title}</span>
                      {item.badge && <span className="mt-2 inline-block rounded-full bg-emerald-500/15 px-2 py-1 text-[11px] font-black uppercase tracking-wide text-emerald-300">{item.badge}</span>}
                      <span className="mt-2 block text-sm leading-6 text-slate-400">{item.detail}</span>
                    </button>
                  );
                })}
              </div>
            </fieldset>

            <div className="mt-6 flex flex-wrap gap-3">
              <button type="button" onClick={() => setSubtitles((value) => !value)} aria-pressed={subtitles} className={`inline-flex items-center gap-2 rounded-full border px-4 py-2.5 text-sm font-black ${subtitles ? "border-orange-400 bg-orange-500 text-orange-950" : "border-white/15 hover:bg-white/10"}`}>
                <Captions className="size-4" aria-hidden /> Subtitles
              </button>
              <button type="button" onClick={() => setThumbnail((value) => !value)} aria-pressed={thumbnail} className={`inline-flex items-center gap-2 rounded-full border px-4 py-2.5 text-sm font-black ${thumbnail ? "border-orange-400 bg-orange-500 text-orange-950" : "border-white/15 hover:bg-white/10"}`}>
                <ImageDown className="size-4" aria-hidden /> Thumbnail
              </button>
            </div>
          </div>
        </section>

        <aside className="space-y-5 lg:pt-24">
          <section className="rounded-[2rem] border border-white/10 bg-white/[.06] p-6 backdrop-blur">
            <div className="flex items-start justify-between gap-4">
              <div>
                <p className="text-xs font-black uppercase tracking-widest text-orange-300">Other-laptop helper</p>
                <h2 className="mt-2 text-2xl font-black">Ready to pair in Step 4</h2>
              </div>
              <span className="rounded-full bg-amber-500/15 px-3 py-1 text-xs font-black text-amber-300 ring-1 ring-amber-400/30">Not paired</span>
            </div>
            <p className="mt-4 leading-7 text-slate-400">
              The helper will run only on your other laptop, download directly to your chosen
              folder, and never expose a public downloading service.
            </p>
            <dl className="mt-6 space-y-3 text-sm">
              <div className="flex justify-between gap-4 rounded-2xl bg-black/30 p-4"><dt className="text-slate-400">Selected quality</dt><dd className="font-black">{selectedResolution?.label}</dd></div>
              <div className="flex justify-between gap-4 rounded-2xl bg-black/30 p-4"><dt className="text-slate-400">Mode</dt><dd className="font-black">{modes.find((item) => item.value === mode)?.title}</dd></div>
              <div className="flex justify-between gap-4 rounded-2xl bg-black/30 p-4"><dt className="text-slate-400">Extras</dt><dd className="font-black">{[subtitles && "Subtitles", thumbnail && "Thumbnail"].filter(Boolean).join(" + ") || "None"}</dd></div>
            </dl>
          </section>

          <section className="rounded-[2rem] border border-emerald-400/20 bg-emerald-500/10 p-6">
            <ShieldCheck className="size-7 text-emerald-300" aria-hidden />
            <h2 className="mt-4 text-xl font-black">Private by design</h2>
            <p className="mt-2 leading-7 text-slate-300">
              No public queue, no cloud video storage and no other users. Files stay on the
              laptop where the helper is installed.
            </p>
          </section>

          <section className="grid grid-cols-3 gap-3 text-center">
            {[
              { icon: MonitorPlay, label: "TV-ready MP4" },
              { icon: Download, label: "Queue controls" },
              { icon: HardDrive, label: "Local files" },
            ].map((item) => (
              <div key={item.label} className="rounded-3xl border border-white/10 bg-white/[.05] p-4">
                <item.icon className="mx-auto size-6 text-orange-300" aria-hidden />
                <p className="mt-3 text-xs font-black leading-5">{item.label}</p>
              </div>
            ))}
          </section>
        </aside>
      </main>

      <footer className="relative z-10 border-t border-white/10 py-6 text-center text-xs font-semibold text-slate-500">
        ScreenVault Downloader · Private personal project · Save only videos you own or have permission to download
      </footer>
    </div>
  );
}
