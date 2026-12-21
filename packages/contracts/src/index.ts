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
}

export interface HelperCapabilities {
  resolutions: ResolutionHeight[];
  qualityModes: QualityMode[];
  features: string[];
}

export interface DownloadRequest {
  url: string;
  maxHeight: ResolutionHeight;
  qualityMode: QualityMode;
  includeSubtitles: boolean;
  includeThumbnail: boolean;
  rightsConfirmed: boolean;
}
