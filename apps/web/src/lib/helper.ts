import type {
  AnalyseResponse,
  BatchDownloadRequest,
  BatchDownloadResponse,
  CreateDownloadRequest,
  DownloadAction,
  DownloadJob,
  DownloadsResponse,
  HelperStatus,
  PairResponse,
  PickFolderResponse,
  Settings,
  UpdateStatus,
} from "@screenvault/contracts";

export const HELPER_URL = (
  process.env.NEXT_PUBLIC_HELPER_URL ?? "http://127.0.0.1:8765"
).replace(/\/$/, "");

export const TOKEN_KEY = "screenvault-helper-token";
export const THEME_KEY = "screenvault-theme";

export const OFFLINE_MESSAGE =
  "Could not reach the helper. Start ScreenVault Helper on your other laptop, keep its window open, then try again.";

/** An error from the helper, with the HTTP status kept for handling. */
export class HelperError extends Error {
  status: number;
  existingJobId: string | null;

  constructor(message: string, status: number, existingJobId: string | null = null) {
    super(message);
    this.name = "HelperError";
    this.status = status;
    this.existingJobId = existingJobId;
  }
}

function detailToMessage(detail: unknown, status: number): string {
  if (typeof detail === "string" && detail.trim()) return detail;
  if (Array.isArray(detail)) {
    const parts = detail
      .map((item) =>
        item && typeof item === "object" && "msg" in item
          ? String((item as { msg: unknown }).msg)
          : null,
      )
      .filter(Boolean);
    if (parts.length) return parts.join(" ");
  }
  if (status === 401)
    return "This browser is no longer paired with the helper. Enter a new pairing code from the helper window.";
  if (status === 409) return "This video is already in your downloads.";
  if (status === 501) return "The helper cannot do that on this computer yet.";
  return `The helper returned an error (${status}). Please try again.`;
}

async function request<T>(
  path: string,
  options: { method?: string; token?: string; body?: unknown; timeoutMs?: number } = {},
): Promise<T> {
  let response: Response;
  try {
    response = await fetch(`${HELPER_URL}${path}`, {
      method: options.method ?? "GET",
      headers: {
        ...(options.body !== undefined ? { "Content-Type": "application/json" } : {}),
        ...(options.token ? { Authorization: `Bearer ${options.token}` } : {}),
      },
      body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
      signal: options.timeoutMs ? AbortSignal.timeout(options.timeoutMs) : undefined,
    });
  } catch {
    throw new HelperError(OFFLINE_MESSAGE, 0);
  }
  if (!response.ok) {
    let payload: { detail?: unknown; existing_job_id?: unknown } = {};
    try {
      payload = (await response.json()) as typeof payload;
    } catch {
      // Non-JSON error body; fall through to the generic message.
    }
    throw new HelperError(
      detailToMessage(payload.detail, response.status),
      response.status,
      typeof payload.existing_job_id === "string" ? payload.existing_job_id : null,
    );
  }
  if (response.status === 204) return undefined as T;
  const text = await response.text();
  return (text ? JSON.parse(text) : undefined) as T;
}

/** Turn any caught value into a friendly, plain-language message. */
export function friendlyError(caught: unknown, fallback: string): string {
  if (caught instanceof HelperError) return caught.message;
  if (caught instanceof TypeError) return OFFLINE_MESSAGE;
  if (caught instanceof Error && caught.message) return caught.message;
  return fallback;
}

export const helperApi = {
  health: () => request<HelperStatus>("/health", { timeoutMs: 4000 }),

  pair: (code: string) =>
    request<PairResponse>("/pair", { method: "POST", body: { code } }),

  analyse: (token: string, url: string) =>
    request<AnalyseResponse>("/analyse", { method: "POST", token, body: { url } }),

  createDownload: (token: string, body: CreateDownloadRequest) =>
    request<DownloadJob>("/downloads", { method: "POST", token, body }),

  createBatch: (token: string, body: BatchDownloadRequest) =>
    request<BatchDownloadResponse>("/downloads/batch", { method: "POST", token, body }),

  listDownloads: (token: string) =>
    request<DownloadsResponse>("/downloads", { token, timeoutMs: 6000 }),

  downloadAction: (token: string, id: string, action: DownloadAction) =>
    request<DownloadJob>(`/downloads/${encodeURIComponent(id)}/${action}`, {
      method: "POST",
      token,
    }),

  deleteDownload: (token: string, id: string) =>
    request<void>(`/downloads/${encodeURIComponent(id)}`, { method: "DELETE", token }),

  getSettings: (token: string) => request<Settings>("/settings", { token }),

  saveSettings: (token: string, settings: Settings) =>
    request<Settings>("/settings", { method: "PUT", token, body: settings }),

  pickFolder: (token: string) =>
    request<PickFolderResponse>("/settings/pick-folder", { method: "POST", token }),

  checkUpdates: (token: string) =>
    request<UpdateStatus>("/updates", { token: token || undefined }),
};
