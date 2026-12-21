import { useSyncExternalStore } from "react";
import type {
  AnalyseResponse,
  ConnectResponse,
  BatchDownloadRequest,
  BatchDownloadResponse,
  CreateDownloadRequest,
  DeleteDeviceResponse,
  DevicesResponse,
  DownloadAction,
  DownloadJob,
  DownloadsResponse,
  HelperStatus,
  MobileConnectUrlResponse,
  MobileInfo,
  PairResponse,
  PickFolderResponse,
  Settings,
  UpdateStatus,
} from "@screenvault/contracts";

/**
 * Where the helper lives.
 *
 * - If NEXT_PUBLIC_HELPER_URL is set at build time, that always wins.
 * - Otherwise, in the browser, the helper is assumed to run on the same
 *   machine that served this page, on port 8765. That is what makes
 *   Mobile Mode work with zero setup: open http://<laptop-ip>:3000 on the
 *   phone and the page talks to http://<laptop-ip>:8765 automatically.
 * - On the server (SSR) there is no window, so fall back to localhost.
 *
 * Call getHelperUrl() inside effects/handlers, not during render, so the
 * server-rendered HTML and the first client render always match.
 */
const ENV_HELPER_URL = process.env.NEXT_PUBLIC_HELPER_URL?.replace(/\/$/, "");

export function getHelperUrl(): string {
  if (ENV_HELPER_URL) return ENV_HELPER_URL;
  if (typeof window !== "undefined" && window.location.hostname) {
    return `http://${window.location.hostname}:8765`;
  }
  return "http://127.0.0.1:8765";
}

/**
 * Static fallback kept for compatibility. Prefer getHelperUrl() — this
 * constant cannot know the phone's LAN address during SSR.
 */
export const HELPER_URL = ENV_HELPER_URL ?? "http://127.0.0.1:8765";

/* ------------------------------------------------------------------ */
/* Browser storage (with migration from the pre-rebrand keys)          */
/* ------------------------------------------------------------------ */

export const TOKEN_KEY = "abbas-buddy-helper-token";
export const THEME_KEY = "abbas-buddy-theme";
export const DEVICE_NAME_KEY = "abbas-buddy-device-name";
const LEGACY_TOKEN_KEY = "screenvault-helper-token";
const LEGACY_THEME_KEY = "screenvault-theme";

/**
 * Read a value, migrating it from its legacy (ScreenVault-era) key:
 * if only the old key exists, copy it to the new key; the old key is
 * always removed afterwards. Idempotent and safe to call repeatedly.
 */
function readMigrated(key: string, legacyKey: string): string | null {
  try {
    const current = window.localStorage.getItem(key);
    const legacy = window.localStorage.getItem(legacyKey);
    if (legacy !== null) {
      if (current === null) window.localStorage.setItem(key, legacy);
      window.localStorage.removeItem(legacyKey);
      return current ?? legacy;
    }
    return current;
  } catch {
    return null;
  }
}

export function getStoredToken(): string {
  if (typeof window === "undefined") return "";
  return readMigrated(TOKEN_KEY, LEGACY_TOKEN_KEY) ?? "";
}

export function getStoredTheme(): string | null {
  if (typeof window === "undefined") return null;
  return readMigrated(THEME_KEY, LEGACY_THEME_KEY);
}

export function getStoredDeviceName(): string {
  if (typeof window === "undefined") return "";
  try {
    return window.localStorage.getItem(DEVICE_NAME_KEY) ?? "";
  } catch {
    return "";
  }
}

/** Forget the stored connection token (new + legacy keys) and device name. */
export function clearStoredPairing(): void {
  try {
    window.localStorage.removeItem(TOKEN_KEY);
    window.localStorage.removeItem(LEGACY_TOKEN_KEY);
    window.localStorage.removeItem(DEVICE_NAME_KEY);
  } catch {
    // Private browsing may block storage; in-memory state still clears.
  }
}

/** Simple Mode name for clearStoredPairing (same behaviour). */
export const clearStoredConnection = clearStoredPairing;

const noopSubscribe = () => () => {};

/** Helper URL for display; "" during SSR/first paint, real value after. */
export function useHelperUrl(): string {
  return useSyncExternalStore(noopSubscribe, getHelperUrl, () => "");
}

/** True on phones/tablets; false during SSR/first paint. */
export function useIsMobileDevice(): boolean {
  return useSyncExternalStore(noopSubscribe, isMobileDevice, () => false);
}

export const OFFLINE_MESSAGE =
  "Abbas Buddy is not started yet. Double-click Abbas Buddy on your laptop, then this page connects by itself.";

/**
 * True when this page was opened on the laptop itself (localhost /
 * 127.0.0.1), where Simple Mode can connect silently with no code.
 * False on a phone/tablet reached over the home Wi-Fi.
 */
export function isLoopbackHost(): boolean {
  if (typeof window === "undefined") return false;
  const host = window.location.hostname.toLowerCase();
  return host === "localhost" || host === "127.0.0.1" || host === "::1" || host === "[::1]";
}

/** isLoopbackHost() for render; false during SSR/first paint. */
export function useIsLoopbackHost(): boolean {
  return useSyncExternalStore(noopSubscribe, isLoopbackHost, () => false);
}

/* ------------------------------------------------------------------ */
/* Device naming (sent when pairing, shown in the devices list)        */
/* ------------------------------------------------------------------ */

/** True on phones/tablets — used for "Save to phone" wording etc. */
export function isMobileDevice(): boolean {
  if (typeof window === "undefined") return false;
  const ua = window.navigator.userAgent;
  if (/iPhone|iPad|iPod|Android/i.test(ua)) return true;
  return window.navigator.maxTouchPoints > 1 && window.innerWidth < 820;
}

/**
 * Friendly name for this device, e.g. "Mobile · iPhone Safari",
 * "Mobile · Android Chrome", "Laptop · Windows Chrome".
 */
export function detectDeviceName(): string {
  if (typeof window === "undefined") return "Laptop · Browser";
  const ua = window.navigator.userAgent;
  const touch = window.navigator.maxTouchPoints > 1;

  let platform = "Computer";
  if (/iPhone/i.test(ua)) platform = "iPhone";
  else if (/iPad/i.test(ua) || (/Macintosh/i.test(ua) && touch)) platform = "iPad";
  else if (/Android/i.test(ua)) platform = "Android";
  else if (/Windows/i.test(ua)) platform = "Windows";
  else if (/Macintosh|Mac OS X/i.test(ua)) platform = "macOS";
  else if (/CrOS/i.test(ua)) platform = "ChromeOS";
  else if (/Linux/i.test(ua)) platform = "Linux";

  let browser = "Browser";
  if (/Edg\//i.test(ua)) browser = "Edge";
  else if (/OPR\/|Opera/i.test(ua)) browser = "Opera";
  else if (/SamsungBrowser/i.test(ua)) browser = "Samsung Internet";
  else if (/Firefox\/|FxiOS/i.test(ua)) browser = "Firefox";
  else if (/CriOS/i.test(ua) || /Chrome\//i.test(ua)) browser = "Chrome";
  else if (/Safari\//i.test(ua)) browser = "Safari";

  const formFactor =
    platform === "iPad" || (platform === "Android" && !/Mobile/i.test(ua))
      ? "Tablet"
      : isMobileDevice()
        ? "Mobile"
        : "Laptop";
  return `${formFactor} · ${platform} ${browser}`;
}

/* ------------------------------------------------------------------ */
/* HTTP                                                                */
/* ------------------------------------------------------------------ */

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
    return "This page is no longer connected. Reload it and Abbas Buddy reconnects by itself.";
  if (status === 409) return "This video is already in your downloads.";
  if (status === 410)
    return "Abbas Buddy could not connect. Double-click the Abbas Buddy desktop icon.";
  if (status === 501) return "Abbas Buddy cannot do that on this computer yet.";
  return `Abbas Buddy returned an error (${status}). Please try again.`;
}

async function throwForResponse(response: Response): Promise<never> {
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

async function request<T>(
  path: string,
  options: { method?: string; token?: string; body?: unknown; timeoutMs?: number } = {},
): Promise<T> {
  let response: Response;
  try {
    response = await fetch(`${getHelperUrl()}${path}`, {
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
  if (!response.ok) await throwForResponse(response);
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

/* ------------------------------------------------------------------ */
/* Connecting (Simple Mode: silent on the laptop, QR scan on a phone)  */
/* ------------------------------------------------------------------ */

/** Remember a fresh connection token + device name on this device. */
function storeConnection(payload: ConnectResponse | PairResponse, fallbackName: string): void {
  try {
    window.localStorage.setItem(TOKEN_KEY, payload.token);
    window.localStorage.setItem(DEVICE_NAME_KEY, payload.device?.name || fallbackName);
  } catch {
    // Private browsing may block storage; the caller keeps the token in state.
  }
}

/**
 * Connect silently. Only works from the laptop itself (the engine refuses
 * other devices); the token is stored, so later visits are already connected.
 */
export async function autoConnect(
  deviceName: string = detectDeviceName(),
): Promise<ConnectResponse> {
  const payload = await request<ConnectResponse>("/connect/auto", {
    method: "POST",
    body: { device_name: deviceName },
  });
  storeConnection(payload, deviceName);
  return payload;
}

/**
 * Connect with the secret from a scanned QR code (?connect=<secret>).
 * Throws HelperError 401/410 when the secret is wrong/expired.
 */
export async function qrConnect(
  secret: string,
  deviceName: string = detectDeviceName(),
): Promise<ConnectResponse> {
  const payload = await request<ConnectResponse>("/connect/qr", {
    method: "POST",
    body: { secret, device_name: deviceName },
  });
  storeConnection(payload, deviceName);
  return payload;
}

export const helperApi = {
  health: () => request<HelperStatus>("/health", { timeoutMs: 4000 }),

  /** Advanced only: connect with the manual 6-digit code. Stores the token. */
  pair: async (code: string, deviceName: string = detectDeviceName()) => {
    const payload = await request<PairResponse>("/pair", {
      method: "POST",
      body: { code, device_name: deviceName },
    });
    storeConnection(payload, deviceName);
    return payload;
  },

  /** Simple Mode: silent connect from the laptop itself. Stores the token. */
  autoConnect,

  /** Simple Mode: connect a phone from its scanned QR secret. Stores the token. */
  qrConnect,

  listDevices: (token: string) =>
    request<DevicesResponse>("/devices", { token, timeoutMs: 6000 }),

  deleteDevice: (token: string, id: string) =>
    request<DeleteDeviceResponse>(`/devices/${encodeURIComponent(id)}`, {
      method: "DELETE",
      token,
    }),

  /** No auth: how to reach Abbas Buddy from a phone on the same Wi-Fi. */
  mobileInfo: () => request<MobileInfo>("/mobile/info", { timeoutMs: 6000 }),

  /**
   * The phone link (with its short-lived connect secret) behind the QR code.
   * Loopback or Bearer only — pass this device's token when it has one.
   */
  mobileConnectUrl: (token: string) =>
    request<MobileConnectUrlResponse>("/mobile/connect-url", {
      token: token || undefined,
      timeoutMs: 6000,
    }),

  /**
   * The QR code image (SVG) that opens Abbas Buddy on a phone already
   * connected. Loopback or Bearer only, so fetch it with the token and
   * show it via an object URL — never as a plain <img src>.
   */
  mobileQrSvg: async (token: string): Promise<Blob> => {
    let response: Response;
    try {
      response = await fetch(`${getHelperUrl()}/mobile/qr.svg`, {
        headers: token ? { Authorization: `Bearer ${token}` } : {},
      });
    } catch {
      throw new HelperError(OFFLINE_MESSAGE, 0);
    }
    if (!response.ok) await throwForResponse(response);
    return response.blob();
  },

  analyse: (token: string, url: string) =>
    request<AnalyseResponse>("/analyse", { method: "POST", token, body: { url } }),

  createDownload: (token: string, body: CreateDownloadRequest) =>
    request<DownloadJob>("/downloads", { method: "POST", token, body }),

  createBatch: (token: string, body: BatchDownloadRequest) =>
    request<BatchDownloadResponse>("/downloads/batch", { method: "POST", token, body }),

  listDownloads: (token: string, limit = 100, offset = 0) =>
    request<DownloadsResponse>(`/downloads?limit=${limit}&offset=${offset}`, {
      token,
      timeoutMs: 6000,
    }),

  downloadAction: (token: string, id: string, action: DownloadAction) =>
    request<DownloadJob>(`/downloads/${encodeURIComponent(id)}/${action}`, {
      method: "POST",
      token,
    }),

  deleteDownload: (token: string, id: string) =>
    request<void>(`/downloads/${encodeURIComponent(id)}`, { method: "DELETE", token }),

  /** Fetch a finished file's bytes (for "Save to phone" / "Save a copy"). */
  downloadFile: async (token: string, id: string): Promise<Blob> => {
    let response: Response;
    try {
      response = await fetch(
        `${getHelperUrl()}/downloads/${encodeURIComponent(id)}/file`,
        { headers: { Authorization: `Bearer ${token}` } },
      );
    } catch {
      throw new HelperError(OFFLINE_MESSAGE, 0);
    }
    if (!response.ok) await throwForResponse(response);
    return response.blob();
  },

  getSettings: (token: string) => request<Settings>("/settings", { token }),

  saveSettings: (token: string, settings: Settings) =>
    request<Settings>("/settings", { method: "PUT", token, body: settings }),

  pickFolder: (token: string) =>
    request<PickFolderResponse>("/settings/pick-folder", { method: "POST", token }),

  checkUpdates: (token: string) =>
    request<UpdateStatus>("/updates", { token: token || undefined }),
  updateEngine: (token: string) =>
    request<{ updated: boolean; engine_version: string | null; message: string }>(
      "/engine/update",
      { method: "POST", token: token || undefined },
    ),
};
