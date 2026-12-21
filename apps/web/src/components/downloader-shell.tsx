"use client";

import { useCallback, useEffect, useMemo, useState, useSyncExternalStore } from "react";
import {
  Captions,
  Check,
  Clapperboard,
  Download,
  FileAudio,
  HardDrive,
  History,
  ImageDown,
  KeyRound,
  Link2,
  ListVideo,
  LoaderCircle,
  LockKeyhole,
  MonitorPlay,
  RefreshCw,
  Settings,
  ShieldCheck,
  Sparkles,
  Tv,
  Unplug,
} from "lucide-react";
import {
  RESOLUTION_OPTIONS,
  type AnalyseResponse,
  type HelperStatus,
  type PairResponse,
  type QualityMode,
  type ResolutionHeight,
  type VideoFormat,
} from "@screenvault/contracts";

const HELPER_URL = (
  process.env.NEXT_PUBLIC_HELPER_URL ?? "http://127.0.0.1:8765"
).replace(/\/$/, "");
const TOKEN_KEY = "screenvault-helper-token";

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

type HelperConnection = "checking" | "offline" | "online";

function formatDuration(seconds: number | null | undefined) {
  if (!seconds && seconds !== 0) return "Duration unknown";
  const total = Math.round(seconds);
  const hours = Math.floor(total / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  const secs = total % 60;
  return hours > 0
    ? `${hours}:${String(minutes).padStart(2, "0")}:${String(secs).padStart(2, "0")}`
    : `${minutes}:${String(secs).padStart(2, "0")}`;
}

function formatSize(bytes: number | null | undefined) {
  if (!bytes) return "Size unknown";
  const units = ["B", "KB", "MB", "GB"];
  let value = bytes;
  let unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  return `${value >= 100 ? value.toFixed(0) : value.toFixed(1)} ${units[unit]}`;
}

async function readError(response: Response) {
  try {
    const payload = (await response.json()) as { detail?: string };
    return payload.detail ?? `Helper returned ${response.status}.`;
  } catch {
    return `Helper returned ${response.status}.`;
  }
}

export function DownloaderShell() {
  const [url, setUrl] = useState("");
  const [resolution, setResolution] = useState<ResolutionHeight>(1080);
  const [mode, setMode] = useState<QualityMode>("tv-mp4");
  const [subtitles, setSubtitles] = useState(false);
  const [thumbnail, setThumbnail] = useState(false);
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");
  const [connection, setConnection] = useState<HelperConnection>("checking");
  const [helperStatus, setHelperStatus] = useState<HelperStatus | null>(null);
  const storedToken = useSyncExternalStore(
    (onStoreChange) => {
      window.addEventListener("storage", onStoreChange);
      return () => window.removeEventListener("storage", onStoreChange);
    },
    () => window.localStorage.getItem(TOKEN_KEY) ?? "",
    () => "",
  );
  const [tokenOverride, setTokenOverride] = useState<string | null>(null);
  const token = tokenOverride ?? storedToken;
  const [pairingCode, setPairingCode] = useState("");
  const [pairingBusy, setPairingBusy] = useState(false);
  const [analysing, setAnalysing] = useState(false);
  const [result, setResult] = useState<AnalyseResponse | null>(null);
  const [selectedFormatId, setSelectedFormatId] = useState("");

  const selectedResolution = useMemo(
    () => RESOLUTION_OPTIONS.find((option) => option.height === resolution),
    [resolution],
  );

  const checkHelper = useCallback(async () => {
    setConnection("checking");
    try {
      const response = await fetch(`${HELPER_URL}/health`, {
        signal: AbortSignal.timeout(4000),
      });
      if (!response.ok) throw new Error("Helper health check failed");
      setHelperStatus((await response.json()) as HelperStatus);
      setConnection("online");
    } catch {
      setHelperStatus(null);
      setConnection("offline");
    }
  }, []);

  useEffect(() => {
    let cancelled = false;
    fetch(`${HELPER_URL}/health`, { signal: AbortSignal.timeout(4000) })
      .then(async (response) => {
        if (!response.ok) throw new Error("Helper health check failed");
        return (await response.json()) as HelperStatus;
      })
      .then((status) => {
        if (cancelled) return;
        setHelperStatus(status);
        setConnection("online");
      })
      .catch(() => {
        if (cancelled) return;
        setHelperStatus(null);
        setConnection("offline");
      });
    return () => {
      cancelled = true;
    };
  }, []);

  const visibleFormats = useMemo<VideoFormat[]>(() => {
    if (!result || result.kind !== "video") return [];
    if (mode === "audio-only") {
      return result.formats.filter((format) => format.has_audio && !format.has_video);
    }
    const withinResolution = result.formats.filter(
      (format) => format.has_video && (format.height ?? 0) <= resolution,
    );
    return mode === "tv-mp4"
      ? withinResolution.filter((format) => format.tv_compatible)
      : withinResolution;
  }, [mode, resolution, result]);

  const effectiveSelectedFormatId = visibleFormats.some(
    (format) => format.format_id === selectedFormatId,
  )
    ? selectedFormatId
    : (visibleFormats[0]?.format_id ?? "");

  async function pair() {
    setError("");
    setNotice("");
    if (!/^\d{6}$/.test(pairingCode.trim())) {
      setError("Enter the 6-digit pairing code shown by the helper.");
      return;
    }
    setPairingBusy(true);
    try {
      const response = await fetch(`${HELPER_URL}/pair`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ code: pairingCode.trim() }),
      });
      if (!response.ok) throw new Error(await readError(response));
      const payload = (await response.json()) as PairResponse;
      window.localStorage.setItem(TOKEN_KEY, payload.token);
      setTokenOverride(payload.token);
      setPairingCode("");
      setNotice("Paired successfully. This browser can now analyse links through your other laptop.");
      await checkHelper();
    } catch (caught) {
      setError(
        caught instanceof TypeError
          ? "Could not reach the helper. Start ScreenVault Helper on your other laptop, keep its window open, then try again."
          : caught instanceof Error
            ? caught.message
            : "Pairing failed. Check the code and try again.",
      );
      void checkHelper();
    } finally {
      setPairingBusy(false);
    }
  }

  function unpair() {
    window.localStorage.removeItem(TOKEN_KEY);
    setTokenOverride("");
    setResult(null);
    setNotice("This browser has been unpaired. Restart the helper when you want a new pairing code.");
  }

  async function analyse() {
    setError("");
    setNotice("");
    if (!url.trim()) {
      setError("Paste a YouTube video or playlist link first.");
      return;
    }
    if (!token) {
      setError("Pair this browser with the helper on your other laptop before analysing a link.");
      return;
    }
    setAnalysing(true);
    try {
      const response = await fetch(`${HELPER_URL}/analyse`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ url: url.trim() }),
      });
      if (response.status === 401) {
        window.localStorage.removeItem(TOKEN_KEY);
        setTokenOverride("");
      }
      if (!response.ok) throw new Error(await readError(response));
      setResult((await response.json()) as AnalyseResponse);
      setNotice("Analysis complete. Choose a format below; downloading arrives in Step 5.");
    } catch (caught) {
      setResult(null);
      setError(
        caught instanceof TypeError
          ? "Could not reach the helper. Start ScreenVault Helper on your other laptop, keep its window open, then try again."
          : caught instanceof Error
            ? caught.message
            : "Analysis failed. Check the link and try again.",
      );
      void checkHelper();
    } finally {
      setAnalysing(false);
    }
  }

  const helperBadge =
    connection === "checking"
      ? { label: "Checking…", classes: "bg-slate-500/15 text-slate-300 ring-slate-400/30" }
      : connection === "offline"
        ? { label: "Helper offline", classes: "bg-red-500/15 text-red-300 ring-red-400/30" }
        : token
          ? { label: "Paired", classes: "bg-emerald-500/15 text-emerald-300 ring-emerald-400/30" }
          : { label: "Not paired", classes: "bg-amber-500/15 text-amber-300 ring-amber-400/30" };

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
              <span className="block text-xs font-semibold text-slate-400">Private downloader · v0.2.0</span>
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
            Pair with the private helper on your other laptop, paste a link, and see the real
            resolutions and formats before downloading in Step 5.
          </p>

          <div className="mt-9 rounded-[2rem] border border-white/10 bg-white/[.06] p-5 shadow-2xl backdrop-blur sm:p-7">
            <label htmlFor="video-url" className="text-sm font-black">YouTube link</label>
            <div className="mt-3 flex flex-col gap-3 sm:flex-row">
              <div className="relative flex-1">
                <Link2 className="pointer-events-none absolute left-4 top-1/2 size-5 -translate-y-1/2 text-slate-500" aria-hidden />
                <input
                  id="video-url"
                  type="url"
                  value={url}
                  onChange={(event) => setUrl(event.target.value)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter") void analyse();
                  }}
                  placeholder="Paste a YouTube video, Shorts or playlist link…"
                  className="w-full rounded-2xl border border-white/15 bg-black/50 py-4 pl-12 pr-4 text-white placeholder:text-slate-500 focus:border-orange-400 focus:outline-none"
                />
              </div>
              <button
                type="button"
                onClick={() => void analyse()}
                disabled={analysing}
                className="inline-flex items-center justify-center gap-2 rounded-2xl bg-orange-500 px-6 py-4 font-black text-orange-950 shadow-xl shadow-orange-500/20 transition hover:bg-orange-400 disabled:cursor-wait disabled:opacity-70"
              >
                {analysing ? <LoaderCircle className="size-5 animate-spin" aria-hidden /> : <Sparkles className="size-5" aria-hidden />}
                {analysing ? "Analysing…" : "Analyse link"}
              </button>
            </div>
            {error && (
              <p role="alert" className="mt-4 rounded-2xl bg-red-500/10 p-4 text-sm font-semibold leading-6 text-red-200 ring-1 ring-red-400/25">
                {error}
              </p>
            )}
            {notice && (
              <p role="status" className="mt-4 rounded-2xl bg-emerald-500/10 p-4 text-sm font-semibold leading-6 text-emerald-200 ring-1 ring-emerald-400/20">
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

          {result?.kind === "video" && (
            <section aria-labelledby="analysis-heading" className="mt-6 rounded-[2rem] border border-white/10 bg-white/[.06] p-5 backdrop-blur sm:p-7">
              <div className="flex flex-col gap-5 sm:flex-row">
                {result.thumbnail && (
                  // The thumbnail host varies by video; a plain image avoids remote-image config.
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={result.thumbnail} alt="" className="aspect-video w-full rounded-3xl object-cover sm:w-64" />
                )}
                <div>
                  <p className="text-xs font-black uppercase tracking-widest text-orange-300">Analysis result</p>
                  <h2 id="analysis-heading" className="mt-2 text-2xl font-black leading-tight">{result.title}</h2>
                  <p className="mt-3 text-sm font-semibold text-slate-400">
                    {result.channel ?? "Unknown channel"} · {formatDuration(result.duration)}
                    {result.view_count ? ` · ${result.view_count.toLocaleString()} views` : ""}
                  </p>
                  <p className="mt-3 text-sm leading-6 text-slate-400">
                    Subtitles: {result.subtitles.length ? result.subtitles.join(", ") : "none listed"}
                    {result.automatic_captions.length ? ` · Auto-captions: ${result.automatic_captions.slice(0, 8).join(", ")}` : ""}
                  </p>
                </div>
              </div>

              <h3 className="mt-7 text-sm font-black">
                {mode === "tv-mp4"
                  ? `TV-compatible formats up to ${selectedResolution?.label}`
                  : mode === "audio-only"
                    ? "Audio formats"
                    : `Video formats up to ${selectedResolution?.label}`}
              </h3>
              {mode === "tv-mp4" && (
                <p className="mt-2 text-sm leading-6 text-slate-400">
                  Only MP4 formats using H.264 video and AAC audio (or video that can merge with AAC) are shown,
                  because those are safest for TVs, LCDs and older Dell screens.
                </p>
              )}
              {visibleFormats.length === 0 ? (
                <p className="mt-4 rounded-2xl bg-amber-500/10 p-4 text-sm font-semibold text-amber-200 ring-1 ring-amber-400/20">
                  No matching format is available for this mode and resolution. Try a higher maximum resolution or Maximum quality.
                </p>
              ) : (
                <div className="mt-4 space-y-3" role="listbox" aria-label="Available formats">
                  {visibleFormats.map((format) => {
                    const selected = effectiveSelectedFormatId === format.format_id;
                    return (
                      <button
                        key={format.format_id}
                        type="button"
                        role="option"
                        aria-selected={selected}
                        onClick={() => setSelectedFormatId(format.format_id)}
                        className={`w-full rounded-3xl border p-4 text-left transition ${selected ? "border-orange-400 bg-orange-500/15 ring-1 ring-orange-400/40" : "border-white/10 bg-black/30 hover:bg-white/10"}`}
                      >
                        <span className="flex flex-wrap items-center gap-x-3 gap-y-2">
                          <span className="text-lg font-black">
                            {format.has_video ? `${format.height ?? "?"}p${format.fps ? ` · ${Math.round(format.fps)} fps` : ""}` : "Audio"}
                          </span>
                          <span className="rounded-full bg-white/10 px-2.5 py-1 text-xs font-black uppercase">{format.ext ?? "unknown"}</span>
                          {format.tv_compatible && <span className="rounded-full bg-emerald-500/15 px-2.5 py-1 text-xs font-black text-emerald-300">TV-compatible</span>}
                          {selected && <Check className="ml-auto size-5 text-orange-300" aria-hidden />}
                        </span>
                        <span className="mt-2 block text-sm leading-6 text-slate-400">
                          Video: {format.vcodec ?? "none"} · Audio: {format.acodec ?? "separate merge"} ·{" "}
                          {formatSize(format.filesize ?? format.filesize_approx)}
                          {format.filesize_approx && !format.filesize ? " approx." : ""} · Format {format.format_id}
                        </span>
                      </button>
                    );
                  })}
                </div>
              )}

              <button
                type="button"
                disabled
                className="mt-6 inline-flex w-full items-center justify-center gap-2 rounded-2xl bg-white/10 px-6 py-4 font-black text-slate-400"
                aria-describedby="download-step-note"
              >
                <Download className="size-5" aria-hidden /> Download selected format
              </button>
              <p id="download-step-note" className="mt-3 text-center text-sm font-semibold text-slate-500">
                Downloading and the queue arrive in Step 5.
              </p>
            </section>
          )}

          {result?.kind === "playlist" && (
            <section aria-labelledby="playlist-heading" className="mt-6 rounded-[2rem] border border-white/10 bg-white/[.06] p-5 backdrop-blur sm:p-7">
              <p className="text-xs font-black uppercase tracking-widest text-orange-300">Playlist analysis</p>
              <h2 id="playlist-heading" className="mt-2 text-2xl font-black">{result.title}</h2>
              <p className="mt-2 text-sm font-semibold text-slate-400">
                {result.entry_count} videos{result.channel ? ` · ${result.channel}` : ""}
                {result.entries_truncated ? ` · showing first ${result.entries.length}` : ""}
              </p>
              <ol className="mt-5 space-y-3">
                {result.entries.map((entry, index) => (
                  <li key={`${entry.id ?? entry.title}-${index}`} className="flex items-center gap-4 rounded-2xl bg-black/30 p-4">
                    <span className="grid size-9 shrink-0 place-items-center rounded-full bg-white/10 text-sm font-black">{index + 1}</span>
                    <span className="min-w-0">
                      <span className="block truncate font-bold">{entry.title}</span>
                      <span className="block text-sm text-slate-500">{formatDuration(entry.duration)}</span>
                    </span>
                  </li>
                ))}
              </ol>
              <p className="mt-5 text-sm font-semibold text-slate-500">
                Playlist selection and downloading arrive in later steps.
              </p>
            </section>
          )}
        </section>

        <aside className="space-y-5 lg:pt-24">
          <section aria-labelledby="helper-heading" className="rounded-[2rem] border border-white/10 bg-white/[.06] p-6 backdrop-blur">
            <div className="flex items-start justify-between gap-4">
              <div>
                <p className="text-xs font-black uppercase tracking-widest text-orange-300">Other-laptop helper</p>
                <h2 id="helper-heading" className="mt-2 text-2xl font-black">
                  {connection === "offline"
                    ? "Start the helper"
                    : token
                      ? "Paired and ready"
                      : "Pair this browser"}
                </h2>
              </div>
              <span className={`rounded-full px-3 py-1 text-xs font-black ring-1 ${helperBadge.classes}`}>{helperBadge.label}</span>
            </div>

            {connection === "offline" && (
              <div className="mt-4 rounded-2xl bg-red-500/10 p-4 text-sm leading-6 text-red-100 ring-1 ring-red-400/20">
                <p className="font-bold">The helper could not be reached at {HELPER_URL}.</p>
                <p className="mt-2 text-red-200/80">
                  On your other laptop, start ScreenVault Helper, keep its window open, and note the
                  6-digit pairing code it prints.
                </p>
              </div>
            )}

            {connection === "online" && helperStatus && (
              <p className="mt-4 text-sm leading-6 text-slate-400">
                Helper v{helperStatus.version} is running locally
                {helperStatus.paired ? " and has a paired browser." : " and is waiting for pairing."}
              </p>
            )}

            {!token ? (
              <div className="mt-5">
                <label htmlFor="pairing-code" className="text-sm font-black">6-digit pairing code</label>
                <div className="mt-2 flex gap-3">
                  <input
                    id="pairing-code"
                    inputMode="numeric"
                    autoComplete="one-time-code"
                    maxLength={6}
                    value={pairingCode}
                    onChange={(event) => setPairingCode(event.target.value.replace(/\D/g, ""))}
                    onKeyDown={(event) => {
                      if (event.key === "Enter") void pair();
                    }}
                    placeholder="123456"
                    className="min-w-0 flex-1 rounded-2xl border border-white/15 bg-black/50 px-4 py-3 text-center text-lg font-black tracking-[.35em] placeholder:text-slate-600 focus:border-orange-400 focus:outline-none"
                  />
                  <button
                    type="button"
                    onClick={() => void pair()}
                    disabled={pairingBusy || connection !== "online"}
                    className="inline-flex items-center gap-2 rounded-2xl bg-orange-500 px-5 py-3 font-black text-orange-950 transition hover:bg-orange-400 disabled:cursor-not-allowed disabled:opacity-50"
                  >
                    {pairingBusy ? <LoaderCircle className="size-5 animate-spin" aria-hidden /> : <KeyRound className="size-5" aria-hidden />}
                    Pair
                  </button>
                </div>
                <p className="mt-3 text-sm leading-6 text-slate-500">
                  The code expires after 10 minutes. Restart the helper if it expires or too many
                  incorrect codes are entered.
                </p>
              </div>
            ) : (
              <button
                type="button"
                onClick={unpair}
                className="mt-5 inline-flex items-center gap-2 rounded-full border border-white/15 px-4 py-2.5 text-sm font-black hover:bg-white/10"
              >
                <Unplug className="size-4" aria-hidden /> Unpair this browser
              </button>
            )}

            <button
              type="button"
              onClick={() => void checkHelper()}
              className="mt-4 inline-flex items-center gap-2 rounded-full border border-white/15 px-4 py-2.5 text-sm font-black hover:bg-white/10"
            >
              <RefreshCw className={`size-4 ${connection === "checking" ? "animate-spin" : ""}`} aria-hidden />
              Check helper again
            </button>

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
              Pairing uses a short-lived code. The helper stores only a hash of the browser token,
              and files will stay on the laptop where the helper is installed.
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
