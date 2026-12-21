export const RESOLUTION_OPTIONS = [
  { height: 2160, label: "2160p", detail: "4K Ultra HD" },
  { height: 1440, label: "1440p", detail: "Quad HD" },
  { height: 1080, label: "1080p", detail: "Full HD" },
  { height: 720, label: "720p", detail: "HD" },
  { height: 480, label: "480p", detail: "Standard" },
  { height: 360, label: "360p", detail: "Small file" },
] as const;

export type ResolutionHeight = (typeof RESOLUTION_OPTIONS)[number]["height"];
export type QualityMode = "tv-mp4" | "maximum" | "audio-only";
export type QueueState =
  | "queued"
  | "analysing"
  | "downloading"
  | "merging"
  | "paused"
  | "complete"
  | "failed"
  | "cancelled";

export interface HelperStatus {
  status: "ok";
  /** Internal service identifier (kept from the original project name). */
  service: string;
  /** User-facing product name, e.g. "Abbas Buddy" (v1.1.0+). */
  product?: string;
  version: string;
  localOnly: boolean;
  paired: boolean;
  pairingCodeActive: boolean;
  /** Number of paired devices (v1.1.0+). */
  deviceCount?: number;
  /** True when the helper also listens on the home Wi-Fi for phones (v1.1.0+). */
  mobileMode?: boolean;
  /** True when Simple Mode auto/QR connect is available (v1.2.0+). */
  simpleMode?: boolean;
}

/** A paired device (phone, laptop browser, …) known to the helper. */
export interface Device {
  id: string;
  name: string;
  created_at: string;
  last_seen_at: string;
  /** True for the device making the current request (GET /devices). */
  current?: boolean;
}

export interface DevicesResponse {
  devices: Device[];
}

export interface DeleteDeviceResponse {
  deleted: true;
  id: string;
}

/** GET /mobile/info — how to open Abbas Buddy on a phone (no auth, no secrets). */
export interface MobileInfo {
  product: string;
  version: string;
  /** Phone web URLs, e.g. http://192.168.1.20:3000 */
  lan_urls: string[];
  helper_urls: string[];
  /** Legacy (pre-v1.2.0) helpers required a pairing code on the phone. */
  pairing_required?: boolean;
  /** True when scanning the QR code connects the phone by itself (v1.2.0+). */
  simple_mode?: boolean;
  instructions: string[];
}

/**
 * GET /mobile/connect-url (loopback or Bearer only) — the phone link whose
 * QR code connects the phone by itself. Contains a short-lived secret, so
 * never log it or put it anywhere public.
 */
export interface MobileConnectUrlResponse {
  /** Plain phone web URL, e.g. http://192.168.1.20:3000 */
  phone_url: string;
  /** phone_url plus ?connect=<secret>; opening it connects automatically. */
  connect_url: string;
  expires_in_seconds: number;
}

export interface PairingStatus {
  paired: boolean;
  codeActive: boolean;
  codeExpiresInSeconds: number;
  version: string;
}

export interface PairResponse {
  token: string;
  paired: true;
  version: string;
  /** The device that was just paired (v1.1.0+). */
  device?: Device;
}

/**
 * Simple Mode connect (v1.2.0+): POST /connect/auto (this laptop only) and
 * POST /connect/qr (secret from the QR code) both return this shape.
 */
export interface ConnectResponse {
  token: string;
  paired: true;
  version: string;
  /** The device that was just connected. */
  device?: Device;
  /** How this device connected: silently on the laptop, or via QR scan. */
  connection: "auto" | "qr";
}

export interface HelperCapabilities {
  resolutions: ResolutionHeight[];
  qualityModes: QualityMode[];
  features: string[];
  pairing: string;
}

export interface VideoFormat {
  format_id: string;
  ext: string | null;
  container: string | null;
  width: number | null;
  height: number | null;
  fps: number | null;
  vcodec: string | null;
  acodec: string | null;
  filesize: number | null;
  filesize_approx: number | null;
  tbr: number | null;
  abr: number | null;
  vbr: number | null;
  protocol: string | null;
  has_video: boolean;
  has_audio: boolean;
  tv_compatible: boolean;
  format_note: string | null;
}

export interface VideoAnalyseResponse {
  kind: "video";
  id: string | null;
  title: string;
  channel: string | null;
  uploader: string | null;
  duration: number | null;
  thumbnail: string | null;
  webpage_url: string;
  view_count: number | null;
  upload_date: string | null;
  subtitles: string[];
  automatic_captions: string[];
  formats: VideoFormat[];
}

export interface PlaylistEntry {
  id: string | null;
  title: string;
  duration: number | null;
  url: string | null;
}

export interface PlaylistAnalyseResponse {
  kind: "playlist";
  id: string | null;
  title: string;
  channel: string | null;
  webpage_url: string;
  entry_count: number;
  entries: PlaylistEntry[];
  entries_truncated: boolean;
}

export type AnalyseResponse = VideoAnalyseResponse | PlaylistAnalyseResponse;

export interface DownloadRequest {
  url: string;
  maxHeight: ResolutionHeight;
  qualityMode: QualityMode;
  includeSubtitles: boolean;
  includeThumbnail: boolean;
  rightsConfirmed: boolean;
}

/** Current Abbas Buddy product version (web + contracts). */
export const ABBAS_BUDDY_VERSION = "1.5.0";

/** Backwards-compatible alias (internal name from before the rebrand). */
export const SCREENVAULT_VERSION = ABBAS_BUDDY_VERSION;

/* ------------------------------------------------------------------ */
/* Downloads (Steps 5–6)                                               */
/* ------------------------------------------------------------------ */

export type DownloadState =
  | "queued"
  | "downloading"
  | "merging"
  | "paused"
  | "complete"
  | "failed"
  | "cancelled";

export interface DownloadJob {
  id: string;
  url: string;
  video_id: string | null;
  title: string | null;
  thumbnail: string | null;
  duration: number | null;
  format_id: string | null;
  max_height: number | null;
  quality_mode: QualityMode;
  include_subtitles: boolean;
  include_thumbnail: boolean;
  state: DownloadState;
  progress_percent: number | null;
  downloaded_bytes: number | null;
  total_bytes: number | null;
  speed_bps: number | null;
  eta_seconds: number | null;
  output_path: string | null;
  output_filename: string | null;
  error: string | null;
  status_message?: string | null;
  duplicate: boolean;
  created_at: string;
  updated_at: string;
  completed_at: string | null;
}

export interface CreateDownloadRequest {
  url: string;
  /** Exact format chosen after analysis, or null to let the helper pick. */
  format_id: string | null;
  max_height: ResolutionHeight;
  quality_mode: QualityMode;
  include_subtitles: boolean;
  include_thumbnail: boolean;
  rights_confirmed: boolean;
  /** True to download again even if the helper already has this video. */
  force: boolean;
}

/** Body of the helper's 409 response when a download already exists. */
export interface DuplicateDownloadError {
  detail: string;
  existing_job_id: string;
}

export interface DownloadsResponse {
  jobs: DownloadJob[];
  /** Pagination fields (v1.1.0+; absent from older helpers). */
  total?: number;
  limit?: number;
  offset?: number;
}

export type DownloadAction =
  | "cancel"
  | "pause"
  | "resume"
  | "retry"
  | "open-file"
  | "open-folder";

export interface BatchDownloadRequest {
  urls: string[];
  format_id: null;
  max_height: ResolutionHeight;
  quality_mode: QualityMode;
  include_subtitles: boolean;
  include_thumbnail: boolean;
  rights_confirmed: boolean;
  force: boolean;
}

export interface BatchDownloadError {
  url: string;
  error: string;
}

export interface BatchDownloadResponse {
  jobs: DownloadJob[];
  errors: BatchDownloadError[];
}

/* ------------------------------------------------------------------ */
/* Settings & updates                                                  */
/* ------------------------------------------------------------------ */

export interface Settings {
  download_dir: string;
  default_max_height: ResolutionHeight;
  quality_mode: QualityMode;
  include_subtitles: boolean;
  include_thumbnail: boolean;
  concurrent_downloads: number;
}

/** Alias matching the helper's own naming. */
export type HelperSettings = Settings;

export interface PickFolderResponse {
  download_dir: string;
}

export interface UpdateStatus {
  current_version: string;
  latest_version: string | null;
  update_available: boolean;
  status: string;
  message: string;
}
