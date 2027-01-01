import type { DownloadState, QualityMode } from "@screenvault/contracts";

export function formatDuration(seconds: number | null | undefined): string {
  if (seconds === null || seconds === undefined || Number.isNaN(seconds))
    return "Duration unknown";
  const total = Math.max(0, Math.round(seconds));
  const hours = Math.floor(total / 3600);
  const minutes = Math.floor((total % 3600) / 60);
  const secs = total % 60;
  return hours > 0
    ? `${hours}:${String(minutes).padStart(2, "0")}:${String(secs).padStart(2, "0")}`
    : `${minutes}:${String(secs).padStart(2, "0")}`;
}

export function formatBytes(bytes: number | null | undefined): string {
  if (bytes === null || bytes === undefined || Number.isNaN(bytes)) return "Size unknown";
  if (bytes <= 0) return "0 B";
  const units = ["B", "KB", "MB", "GB", "TB"];
  let value = bytes;
  let unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  return `${value >= 100 ? value.toFixed(0) : value.toFixed(1)} ${units[unit]}`;
}

export function formatSpeed(bytesPerSecond: number | null | undefined): string | null {
  if (!bytesPerSecond || bytesPerSecond <= 0) return null;
  return `${formatBytes(bytesPerSecond)}/s`;
}

export function formatEta(seconds: number | null | undefined): string | null {
  if (seconds === null || seconds === undefined || Number.isNaN(seconds) || seconds < 0)
    return null;
  if (seconds < 5) return "almost done";
  if (seconds < 60) return `${Math.round(seconds)} seconds left`;
  if (seconds < 3600) {
    const minutes = Math.round(seconds / 60);
    return `${minutes} minute${minutes === 1 ? "" : "s"} left`;
  }
  const hours = Math.floor(seconds / 3600);
  const minutes = Math.round((seconds % 3600) / 60);
  return `${hours}h ${minutes}m left`;
}

export function formatDate(value: string | null | undefined): string | null {
  if (!value) return null;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return null;
  return date.toLocaleString(undefined, {
    day: "numeric",
    month: "short",
    year: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
}

export const STATE_LABELS: Record<DownloadState, string> = {
  queued: "Waiting in queue",
  downloading: "Downloading",
  merging: "Finishing up (merging audio + video)",
  paused: "Paused",
  complete: "Complete",
  failed: "Failed",
  cancelled: "Cancelled",
};

export const MODE_LABELS: Record<QualityMode, string> = {
  "tv-mp4": "TV-compatible MP4",
  maximum: "Maximum quality (TV-safe MP4)",
  "audio-only": "Audio only",
};

export function qualityLabel(
  maxHeight: number | null | undefined,
  mode: QualityMode,
): string {
  if (mode === "audio-only") return MODE_LABELS[mode];
  return `${maxHeight ? `Up to ${maxHeight}p` : "Best available"} · ${MODE_LABELS[mode]}`;
}
