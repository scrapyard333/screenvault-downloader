"use client";

import { KeyRound, LoaderCircle, RefreshCw, Unplug } from "lucide-react";
import type { HelperStatus } from "@screenvault/contracts";

export type HelperConnection = "checking" | "offline" | "online";

export interface PairingCardProps {
  idPrefix: string;
  connection: HelperConnection;
  helperStatus: HelperStatus | null;
  paired: boolean;
  /** Friendly name this device connected as, e.g. "Mobile · iPhone Safari". */
  deviceName?: string;
  code: string;
  busy: boolean;
  onCodeChange: (code: string) => void;
  onConnect: () => void;
  onDisconnect: () => void;
  onRecheck: () => void;
}

/**
 * The one status pill for the whole app (Simple Mode wording — no codes,
 * no "helper"): ready, starting, not started yet, or waiting for a QR scan.
 */
export function connectionBadge(
  connection: HelperConnection,
  paired: boolean,
  connecting = false,
  extraState?: "disconnected" | "connect-failed",
) {
  if (connection === "checking" || connecting)
    return { label: "Starting…", className: "sv-pill" };
  if (connection === "offline")
    return { label: "Not started yet", className: "sv-pill sv-pill-danger" };
  if (paired) return { label: "Abbas Buddy is ready", className: "sv-pill sv-pill-success" };
  if (extraState === "disconnected")
    return { label: "Disconnected", className: "sv-pill sv-pill-warning" };
  if (extraState === "connect-failed")
    return { label: "Not connected", className: "sv-pill sv-pill-warning" };
  return { label: "Not started yet", className: "sv-pill sv-pill-warning" };
}

/**
 * Advanced-only manual connect form (6-digit code), shown inside a
 * collapsed <details> in Settings. The main flow never needs this:
 * the laptop connects by itself and a phone connects by scanning the QR.
 */
export function PairingCard({
  idPrefix,
  connection,
  helperStatus,
  paired,
  deviceName,
  code,
  busy,
  onCodeChange,
  onConnect,
  onDisconnect,
  onRecheck,
}: PairingCardProps) {
  const codeId = `${idPrefix}-connect-code`;

  return (
    <div>
      <p className="sv-muted text-sm leading-6">
        You almost never need this. On your laptop Abbas Buddy connects by itself, and on
        your phone you just scan the QR code above. This code is only a backup way to
        connect another device by hand.
      </p>

      {connection === "offline" && (
        <p className="sv-alert sv-alert-warning mt-4">
          Abbas Buddy is not started yet. Double-click Abbas Buddy on your laptop, then this
          page connects by itself.
        </p>
      )}
      {connection === "online" && helperStatus && (
        <p className="sv-muted mt-3 text-sm leading-6">
          Abbas Buddy engine v{helperStatus.version} is running on your laptop
          {paired
            ? ` and this device is connected${deviceName ? ` as “${deviceName}”` : ""}.`
            : "."}
        </p>
      )}
      {connection === "checking" && (
        <p className="sv-muted mt-3 text-sm leading-6">Starting…</p>
      )}

      {!paired ? (
        <div className="mt-4">
          <label htmlFor={codeId} className="text-sm font-black">
            6-digit code
          </label>
          <div className="mt-2 flex gap-3">
            <input
              id={codeId}
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              value={code}
              onChange={(event) => onCodeChange(event.target.value.replace(/\D/g, ""))}
              onKeyDown={(event) => {
                if (event.key === "Enter") onConnect();
              }}
              placeholder="123456"
              aria-describedby={`${codeId}-hint`}
              className="sv-input min-w-0 flex-1 text-center text-lg font-black tracking-[.35em]"
            />
            <button
              type="button"
              onClick={onConnect}
              disabled={busy || connection !== "online"}
              className="sv-btn-primary shrink-0"
            >
              {busy ? (
                <LoaderCircle className="size-5 animate-spin" aria-hidden />
              ) : (
                <KeyRound className="size-5" aria-hidden />
              )}
              Connect
            </button>
          </div>
          <p id={`${codeId}-hint`} className="sv-faint mt-2.5 text-sm leading-6">
            The code is shown by Abbas Buddy on your laptop and stops working after 10
            minutes. Restart Abbas Buddy on the laptop for a fresh one.
          </p>
        </div>
      ) : (
        <button type="button" onClick={onDisconnect} className="sv-btn-ghost mt-4">
          <Unplug className="size-4" aria-hidden /> Disconnect this device
        </button>
      )}

      <button type="button" onClick={onRecheck} className="sv-btn-ghost ml-2 mt-4">
        <RefreshCw
          className={`size-4 ${connection === "checking" ? "animate-spin" : ""}`}
          aria-hidden
        />
        Check again
      </button>
    </div>
  );
}
