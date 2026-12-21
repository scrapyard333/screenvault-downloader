"use client";

import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
} from "react";
import {
  Captions,
  Check,
  CircleHelp,
  Clapperboard,
  ClipboardPaste,
  Download,
  FileAudio,
  HardDrive,
  History,
  ImageDown,
  Link2,
  ListVideo,
  LoaderCircle,
  LockKeyhole,
  MonitorPlay,
  Search,
  Settings as SettingsIcon,
  ShieldCheck,
  Sparkles,
  Trash2,
  Tv,
} from "lucide-react";
import {
  RESOLUTION_OPTIONS,
  SCREENVAULT_VERSION,
  type AnalyseResponse,
  type BatchDownloadError,
  type CreateDownloadRequest,
  type DownloadAction,
  type DownloadJob,
  type HelperStatus,
  type QualityMode,
  type ResolutionHeight,
  type Settings,
  type UpdateStatus,
  type VideoFormat,
} from "@screenvault/contracts";
import {
  HelperError,
  THEME_KEY,
  TOKEN_KEY,
  friendlyError,
  helperApi,
} from "@/lib/helper";
import { formatBytes, formatDuration } from "@/lib/format";
import { JobCard } from "@/components/job-card";
import { PairingCard, connectionBadge, type HelperConnection } from "@/components/pairing-card";
import { SettingsView, type ThemePreference } from "@/components/settings-view";
import { HelpView } from "@/components/help-view";

type View = "download" | "queue" | "history" | "settings" | "help";

const TABS: Array<{ id: View; label: string; icon: typeof Download }> = [
  { id: "download", label: "Download", icon: Download },
  { id: "queue", label: "Queue", icon: ListVideo },
  { id: "history", label: "History", icon: History },
  { id: "settings", label: "Settings", icon: SettingsIcon },
  { id: "help", label: "Help", icon: CircleHelp },
];

const MODES: Array<{
  value: QualityMode;
  title: string;
  detail: string;
  icon: typeof Tv;
  badge?: string;
}> = [
  {
    value: "tv-mp4",
    title: "TV-compatible MP4",
    detail: "Best picture that TVs, LCDs and older Dell screens can play, with sound included.",
    icon: Tv,
    badge: "Recommended",
  },
  {
    value: "maximum",
    title: "Maximum quality",
    detail: "Highest quality available, even if the file only plays well on a computer.",
    icon: Sparkles,
  },
  {
    value: "audio-only",
    title: "Audio only",
    detail: "Just the sound, as a small audio file. No picture.",
    icon: FileAudio,
  },
];

const ACTIVE_STATES = new Set(["queued", "downloading", "merging"]);
const HISTORY_STATES = new Set(["complete", "failed", "cancelled"]);

interface DuplicatePrompt {
  message: string;
  existingJobId: string | null;
  request: CreateDownloadRequest;
}

function isResolution(value: number | null | undefined): value is ResolutionHeight {
  return RESOLUTION_OPTIONS.some((option) => option.height === value);
}

export function DownloaderShell() {
  const [view, setView] = useState<View>("download");
  const [notice, setNotice] = useState("");
  const [error, setError] = useState("");

  /* Helper connection + pairing */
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

  /* Download form */
  const [url, setUrl] = useState("");
  const [batchText, setBatchText] = useState("");
  const [resolution, setResolution] = useState<ResolutionHeight>(1080);
  const [mode, setMode] = useState<QualityMode>("tv-mp4");
  const [subtitles, setSubtitles] = useState(false);
  const [thumbnail, setThumbnail] = useState(false);
  const [rights, setRights] = useState(false);
  const [analysing, setAnalysing] = useState(false);
  const [result, setResult] = useState<AnalyseResponse | null>(null);
  const [selectedFormatId, setSelectedFormatId] = useState("");
  const [playlistSelected, setPlaylistSelected] = useState<ReadonlySet<string>>(new Set());
  const [submitting, setSubmitting] = useState(false);
  const [duplicate, setDuplicate] = useState<DuplicatePrompt | null>(null);
  const [batchErrors, setBatchErrors] = useState<BatchDownloadError[]>([]);

  /* Jobs */
  const [jobs, setJobs] = useState<DownloadJob[]>([]);
  const [jobsLoaded, setJobsLoaded] = useState(false);
  const [busyJobs, setBusyJobs] = useState<ReadonlySet<string>>(new Set());
  const [clearingCompleted, setClearingCompleted] = useState(false);
  const [historySearch, setHistorySearch] = useState("");
  const [historyFilter, setHistoryFilter] = useState<"all" | "complete" | "failed" | "cancelled">(
    "all",
  );

  /* Settings + updates + theme */
  const [settings, setSettings] = useState<Settings | null>(null);
  const [settingsLoading, setSettingsLoading] = useState(false);
  const [savingSettings, setSavingSettings] = useState(false);
  const [pickingFolder, setPickingFolder] = useState(false);
  const [updates, setUpdates] = useState<UpdateStatus | null>(null);
  const [checkingUpdates, setCheckingUpdates] = useState(false);
  const storedTheme = useSyncExternalStore(
    (onStoreChange) => {
      window.addEventListener("storage", onStoreChange);
      return () => window.removeEventListener("storage", onStoreChange);
    },
    () => {
      const saved = window.localStorage.getItem(THEME_KEY);
      return saved === "light" || saved === "dark" ? saved : "system";
    },
    () => "system" as ThemePreference,
  );
  const [themeOverride, setThemeOverride] = useState<ThemePreference | null>(null);
  const theme = themeOverride ?? storedTheme;
  const settingsAppliedFor = useRef<string>("");

  const say = useCallback((message: string) => {
    setError("");
    setNotice(message);
  }, []);
  const fail = useCallback((message: string) => {
    setNotice("");
    setError(message);
  }, []);

  /* ------------------------------ Theme ------------------------------ */
  const changeTheme = useCallback((next: ThemePreference) => {
    setThemeOverride(next);
    document.documentElement.dataset.theme = next;
    try {
      window.localStorage.setItem(THEME_KEY, next);
    } catch {
      // Private browsing may block storage; the theme still applies now.
    }
  }, []);

  /* --------------------------- Helper health -------------------------- */
  const checkHelper = useCallback(async () => {
    setConnection("checking");
    try {
      setHelperStatus(await helperApi.health());
      setConnection("online");
    } catch {
      setHelperStatus(null);
      setConnection("offline");
    }
  }, []);

  useEffect(() => {
    let cancelled = false;
    helperApi
      .health()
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

  const handleAuthExpired = useCallback(() => {
    window.localStorage.removeItem(TOKEN_KEY);
    setTokenOverride("");
    setJobs([]);
    setJobsLoaded(false);
    setSettings(null);
    settingsAppliedFor.current = "";
    fail(
      "This browser is no longer paired with the helper. Restart the helper if needed, then enter the new 6-digit code.",
    );
    void checkHelper();
  }, [checkHelper, fail]);

  /* ------------------------------- Jobs ------------------------------- */
  const refreshJobs = useCallback(
    async (silent = true) => {
      if (!token) return;
      try {
        const payload = await helperApi.listDownloads(token);
        setJobs(payload.jobs ?? []);
        setJobsLoaded(true);
      } catch (caught) {
        if (caught instanceof HelperError && caught.status === 401) {
          handleAuthExpired();
        } else if (!silent) {
          fail(friendlyError(caught, "Could not load your downloads from the helper."));
        }
      }
    },
    [token, handleAuthExpired, fail],
  );

  // Live queue: poll while paired, pause while the tab is hidden.
  useEffect(() => {
    if (!token) return;
    const initial = window.setTimeout(() => void refreshJobs(), 0);
    const timer = window.setInterval(() => {
      if (!document.hidden) void refreshJobs();
    }, 1800);
    const onVisible = () => {
      if (!document.hidden) void refreshJobs();
    };
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      window.clearTimeout(initial);
      window.clearInterval(timer);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, [token, refreshJobs]);

  /* ----------------------------- Settings ----------------------------- */
  const applySettingsToForm = useCallback((next: Settings) => {
    if (isResolution(next.default_max_height)) setResolution(next.default_max_height);
    setMode(next.quality_mode);
    setSubtitles(next.include_subtitles);
    setThumbnail(next.include_thumbnail);
  }, []);

  useEffect(() => {
    if (!token || settingsAppliedFor.current === token) return;
    settingsAppliedFor.current = token;
    setSettingsLoading(true);
    helperApi
      .getSettings(token)
      .then((loaded) => {
        setSettings(loaded);
        applySettingsToForm(loaded);
      })
      .catch((caught) => {
        if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
        // Otherwise stay quiet here; Settings explains and offers a recheck.
      })
      .finally(() => setSettingsLoading(false));
  }, [token, applySettingsToForm, handleAuthExpired]);

  /* ------------------------------ Pairing ----------------------------- */
  async function pair() {
    if (!/^\d{6}$/.test(pairingCode.trim())) {
      fail("Enter the 6-digit pairing code shown in the helper window.");
      return;
    }
    setPairingBusy(true);
    try {
      const payload = await helperApi.pair(pairingCode.trim());
      window.localStorage.setItem(TOKEN_KEY, payload.token);
      setTokenOverride(payload.token);
      setPairingCode("");
      say("Paired successfully. Now paste a video link in Step 2.");
      await checkHelper();
    } catch (caught) {
      fail(friendlyError(caught, "Pairing failed. Check the code and try again."));
      void checkHelper();
    } finally {
      setPairingBusy(false);
    }
  }

  function unpair() {
    window.localStorage.removeItem(TOKEN_KEY);
    setTokenOverride("");
    setJobs([]);
    setJobsLoaded(false);
    setSettings(null);
    settingsAppliedFor.current = "";
    setResult(null);
    setDuplicate(null);
    say("This browser has been unpaired. Restart the helper when you want a new pairing code.");
    void checkHelper();
  }

  /* ------------------------------ Analyse ----------------------------- */
  async function analyse() {
    if (!url.trim()) {
      fail("Paste a YouTube video or playlist link first (Step 2).");
      return;
    }
    if (!token) {
      fail("Pair this browser with the helper first (Step 1), then check the link.");
      return;
    }
    setAnalysing(true);
    setDuplicate(null);
    setBatchErrors([]);
    try {
      const payload = await helperApi.analyse(token, url.trim());
      setResult(payload);
      setSelectedFormatId("");
      if (payload.kind === "playlist") {
        setPlaylistSelected(
          new Set(payload.entries.map((entry) => entry.url).filter((u): u is string => !!u)),
        );
        say(
          `Playlist found with ${payload.entry_count} videos. Tick the ones you want, choose quality in Step 3, then add them to the queue.`,
        );
      } else {
        say("Video found. Choose your quality in Step 3, tick the permission box, then download.");
      }
    } catch (caught) {
      setResult(null);
      if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
      else fail(friendlyError(caught, "Could not check that link. Please try again."));
      void checkHelper();
    } finally {
      setAnalysing(false);
    }
  }

  const visibleFormats = useMemo<VideoFormat[]>(() => {
    if (!result || result.kind !== "video") return [];
    const filtered =
      mode === "audio-only"
        ? result.formats.filter((format) => format.has_audio && !format.has_video)
        : result.formats.filter(
            (format) =>
              format.has_video &&
              (format.height ?? 0) <= resolution &&
              (mode !== "tv-mp4" || format.tv_compatible),
          );
    return [...filtered].sort(
      (a, b) => (b.height ?? 0) - (a.height ?? 0) || (b.abr ?? 0) - (a.abr ?? 0),
    );
  }, [mode, resolution, result]);

  const effectiveFormatId = visibleFormats.some((f) => f.format_id === selectedFormatId)
    ? selectedFormatId
    : (visibleFormats[0]?.format_id ?? "");

  /* ----------------------------- Downloads ---------------------------- */
  function requireReady(): boolean {
    if (!token) {
      fail("Pair this browser with the helper first (Step 1).");
      return false;
    }
    if (!rights) {
      fail(
        "Please tick the box confirming this is your own video, or you have permission to download it for personal use.",
      );
      return false;
    }
    return true;
  }

  async function submitDownload(request: CreateDownloadRequest) {
    if (!token) return;
    setSubmitting(true);
    try {
      const job = await helperApi.createDownload(token, request);
      setDuplicate(null);
      setJobs((current) => [job, ...current.filter((item) => item.id !== job.id)]);
      say(`Added to your queue: ${job.title ?? "your video"}. Watch its progress here.`);
      setView("queue");
      void refreshJobs();
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 409) {
        setDuplicate({
          message: caught.message,
          existingJobId: caught.existingJobId,
          request,
        });
        setNotice("");
        setError("");
      } else if (caught instanceof HelperError && caught.status === 401) {
        handleAuthExpired();
      } else {
        fail(friendlyError(caught, "The download could not be started. Please try again."));
      }
    } finally {
      setSubmitting(false);
    }
  }

  function downloadSelected() {
    if (!result || result.kind !== "video" || !requireReady()) return;
    if (!effectiveFormatId) {
      fail("No format matches this quality choice. Try a higher resolution or Maximum quality.");
      return;
    }
    void submitDownload({
      url: result.webpage_url || url.trim(),
      format_id: effectiveFormatId,
      max_height: resolution,
      quality_mode: mode,
      include_subtitles: subtitles,
      include_thumbnail: thumbnail,
      rights_confirmed: true,
      force: false,
    });
  }

  async function submitBatch(urls: string[], label: string) {
    if (!token || !requireReady()) return;
    if (urls.length === 0) {
      fail("Add at least one link first.");
      return;
    }
    setSubmitting(true);
    setBatchErrors([]);
    try {
      const payload = await helperApi.createBatch(token, {
        urls,
        format_id: null,
        max_height: resolution,
        quality_mode: mode,
        include_subtitles: subtitles,
        include_thumbnail: thumbnail,
        rights_confirmed: true,
        force: false,
      });
      setBatchErrors(payload.errors ?? []);
      await refreshJobs();
      if (payload.jobs.length > 0) {
        say(
          `Added ${payload.jobs.length} ${label} to your queue${
            payload.errors.length
              ? `. ${payload.errors.length} link(s) could not be added — see the list on the Download tab.`
              : "."
          }`,
        );
        setView("queue");
      } else {
        fail("None of those links could be added. See the reasons listed below.");
        setView("download");
      }
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
      else fail(friendlyError(caught, "Those links could not be added. Please try again."));
    } finally {
      setSubmitting(false);
    }
  }

  function addBatchLinks() {
    const urls = batchText
      .split("\n")
      .map((line) => line.trim())
      .filter(Boolean);
    if (urls.length === 0) {
      fail("Paste one link per line in the box first.");
      return;
    }
    void submitBatch(urls, urls.length === 1 ? "video" : "videos");
  }

  function addPlaylistSelected() {
    void submitBatch([...playlistSelected], "playlist videos");
  }

  async function pasteFromClipboard(target: "single" | "batch") {
    try {
      if (!navigator.clipboard?.readText) throw new Error("unsupported");
      const text = (await navigator.clipboard.readText()).trim();
      if (!text) {
        fail("Your clipboard is empty. Copy a video link first, then press Paste.");
        return;
      }
      if (target === "single") {
        setUrl(text.split("\n")[0].trim());
        say("Link pasted. Press “Check link” to see the video and its quality options.");
      } else {
        setBatchText((current) => (current.trim() ? `${current.trim()}\n${text}` : text));
        say("Links pasted into the box, one per line.");
      }
    } catch {
      fail(
        "This browser would not let ScreenVault read the clipboard. No problem — click in the box and press Ctrl+V (or long-press and choose Paste) instead.",
      );
    }
  }

  /* ----------------------------- Job actions -------------------------- */
  const setJobBusy = useCallback((id: string, busy: boolean) => {
    setBusyJobs((current) => {
      const next = new Set(current);
      if (busy) next.add(id);
      else next.delete(id);
      return next;
    });
  }, []);

  async function jobAction(job: DownloadJob, action: DownloadAction) {
    if (!token) return;
    setJobBusy(job.id, true);
    try {
      const updated = await helperApi.downloadAction(token, job.id, action);
      if (updated && typeof updated === "object" && "id" in updated && "state" in updated) {
        setJobs((current) => current.map((item) => (item.id === job.id ? updated : item)));
      }
      const messages: Record<DownloadAction, string> = {
        pause: "Download paused. Resume it any time from the Queue.",
        resume: "Download resumed.",
        cancel: "Download cancelled.",
        retry: "Trying that download again.",
        "open-file": "Opening the file on your other laptop…",
        "open-folder": "Opening the folder on your other laptop…",
      };
      say(messages[action]);
      await refreshJobs();
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
      else fail(friendlyError(caught, "That action did not work. Please try again."));
    } finally {
      setJobBusy(job.id, false);
    }
  }

  async function removeJob(job: DownloadJob) {
    if (!token) return;
    setJobBusy(job.id, true);
    try {
      await helperApi.deleteDownload(token, job.id);
      setJobs((current) => current.filter((item) => item.id !== job.id));
      say("Removed from the list. Any file already saved stays in your folder.");
      await refreshJobs();
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
      else fail(friendlyError(caught, "That item could not be removed. Please try again."));
    } finally {
      setJobBusy(job.id, false);
    }
  }

  async function clearCompleted() {
    if (!token) return;
    const completed = jobs.filter((job) => job.state === "complete");
    if (completed.length === 0) return;
    setClearingCompleted(true);
    let removed = 0;
    try {
      for (const job of completed) {
        await helperApi.deleteDownload(token, job.id);
        removed += 1;
      }
      say(
        `Cleared ${removed} finished download${removed === 1 ? "" : "s"} from the list. The saved files are untouched.`,
      );
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
      else
        fail(
          `Cleared ${removed} of ${completed.length}. ${friendlyError(caught, "The rest could not be cleared.")}`,
        );
    } finally {
      setClearingCompleted(false);
      void refreshJobs();
    }
  }

  function redownload(job: DownloadJob) {
    if (!token) {
      fail("Pair this browser with the helper first (Step 1 on the Download tab).");
      return;
    }
    // The user already confirmed permission when this was first added;
    // force=true because downloading again is exactly what they asked for.
    void submitDownload({
      url: job.url,
      format_id: job.format_id,
      max_height: isResolution(job.max_height) ? job.max_height : resolution,
      quality_mode: job.quality_mode,
      include_subtitles: job.include_subtitles,
      include_thumbnail: job.include_thumbnail,
      rights_confirmed: true,
      force: true,
    });
  }

  /* ------------------------- Settings actions ------------------------- */
  async function saveSettings() {
    if (!token || !settings) return;
    setSavingSettings(true);
    try {
      const saved = await helperApi.saveSettings(token, settings);
      setSettings(saved);
      applySettingsToForm(saved);
      say("Settings saved in the helper, and applied to the Download tab.");
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 401) handleAuthExpired();
      else fail(friendlyError(caught, "Settings could not be saved. Please try again."));
    } finally {
      setSavingSettings(false);
    }
  }

  async function pickFolder() {
    if (!token) return;
    setPickingFolder(true);
    try {
      const picked = await helperApi.pickFolder(token);
      setSettings((current) =>
        current ? { ...current, download_dir: picked.download_dir } : current,
      );
      say(`Folder chosen: ${picked.download_dir}. Press “Save settings” to keep it.`);
    } catch (caught) {
      if (caught instanceof HelperError && caught.status === 501) {
        fail(
          "The folder picker is not available on this helper yet. Type or paste the folder path in the box instead, then press “Save settings”.",
        );
      } else if (caught instanceof HelperError && caught.status === 401) {
        handleAuthExpired();
      } else {
        fail(friendlyError(caught, "The folder picker could not be opened."));
      }
    } finally {
      setPickingFolder(false);
    }
  }

  async function checkUpdates() {
    setCheckingUpdates(true);
    try {
      setUpdates(await helperApi.checkUpdates(token));
    } catch (caught) {
      setUpdates(null);
      fail(
        friendlyError(
          caught,
          "Could not check for updates. Make sure the helper is running, then try again.",
        ),
      );
    } finally {
      setCheckingUpdates(false);
    }
  }

  /* ------------------------------ Derived ----------------------------- */
  const activeCount = jobs.filter((job) => ACTIVE_STATES.has(job.state)).length;
  const queueJobs = jobs.filter(
    (job) => ACTIVE_STATES.has(job.state) || job.state === "paused" || job.state === "failed",
  );
  const completedCount = jobs.filter((job) => job.state === "complete").length;
  const historyJobs = jobs.filter((job) => {
    if (!HISTORY_STATES.has(job.state)) return false;
    if (historyFilter !== "all" && job.state !== historyFilter) return false;
    const query = historySearch.trim().toLowerCase();
    if (!query) return true;
    return [job.title, job.output_filename, job.url]
      .filter(Boolean)
      .some((value) => value!.toLowerCase().includes(query));
  });
  const selectedResolution = RESOLUTION_OPTIONS.find((option) => option.height === resolution);
  const badge = connectionBadge(connection, Boolean(token));

  const steps = [
    { label: "Connect helper", done: Boolean(token) && connection === "online" },
    { label: "Paste link", done: Boolean(result) },
    {
      label: "Choose quality",
      done:
        (result?.kind === "video" && Boolean(effectiveFormatId)) ||
        (result?.kind === "playlist" && playlistSelected.size > 0),
    },
    { label: "Download", done: completedCount > 0 },
  ];
  const currentStep = steps.findIndex((step) => !step.done);

  function onTabKeyDown(event: React.KeyboardEvent, index: number) {
    if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
    event.preventDefault();
    const next =
      (index + (event.key === "ArrowRight" ? 1 : -1) + TABS.length) % TABS.length;
    setView(TABS[next].id);
    document.getElementById(`tab-${TABS[next].id}`)?.focus();
  }

  const rightsCheckbox = (id: string) => (
    <label
      htmlFor={id}
      className="sv-inset flex cursor-pointer items-start gap-3 p-4 text-sm font-semibold leading-6"
    >
      <input
        id={id}
        type="checkbox"
        checked={rights}
        onChange={(event) => setRights(event.target.checked)}
        className="sv-check mt-0.5"
      />
      <span>
        This is my own video, or I have permission to download it for my personal use.
      </span>
    </label>
  );

  const notPairedCard = (where: string) => (
    <div className="sv-card mx-auto max-w-xl p-6 text-center sm:p-8">
      <LockKeyhole className="mx-auto size-9" aria-hidden style={{ color: "var(--sv-accent)" }} />
      <h3 className="mt-4 text-xl font-black">Connect your helper to see {where}</h3>
      <p className="sv-muted mt-2 leading-7">
        Start ScreenVault Helper on your other laptop, then pair this browser with the 6-digit
        code it shows.
      </p>
      <button type="button" className="sv-btn-primary mt-5" onClick={() => setView("download")}>
        Go to Step 1: Connect
      </button>
    </div>
  );

  return (
    <div className="sv-shell">
      <header className="sv-header">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center gap-x-4 gap-y-3 px-5 py-3.5 sm:px-8">
          <div className="flex items-center gap-3">
            <span className="sv-logo">
              <Clapperboard className="size-6" aria-hidden />
            </span>
            <span>
              <span className="block text-lg font-black leading-tight tracking-tight">
                ScreenVault
              </span>
              <span className="sv-faint block text-xs font-semibold">
                Private downloader · v{SCREENVAULT_VERSION}
              </span>
            </span>
          </div>
          <span className={`${badge.className} ml-auto sm:ml-2`} role="status">
            {badge.label}
          </span>
          <nav
            className="order-3 flex w-full gap-1 overflow-x-auto pb-1 lg:order-none lg:ml-auto lg:w-auto lg:pb-0"
            role="tablist"
            aria-label="ScreenVault sections"
          >
            {TABS.map((tab, index) => (
              <button
                key={tab.id}
                id={`tab-${tab.id}`}
                type="button"
                role="tab"
                aria-selected={view === tab.id}
                aria-controls={`panel-${tab.id}`}
                tabIndex={view === tab.id ? 0 : -1}
                onClick={() => setView(tab.id)}
                onKeyDown={(event) => onTabKeyDown(event, index)}
                className="sv-tab"
              >
                <tab.icon className="size-4" aria-hidden />
                {tab.label}
                {tab.id === "queue" && activeCount > 0 && (
                  <span className="sv-tab-badge" aria-label={`${activeCount} active downloads`}>
                    {activeCount}
                  </span>
                )}
              </button>
            ))}
          </nav>
        </div>
      </header>

      <main className="mx-auto max-w-7xl px-5 py-8 sm:px-8 lg:py-12">
        {/* Global status announcements */}
        <div aria-live="polite" className="mx-auto max-w-3xl">
          {error && (
            <p role="alert" className="sv-alert sv-alert-danger mb-6 font-semibold">
              {error}
            </p>
          )}
          {notice && !error && (
            <p role="status" className="sv-alert sv-alert-success mb-6 font-semibold">
              {notice}
            </p>
          )}
        </div>

        {view === "download" && (
          <div id="panel-download" role="tabpanel" aria-labelledby="tab-download">
            <div className="max-w-3xl">
              <p className="sv-pill sv-pill-accent">
                <LockKeyhole className="size-3.5" aria-hidden /> Personal use only
              </p>
              <h1 className="mt-5 text-4xl font-black leading-[1.02] tracking-tight sm:text-6xl">
                Your video, in the quality your screen deserves.
              </h1>
              <p className="sv-muted mt-4 text-lg leading-8">
                Four easy steps: connect the helper on your other laptop, paste a link, choose
                the quality, and download. Files are saved on that laptop, ready for your TV.
              </p>
            </div>

            <ol className="mt-8 flex flex-wrap gap-x-6 gap-y-3" aria-label="Download steps">
              {steps.map((step, index) => (
                <li key={step.label} className="flex items-center gap-2.5">
                  <span
                    aria-hidden
                    className={`sv-step-dot ${step.done ? "sv-step-dot-done" : index === currentStep ? "sv-step-dot-current" : ""}`}
                  >
                    {step.done ? <Check className="size-4" /> : index + 1}
                  </span>
                  <span
                    className={`text-sm font-black ${index === currentStep || step.done ? "" : "sv-faint"}`}
                    aria-current={index === currentStep ? "step" : undefined}
                  >
                    {step.label}
                    {step.done && <span className="sr-only"> (done)</span>}
                  </span>
                </li>
              ))}
            </ol>

            <div className="mt-8 grid items-start gap-6 lg:grid-cols-[1.25fr_.75fr]">
              <div className="space-y-6">
                {/* Step 2 */}
                <section aria-labelledby="step2-heading" className="sv-card p-5 sm:p-7">
                  <p className="sv-eyebrow">Step 2 · Paste link</p>
                  <h2 id="step2-heading" className="mt-1.5 text-2xl font-black">
                    Paste a YouTube link
                  </h2>
                  <p className="sv-muted mt-2 leading-7">
                    A single video, a Short, or a whole playlist. Press “Check link” and
                    ScreenVault shows you exactly what can be downloaded.
                  </p>
                  <label htmlFor="video-url" className="mt-5 block text-sm font-black">
                    YouTube link
                  </label>
                  <div className="mt-2 flex flex-col gap-3 sm:flex-row">
                    <div className="relative flex-1">
                      <Link2
                        className="sv-faint pointer-events-none absolute left-4 top-1/2 size-5 -translate-y-1/2"
                        aria-hidden
                      />
                      <input
                        id="video-url"
                        type="url"
                        value={url}
                        onChange={(event) => setUrl(event.target.value)}
                        onKeyDown={(event) => {
                          if (event.key === "Enter") void analyse();
                        }}
                        placeholder="Paste a YouTube video, Shorts or playlist link…"
                        className="sv-input !py-3.5 !pl-12"
                      />
                    </div>
                    <button
                      type="button"
                      onClick={() => void pasteFromClipboard("single")}
                      className="sv-btn-ghost shrink-0 !rounded-2xl !px-5 !py-3.5"
                    >
                      <ClipboardPaste className="size-5" aria-hidden /> Paste
                    </button>
                    <button
                      type="button"
                      onClick={() => void analyse()}
                      disabled={analysing}
                      className="sv-btn-primary shrink-0 !py-3.5"
                    >
                      {analysing ? (
                        <LoaderCircle className="size-5 animate-spin" aria-hidden />
                      ) : (
                        <Sparkles className="size-5" aria-hidden />
                      )}
                      {analysing ? "Checking…" : "Check link"}
                    </button>
                  </div>

                  <details className="sv-details mt-6">
                    <summary>Add many links at once</summary>
                    <p className="sv-muted mt-2 text-sm leading-6">
                      Paste one link per line. They all use the quality chosen in Step 3 and join
                      the queue together — no need to check each one first.
                    </p>
                    <label htmlFor="batch-links" className="mt-4 block text-sm font-black">
                      Links, one per line
                    </label>
                    <textarea
                      id="batch-links"
                      value={batchText}
                      onChange={(event) => setBatchText(event.target.value)}
                      rows={5}
                      placeholder={"https://www.youtube.com/watch?v=…\nhttps://www.youtube.com/watch?v=…"}
                      className="sv-input mt-2 resize-y leading-7"
                    />
                    <div className="mt-4 space-y-4">
                      {rightsCheckbox("rights-batch")}
                      <div className="flex flex-wrap gap-3">
                        <button
                          type="button"
                          onClick={() => void pasteFromClipboard("batch")}
                          className="sv-btn-ghost !rounded-2xl"
                        >
                          <ClipboardPaste className="size-4" aria-hidden /> Paste links
                        </button>
                        <button
                          type="button"
                          onClick={addBatchLinks}
                          disabled={submitting}
                          className="sv-btn-primary"
                        >
                          {submitting ? (
                            <LoaderCircle className="size-5 animate-spin" aria-hidden />
                          ) : (
                            <ListVideo className="size-5" aria-hidden />
                          )}
                          Add all to queue
                        </button>
                      </div>
                    </div>
                  </details>

                  {batchErrors.length > 0 && (
                    <div className="sv-alert sv-alert-warning mt-5" role="alert">
                      <p className="font-bold">These links could not be added:</p>
                      <ul className="mt-2 space-y-1.5">
                        {batchErrors.map((item) => (
                          <li key={item.url} className="break-all">
                            <span className="font-semibold">{item.url}</span> — {item.error}
                          </li>
                        ))}
                      </ul>
                    </div>
                  )}
                </section>

                {/* Step 3 */}
                <section aria-labelledby="step3-heading" className="sv-card p-5 sm:p-7">
                  <p className="sv-eyebrow">Step 3 · Choose quality</p>
                  <h2 id="step3-heading" className="mt-1.5 text-2xl font-black">
                    How good should it look?
                  </h2>
                  <p className="sv-muted mt-2 leading-7">
                    For a TV, <strong>1080p + TV-compatible MP4</strong> is the sweet spot: Full
                    HD that plays almost anywhere. ScreenVault never goes above your choice, and
                    uses the best available at or below it.
                  </p>

                  <fieldset className="mt-6">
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
                            className="sv-option p-4"
                          >
                            <span className="flex items-center justify-between font-black">
                              {option.label}
                              {selected && <Check className="size-4" aria-hidden />}
                            </span>
                            <span className="sv-muted mt-1 block text-xs font-semibold">
                              {option.detail}
                              {option.height === 1080 ? " · Best for TV" : ""}
                              {option.height === 720 ? " · Smaller file" : ""}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  </fieldset>

                  <fieldset className="mt-7">
                    <legend className="text-sm font-black">Quality mode</legend>
                    <div className="mt-3 grid gap-3 md:grid-cols-3">
                      {MODES.map((item) => {
                        const selected = mode === item.value;
                        return (
                          <button
                            key={item.value}
                            type="button"
                            onClick={() => setMode(item.value)}
                            aria-pressed={selected}
                            className="sv-option sv-option-violet p-5"
                          >
                            <item.icon
                              className="size-6"
                              aria-hidden
                              style={{ color: "var(--sv-accent)" }}
                            />
                            <span className="mt-3.5 block font-black">{item.title}</span>
                            {item.badge && (
                              <span className="sv-pill sv-pill-success mt-2">{item.badge}</span>
                            )}
                            <span className="sv-muted mt-2 block text-sm leading-6">
                              {item.detail}
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  </fieldset>

                  <fieldset className="mt-7">
                    <legend className="text-sm font-black">Extras (optional)</legend>
                    <div className="mt-3 flex flex-wrap gap-3">
                      <button
                        type="button"
                        onClick={() => setSubtitles((value) => !value)}
                        aria-pressed={subtitles}
                        className="sv-chip"
                      >
                        <Captions className="size-4" aria-hidden /> Subtitles
                      </button>
                      <button
                        type="button"
                        onClick={() => setThumbnail((value) => !value)}
                        aria-pressed={thumbnail}
                        className="sv-chip"
                      >
                        <ImageDown className="size-4" aria-hidden /> Thumbnail picture
                      </button>
                    </div>
                  </fieldset>
                </section>

                {/* Step 4: video result */}
                {result?.kind === "video" && (
                  <section aria-labelledby="result-heading" className="sv-card p-5 sm:p-7">
                    <p className="sv-eyebrow">Step 4 · Download</p>
                    <div className="mt-3 flex flex-col gap-5 sm:flex-row">
                      {result.thumbnail && (
                        // Thumbnail hosts vary by video; plain img avoids remote config.
                        // eslint-disable-next-line @next/next/no-img-element
                        <img
                          src={result.thumbnail}
                          alt=""
                          className="aspect-video w-full rounded-3xl object-cover sm:w-64"
                        />
                      )}
                      <div className="min-w-0">
                        <h2 id="result-heading" className="text-2xl font-black leading-tight">
                          {result.title}
                        </h2>
                        <p className="sv-muted mt-2.5 text-sm font-semibold">
                          {result.channel ?? result.uploader ?? "Unknown channel"} ·{" "}
                          {formatDuration(result.duration)}
                          {result.view_count
                            ? ` · ${result.view_count.toLocaleString()} views`
                            : ""}
                        </p>
                        <p className="sv-muted mt-2 text-sm leading-6">
                          Subtitles:{" "}
                          {result.subtitles.length ? result.subtitles.join(", ") : "none listed"}
                          {result.automatic_captions.length
                            ? ` · Auto-captions available`
                            : ""}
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
                      <p className="sv-muted mt-1.5 text-sm leading-6">
                        Only MP4 formats your TV can play (H.264 picture with AAC sound) are
                        shown. The best one is already selected for you.
                      </p>
                    )}
                    {visibleFormats.length === 0 ? (
                      <p className="sv-alert sv-alert-warning mt-4 font-semibold">
                        No format matches this quality choice for this video. Try a higher
                        maximum resolution above, or “Maximum quality” mode.
                      </p>
                    ) : (
                      <div className="mt-4 space-y-3" role="listbox" aria-label="Available formats">
                        {visibleFormats.map((format) => {
                          const selected = effectiveFormatId === format.format_id;
                          return (
                            <button
                              key={format.format_id}
                              type="button"
                              role="option"
                              aria-selected={selected}
                              onClick={() => setSelectedFormatId(format.format_id)}
                              className="sv-option p-4"
                            >
                              <span className="flex flex-wrap items-center gap-x-3 gap-y-2">
                                <span className="text-lg font-black">
                                  {format.has_video
                                    ? `${format.height ?? "?"}p${format.fps ? ` · ${Math.round(format.fps)} fps` : ""}`
                                    : "Audio"}
                                </span>
                                <span className="sv-pill uppercase">
                                  {format.ext ?? "unknown"}
                                </span>
                                {format.tv_compatible && (
                                  <span className="sv-pill sv-pill-success">TV-compatible</span>
                                )}
                                {selected && (
                                  <span className="ml-auto inline-flex items-center gap-1.5 text-sm font-black">
                                    <Check className="size-5" aria-hidden /> Selected
                                  </span>
                                )}
                              </span>
                              <span className="sv-muted mt-1.5 block text-sm leading-6">
                                {formatBytes(format.filesize ?? format.filesize_approx)}
                                {format.filesize_approx && !format.filesize ? " approx." : ""}
                                {" · "}Picture: {format.vcodec ?? "none"} · Sound:{" "}
                                {format.acodec ?? "added when merging"}
                              </span>
                            </button>
                          );
                        })}
                      </div>
                    )}

                    <div className="mt-6 space-y-4">
                      {rightsCheckbox("rights-single")}
                      {duplicate && (
                        <div className="sv-alert sv-alert-warning" role="alert">
                          <p className="font-bold">You already have this video.</p>
                          <p className="mt-1">{duplicate.message}</p>
                          <div className="mt-3 flex flex-wrap gap-3">
                            <button
                              type="button"
                              disabled={submitting}
                              onClick={() =>
                                void submitDownload({ ...duplicate.request, force: true })
                              }
                              className="sv-btn-primary"
                            >
                              <Download className="size-4" aria-hidden /> Download again anyway
                            </button>
                            <button
                              type="button"
                              onClick={() => setView("queue")}
                              className="sv-btn-ghost !rounded-2xl"
                            >
                              See my downloads
                            </button>
                          </div>
                        </div>
                      )}
                      <button
                        type="button"
                        onClick={downloadSelected}
                        disabled={submitting || visibleFormats.length === 0}
                        className="sv-btn-primary w-full !py-4 !text-base"
                      >
                        {submitting ? (
                          <LoaderCircle className="size-5 animate-spin" aria-hidden />
                        ) : (
                          <Download className="size-5" aria-hidden />
                        )}
                        {submitting
                          ? "Adding to queue…"
                          : `Download ${mode === "audio-only" ? "audio" : `up to ${selectedResolution?.label}`}`}
                      </button>
                      <p className="sv-faint text-center text-sm font-semibold">
                        The file is saved by the helper on your other laptop
                        {settings?.download_dir ? ` in ${settings.download_dir}` : ""}.
                      </p>
                    </div>
                  </section>
                )}

                {/* Step 4: playlist result */}
                {result?.kind === "playlist" && (
                  <section aria-labelledby="playlist-heading" className="sv-card p-5 sm:p-7">
                    <p className="sv-eyebrow">Step 4 · Download playlist</p>
                    <h2 id="playlist-heading" className="mt-2 text-2xl font-black">
                      {result.title}
                    </h2>
                    <p className="sv-muted mt-2 text-sm font-semibold">
                      {result.entry_count} videos{result.channel ? ` · ${result.channel}` : ""}
                      {result.entries_truncated
                        ? ` · showing the first ${result.entries.length}`
                        : ""}
                      {" · "}all use the quality from Step 3 ({selectedResolution?.label},{" "}
                      {MODES.find((item) => item.value === mode)?.title}).
                    </p>

                    <div className="mt-5 flex flex-wrap items-center gap-3">
                      <button
                        type="button"
                        className="sv-btn-soft"
                        onClick={() =>
                          setPlaylistSelected(
                            new Set(
                              result.entries
                                .map((entry) => entry.url)
                                .filter((u): u is string => !!u),
                            ),
                          )
                        }
                      >
                        Select all
                      </button>
                      <button
                        type="button"
                        className="sv-btn-soft"
                        onClick={() => setPlaylistSelected(new Set())}
                      >
                        Select none
                      </button>
                      <span className="sv-muted text-sm font-bold" role="status">
                        {playlistSelected.size} of {result.entries.length} selected
                      </span>
                    </div>

                    <ul className="mt-4 space-y-2.5">
                      {result.entries.map((entry, index) => {
                        const entryUrl = entry.url;
                        const checked = entryUrl ? playlistSelected.has(entryUrl) : false;
                        const checkboxId = `playlist-entry-${index}`;
                        return (
                          <li key={`${entry.id ?? entry.title}-${index}`}>
                            <label
                              htmlFor={checkboxId}
                              className={`sv-inset flex items-center gap-3.5 p-3.5 ${entryUrl ? "cursor-pointer" : "opacity-60"}`}
                            >
                              <input
                                id={checkboxId}
                                type="checkbox"
                                className="sv-check"
                                disabled={!entryUrl}
                                checked={checked}
                                onChange={(event) => {
                                  if (!entryUrl) return;
                                  setPlaylistSelected((current) => {
                                    const next = new Set(current);
                                    if (event.target.checked) next.add(entryUrl);
                                    else next.delete(entryUrl);
                                    return next;
                                  });
                                }}
                              />
                              <span className="sv-faint w-7 shrink-0 text-center text-sm font-black">
                                {index + 1}
                              </span>
                              <span className="min-w-0">
                                <span className="block truncate font-bold">{entry.title}</span>
                                <span className="sv-faint block text-sm">
                                  {entryUrl ? formatDuration(entry.duration) : "Link unavailable"}
                                </span>
                              </span>
                            </label>
                          </li>
                        );
                      })}
                    </ul>

                    <div className="mt-6 space-y-4">
                      {rightsCheckbox("rights-playlist")}
                      <button
                        type="button"
                        onClick={addPlaylistSelected}
                        disabled={submitting || playlistSelected.size === 0}
                        className="sv-btn-primary w-full !py-4 !text-base"
                      >
                        {submitting ? (
                          <LoaderCircle className="size-5 animate-spin" aria-hidden />
                        ) : (
                          <ListVideo className="size-5" aria-hidden />
                        )}
                        Add {playlistSelected.size} selected to queue
                      </button>
                    </div>
                  </section>
                )}
              </div>

              {/* Aside: Step 1 + summary */}
              <aside className="space-y-5">
                <section aria-label="Connect the helper" className="sv-card p-6">
                  <PairingCard
                    idPrefix="download"
                    connection={connection}
                    helperStatus={helperStatus}
                    paired={Boolean(token)}
                    pairingCode={pairingCode}
                    pairingBusy={pairingBusy}
                    onCodeChange={setPairingCode}
                    onPair={() => void pair()}
                    onUnpair={unpair}
                    onRecheck={() => void checkHelper()}
                  />
                  <dl className="mt-6 space-y-2.5 text-sm">
                    <div className="sv-inset flex justify-between gap-4 p-3.5">
                      <dt className="sv-muted">Chosen quality</dt>
                      <dd className="font-black">{selectedResolution?.label}</dd>
                    </div>
                    <div className="sv-inset flex justify-between gap-4 p-3.5">
                      <dt className="sv-muted">Mode</dt>
                      <dd className="text-right font-black">
                        {MODES.find((item) => item.value === mode)?.title}
                      </dd>
                    </div>
                    <div className="sv-inset flex justify-between gap-4 p-3.5">
                      <dt className="sv-muted">Extras</dt>
                      <dd className="font-black">
                        {[subtitles && "Subtitles", thumbnail && "Thumbnail"]
                          .filter(Boolean)
                          .join(" + ") || "None"}
                      </dd>
                    </div>
                    <div className="sv-inset flex justify-between gap-4 p-3.5">
                      <dt className="sv-muted">Downloading now</dt>
                      <dd className="font-black">{activeCount}</dd>
                    </div>
                  </dl>
                </section>

                <section className="sv-card-flat p-6">
                  <ShieldCheck
                    className="size-7"
                    aria-hidden
                    style={{ color: "var(--sv-success-text)" }}
                  />
                  <h2 className="mt-3.5 text-xl font-black">Private by design</h2>
                  <p className="sv-muted mt-2 leading-7">
                    Pairing uses a short-lived code, the helper only listens on your own laptop,
                    and files stay there — nothing is uploaded anywhere.
                  </p>
                </section>

                <section className="grid grid-cols-3 gap-3 text-center" aria-label="Highlights">
                  {[
                    { icon: MonitorPlay, label: "TV-ready MP4" },
                    { icon: ListVideo, label: "Queue controls" },
                    { icon: HardDrive, label: "Local files" },
                  ].map((item) => (
                    <div key={item.label} className="sv-card-flat p-4">
                      <item.icon
                        className="mx-auto size-6"
                        aria-hidden
                        style={{ color: "var(--sv-accent)" }}
                      />
                      <p className="mt-2.5 text-xs font-black leading-5">{item.label}</p>
                    </div>
                  ))}
                </section>
              </aside>
            </div>
          </div>
        )}

        {view === "queue" && (
          <div id="panel-queue" role="tabpanel" aria-labelledby="tab-queue" className="mx-auto max-w-3xl">
            <div className="flex flex-wrap items-end justify-between gap-4">
              <div>
                <p className="sv-eyebrow">Queue</p>
                <h2 className="mt-2 text-3xl font-black tracking-tight sm:text-4xl">
                  Downloading &amp; waiting
                </h2>
                <p className="sv-muted mt-2.5 leading-7">
                  Progress updates by itself every couple of seconds. You can pause, resume or
                  cancel anything here.
                </p>
              </div>
              {completedCount > 0 && (
                <button
                  type="button"
                  onClick={() => void clearCompleted()}
                  disabled={clearingCompleted}
                  className="sv-btn-ghost"
                >
                  {clearingCompleted ? (
                    <LoaderCircle className="size-4 animate-spin" aria-hidden />
                  ) : (
                    <Trash2 className="size-4" aria-hidden />
                  )}
                  Clear {completedCount} finished
                </button>
              )}
            </div>

            <div className="mt-7 space-y-4">
              {!token ? (
                notPairedCard("your queue")
              ) : !jobsLoaded ? (
                <p className="sv-muted flex items-center gap-2 font-semibold" role="status">
                  <LoaderCircle className="size-5 animate-spin" aria-hidden /> Loading your
                  downloads from the helper…
                </p>
              ) : queueJobs.length === 0 ? (
                <div className="sv-card p-8 text-center">
                  <ListVideo
                    className="mx-auto size-10"
                    aria-hidden
                    style={{ color: "var(--sv-accent)" }}
                  />
                  <h3 className="mt-4 text-xl font-black">Nothing downloading right now</h3>
                  <p className="sv-muted mx-auto mt-2 max-w-md leading-7">
                    {completedCount > 0
                      ? "Everything finished. Your completed videos are in History, ready to open."
                      : "Paste a link on the Download tab and it will appear here with live progress."}
                  </p>
                  <div className="mt-5 flex flex-wrap justify-center gap-3">
                    <button
                      type="button"
                      className="sv-btn-primary"
                      onClick={() => setView("download")}
                    >
                      <Download className="size-4" aria-hidden /> Download a video
                    </button>
                    {completedCount > 0 && (
                      <button
                        type="button"
                        className="sv-btn-ghost !rounded-2xl !py-3"
                        onClick={() => setView("history")}
                      >
                        <History className="size-4" aria-hidden /> See History
                      </button>
                    )}
                  </div>
                </div>
              ) : (
                queueJobs.map((job) => (
                  <JobCard
                    key={job.id}
                    job={job}
                    busy={busyJobs.has(job.id)}
                    onAction={(item, action) => void jobAction(item, action)}
                    onRemove={(item) => void removeJob(item)}
                  />
                ))
              )}
            </div>
          </div>
        )}

        {view === "history" && (
          <div id="panel-history" role="tabpanel" aria-labelledby="tab-history" className="mx-auto max-w-3xl">
            <p className="sv-eyebrow">History</p>
            <h2 className="mt-2 text-3xl font-black tracking-tight sm:text-4xl">
              Finished, failed &amp; cancelled
            </h2>
            <p className="sv-muted mt-2.5 leading-7">
              Open a finished file on your other laptop, or download something again in the same
              quality.
            </p>

            {token && (
              <div className="mt-6 flex flex-col gap-3 sm:flex-row">
                <div className="relative flex-1">
                  <Search
                    className="sv-faint pointer-events-none absolute left-4 top-1/2 size-5 -translate-y-1/2"
                    aria-hidden
                  />
                  <label htmlFor="history-search" className="sr-only">
                    Search history by title
                  </label>
                  <input
                    id="history-search"
                    type="search"
                    value={historySearch}
                    onChange={(event) => setHistorySearch(event.target.value)}
                    placeholder="Search by video title…"
                    className="sv-input !pl-12"
                  />
                </div>
                <div>
                  <label htmlFor="history-filter" className="sr-only">
                    Filter history by result
                  </label>
                  <select
                    id="history-filter"
                    value={historyFilter}
                    onChange={(event) =>
                      setHistoryFilter(event.target.value as typeof historyFilter)
                    }
                    className="sv-input sm:w-48"
                  >
                    <option value="all">All results</option>
                    <option value="complete">Complete</option>
                    <option value="failed">Failed</option>
                    <option value="cancelled">Cancelled</option>
                  </select>
                </div>
              </div>
            )}

            <div className="mt-6 space-y-4">
              {!token ? (
                notPairedCard("your history")
              ) : !jobsLoaded ? (
                <p className="sv-muted flex items-center gap-2 font-semibold" role="status">
                  <LoaderCircle className="size-5 animate-spin" aria-hidden /> Loading your
                  history from the helper…
                </p>
              ) : historyJobs.length === 0 ? (
                <div className="sv-card p-8 text-center">
                  <History
                    className="mx-auto size-10"
                    aria-hidden
                    style={{ color: "var(--sv-accent)" }}
                  />
                  <h3 className="mt-4 text-xl font-black">
                    {historySearch || historyFilter !== "all"
                      ? "Nothing matches that search"
                      : "No finished downloads yet"}
                  </h3>
                  <p className="sv-muted mx-auto mt-2 max-w-md leading-7">
                    {historySearch || historyFilter !== "all"
                      ? "Try a different word, or choose “All results”."
                      : "When a download finishes, fails or is cancelled, it will be listed here."}
                  </p>
                  <button
                    type="button"
                    className="sv-btn-primary mt-5"
                    onClick={() => setView("download")}
                  >
                    <Download className="size-4" aria-hidden /> Download a video
                  </button>
                </div>
              ) : (
                historyJobs.map((job) => (
                  <JobCard
                    key={job.id}
                    job={job}
                    busy={busyJobs.has(job.id) || submitting}
                    showRedownload
                    onAction={(item, action) => void jobAction(item, action)}
                    onRemove={(item) => void removeJob(item)}
                    onRedownload={redownload}
                  />
                ))
              )}
            </div>
          </div>
        )}

        {view === "settings" && (
          <div id="panel-settings" role="tabpanel" aria-labelledby="tab-settings">
            <SettingsView
              paired={Boolean(token)}
              connection={connection}
              helperStatus={helperStatus}
              pairingCode={pairingCode}
              pairingBusy={pairingBusy}
              onCodeChange={setPairingCode}
              onPair={() => void pair()}
              onUnpair={unpair}
              onRecheck={() => void checkHelper()}
              settings={settings}
              settingsLoading={settingsLoading}
              saving={savingSettings}
              pickingFolder={pickingFolder}
              onSettingsChange={(patch) =>
                setSettings((current) => (current ? { ...current, ...patch } : current))
              }
              onSaveSettings={() => void saveSettings()}
              onPickFolder={() => void pickFolder()}
              theme={theme}
              onThemeChange={changeTheme}
              updates={updates}
              checkingUpdates={checkingUpdates}
              onCheckUpdates={() => void checkUpdates()}
            />
          </div>
        )}

        {view === "help" && (
          <div id="panel-help" role="tabpanel" aria-labelledby="tab-help">
            <HelpView />
          </div>
        )}
      </main>

      <footer
        className="border-t py-7 text-center text-xs font-semibold sv-faint"
        style={{ borderColor: "var(--sv-border)" }}
      >
        ScreenVault Downloader v{SCREENVAULT_VERSION} · Private personal project · Save only
        videos you own or have permission to download
      </footer>
    </div>
  );
}
