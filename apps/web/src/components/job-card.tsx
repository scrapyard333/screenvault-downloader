"use client";

import {
  CircleAlert,
  Download,
  FolderOpen,
  LoaderCircle,
  Pause,
  Play,
  RefreshCw,
  RotateCcw,
  Square,
  Trash2,
  Tv,
} from "lucide-react";
import type { DownloadAction, DownloadJob } from "@screenvault/contracts";
import {
  STATE_LABELS,
  formatBytes,
  formatDate,
  formatDuration,
  formatEta,
  formatSpeed,
  qualityLabel,
} from "@/lib/format";

export interface JobCardProps {
  job: DownloadJob;
  busy: boolean;
  /** Show the "Download again" (force create) action, used in History. */
  showRedownload?: boolean;
  onAction: (job: DownloadJob, action: DownloadAction) => void;
  /** Save the finished file onto this device ("Save to phone" / "Save a copy"). */
  onSaveToDevice?: (job: DownloadJob) => void;
  /** True while this job's file is being fetched for saving. */
  savingToDevice?: boolean;
  onRemove: (job: DownloadJob) => void;
  onRedownload?: (job: DownloadJob) => void;
}

const ACTIVE_STATES = new Set(["queued", "downloading", "merging"]);

function statePillClass(job: DownloadJob): string {
  switch (job.state) {
    case "complete":
      return "sv-pill sv-pill-success";
    case "failed":
      return "sv-pill sv-pill-danger";
    case "paused":
    case "cancelled":
      return "sv-pill sv-pill-warning";
    case "downloading":
    case "merging":
      return "sv-pill sv-pill-info";
    default:
      return "sv-pill";
  }
}

export function JobCard({
  job,
  busy,
  showRedownload = false,
  onAction,
  onSaveToDevice,
  savingToDevice = false,
  onRemove,
  onRedownload,
}: JobCardProps) {
  const percent =
    job.state === "complete"
      ? 100
      : Math.min(100, Math.max(0, Math.round(job.progress_percent ?? 0)));
  const speed = formatSpeed(job.speed_bps);
  const eta = formatEta(job.eta_seconds);
  const finishedAt = formatDate(job.completed_at);
  const addedAt = formatDate(job.created_at);
  const isActive = ACTIVE_STATES.has(job.state);
  // Wording depends on the device, which only the browser knows.
  const title = job.title?.trim() || job.output_filename || "Untitled video";

  const barClass =
    job.state === "complete"
      ? "sv-progress-bar sv-progress-bar-complete"
      : job.state === "failed" || job.state === "cancelled"
        ? "sv-progress-bar sv-progress-bar-failed"
        : job.state === "paused"
          ? "sv-progress-bar sv-progress-bar-paused"
          : "sv-progress-bar";

  return (
    <article className="sv-card-flat p-4 sm:p-5" aria-label={title}>
      <div className="flex flex-col gap-4 sm:flex-row">
        {job.thumbnail ? (
          // Thumbnail hosts vary by video; a plain image avoids remote-image config.
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={job.thumbnail}
            alt=""
            loading="lazy"
            className="aspect-video w-full shrink-0 rounded-2xl object-cover sm:w-44"
          />
        ) : (
          <div
            aria-hidden
            className="sv-inset grid aspect-video w-full shrink-0 place-items-center sm:w-44"
          >
            <Tv className="size-8 sv-faint" />
          </div>
        )}

        <div className="min-w-0 flex-1">
          <div className="flex flex-wrap items-start justify-between gap-2">
            <h3 className="min-w-0 flex-1 text-base font-black leading-snug">{title}</h3>
            <span className={statePillClass(job)}>{STATE_LABELS[job.state]}</span>
          </div>

          <p className="sv-muted mt-1.5 text-sm">
            {qualityLabel(job.max_height, job.quality_mode)}
            {job.duration ? ` · ${formatDuration(job.duration)}` : ""}
            {job.include_subtitles ? " · Subtitles" : ""}
            {job.include_thumbnail ? " · Thumbnail" : ""}
          </p>

          {(isActive || job.state === "paused" || job.state === "complete") && (
            <div className="mt-3">
              <div
                className="sv-progress"
                role="progressbar"
                aria-label={`Download progress for ${title}`}
                aria-valuemin={0}
                aria-valuemax={100}
                aria-valuenow={percent}
                aria-valuetext={`${percent}% — ${STATE_LABELS[job.state]}`}
              >
                <div className={barClass} style={{ width: `${percent}%` }} />
              </div>
              <p className="sv-muted mt-2 flex flex-wrap gap-x-3 gap-y-1 text-sm font-semibold">
                <span>{percent}%</span>
                {job.downloaded_bytes !== null && (
                  <span>
                    {formatBytes(job.downloaded_bytes)}
                    {job.total_bytes ? ` of ${formatBytes(job.total_bytes)}` : ""}
                  </span>
                )}
                {job.state === "downloading" && speed && <span>{speed}</span>}
                {job.state === "downloading" && eta && <span>{eta}</span>}
                {job.state === "queued" && <span>Waiting for a free slot…</span>}
                {job.state === "merging" && (
                  <span>Putting the sound and picture together…</span>
                )}
              </p>
            </div>
          )}

          {job.state === "complete" && (job.output_filename || job.output_path) && (
            <p className="sv-muted mt-2 break-all text-sm">
              Saved as <span className="font-bold">{job.output_filename ?? job.output_path}</span>
              {job.total_bytes ? ` · ${formatBytes(job.total_bytes)}` : ""}
              {finishedAt ? ` · Finished ${finishedAt}` : ""}
            </p>
          )}
          {job.state !== "complete" && addedAt && (
            <p className="sv-faint mt-2 text-xs font-semibold">Added {addedAt}</p>
          )}

          {job.status_message && job.state === "downloading" && (
            <p className="sv-alert sv-alert-info mt-3 flex items-start gap-2 !p-3 text-sm" role="status">
              <LoaderCircle className="mt-0.5 size-4 shrink-0 animate-spin" aria-hidden />
              <span>{job.status_message}</span>
            </p>
          )}

          {job.error && (
            <p className="sv-alert sv-alert-danger mt-3 flex items-start gap-2 !p-3 text-sm">
              <CircleAlert className="mt-0.5 size-4 shrink-0" aria-hidden />
              <span>{job.error}</span>
            </p>
          )}

          <div className="mt-4 flex flex-wrap gap-2">
            {busy && (
              <span className="sv-muted inline-flex items-center gap-2 text-sm font-bold">
                <LoaderCircle className="size-4 animate-spin" aria-hidden /> Working…
              </span>
            )}
            {(job.state === "downloading" || job.state === "queued") && (
              <button
                type="button"
                className="sv-btn-soft"
                disabled={busy}
                onClick={() => onAction(job, "pause")}
              >
                <Pause className="size-4" aria-hidden /> Pause
              </button>
            )}
            {job.state === "paused" && (
              <button
                type="button"
                className="sv-btn-soft"
                disabled={busy}
                onClick={() => onAction(job, "resume")}
              >
                <Play className="size-4" aria-hidden /> Resume
              </button>
            )}
            {(isActive || job.state === "paused") && (
              <button
                type="button"
                className="sv-btn-soft sv-btn-danger"
                disabled={busy}
                onClick={() => onAction(job, "cancel")}
              >
                <Square className="size-4" aria-hidden /> Cancel
              </button>
            )}
            {(job.state === "failed" || job.state === "cancelled") && (
              <button
                type="button"
                className="sv-btn-soft"
                disabled={busy}
                onClick={() => onAction(job, "retry")}
              >
                <RotateCcw className="size-4" aria-hidden /> Try again
              </button>
            )}
            {job.state === "complete" && (
              <>
                {onSaveToDevice && (
                  <button
                    type="button"
                    className="sv-btn-soft"
                    disabled={busy || savingToDevice}
                    onClick={() => onSaveToDevice(job)}
                  >
                    {savingToDevice ? (
                      <LoaderCircle className="size-4 animate-spin" aria-hidden />
                    ) : (
                      <Download className="size-4" aria-hidden />
                    )}
                    {savingToDevice
                      ? "Saving…"
                      : "Save a copy"}
                  </button>
                )}
                <button
                  type="button"
                  className="sv-btn-soft"
                  disabled={busy}
                  onClick={() => onAction(job, "open-file")}
                >
                  <Play className="size-4" aria-hidden /> Open file
                </button>
                <button
                  type="button"
                  className="sv-btn-soft"
                  disabled={busy}
                  onClick={() => onAction(job, "open-folder")}
                >
                  <FolderOpen className="size-4" aria-hidden /> Open folder
                </button>
              </>
            )}
            {showRedownload && onRedownload && (
              <button
                type="button"
                className="sv-btn-soft"
                disabled={busy}
                onClick={() => onRedownload(job)}
              >
                <RefreshCw className="size-4" aria-hidden /> Download again
              </button>
            )}
            {!isActive && (
              <button
                type="button"
                className="sv-btn-soft sv-btn-danger"
                disabled={busy}
                onClick={() => onRemove(job)}
                aria-label={`Remove ${title} from the list`}
              >
                <Trash2 className="size-4" aria-hidden /> Remove
              </button>
            )}
          </div>
        </div>
      </div>
    </article>
  );
}
