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
  service: "screenvault-helper";
  version: string;
  localOnly: true;
  paired: boolean;
  pairingCodeActive: boolean;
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
