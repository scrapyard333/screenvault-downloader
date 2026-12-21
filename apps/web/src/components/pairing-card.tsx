"use client";

import { KeyRound, LoaderCircle, RefreshCw, Unplug } from "lucide-react";
import type { HelperStatus } from "@screenvault/contracts";
import { HELPER_URL } from "@/lib/helper";

export type HelperConnection = "checking" | "offline" | "online";

export interface PairingCardProps {
  idPrefix: string;
  connection: HelperConnection;
  helperStatus: HelperStatus | null;
  paired: boolean;
  pairingCode: string;
  pairingBusy: boolean;
  onCodeChange: (code: string) => void;
  onPair: () => void;
  onUnpair: () => void;
  onRecheck: () => void;
}

export function connectionBadge(connection: HelperConnection, paired: boolean) {
  if (connection === "checking") return { label: "Checking…", className: "sv-pill" };
  if (connection === "offline")
    return { label: "Helper offline", className: "sv-pill sv-pill-danger" };
  if (paired) return { label: "Paired ✓", className: "sv-pill sv-pill-success" };
  return { label: "Not paired yet", className: "sv-pill sv-pill-warning" };
}

export function PairingCard({
  idPrefix,
  connection,
  helperStatus,
  paired,
  pairingCode,
  pairingBusy,
  onCodeChange,
  onPair,
  onUnpair,
  onRecheck,
}: PairingCardProps) {
  const badge = connectionBadge(connection, paired);
  const codeId = `${idPrefix}-pairing-code`;

  return (
    <div>
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <p className="sv-eyebrow">Step 1 · Connect</p>
          <h2 className="mt-1.5 text-2xl font-black">
            {connection === "offline"
              ? "Start the helper first"
              : paired
                ? "Connected and ready"
                : "Pair this browser"}
          </h2>
        </div>
        <span className={badge.className} role="status">
          {badge.label}
        </span>
      </div>

      {connection === "offline" && (
        <div className="sv-alert sv-alert-danger mt-4">
          <p className="font-bold">The helper could not be reached.</p>
          <ol className="mt-2 list-decimal space-y-1 pl-5">
            <li>Go to your other laptop — the one where files should be saved.</li>
            <li>Start <strong>ScreenVault Helper</strong> and keep its window open.</li>
            <li>Come back here and press “Check again”.</li>
          </ol>
          <p className="mt-2 text-sm opacity-80">Looking for it at {HELPER_URL} (this computer only).</p>
        </div>
      )}

      {connection === "online" && helperStatus && (
        <p className="sv-muted mt-3 leading-7">
          Helper v{helperStatus.version} is running on your other laptop
          {paired
            ? " and this browser is paired with it. You are ready to download."
            : helperStatus.pairingCodeActive
              ? ". Type the 6-digit code from the helper window below."
              : ". If no code is showing, restart the helper to get a fresh code."}
        </p>
      )}
      {connection === "checking" && (
        <p className="sv-muted mt-3 leading-7">Looking for the helper on your other laptop…</p>
      )}

      {!paired ? (
        <div className="mt-5">
          <label htmlFor={codeId} className="text-sm font-black">
            6-digit pairing code from the helper window
          </label>
          <div className="mt-2 flex gap-3">
            <input
              id={codeId}
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              value={pairingCode}
              onChange={(event) => onCodeChange(event.target.value.replace(/\D/g, ""))}
              onKeyDown={(event) => {
                if (event.key === "Enter") onPair();
              }}
              placeholder="123456"
              aria-describedby={`${codeId}-hint`}
              className="sv-input min-w-0 flex-1 text-center text-lg font-black tracking-[.35em]"
            />
            <button
              type="button"
              onClick={onPair}
              disabled={pairingBusy || connection !== "online"}
              className="sv-btn-primary shrink-0"
            >
              {pairingBusy ? (
                <LoaderCircle className="size-5 animate-spin" aria-hidden />
              ) : (
                <KeyRound className="size-5" aria-hidden />
              )}
              Pair
            </button>
          </div>
          <p id={`${codeId}-hint`} className="sv-faint mt-2.5 text-sm leading-6">
            The code stops working after 10 minutes. If it expires, restart the helper and use the
            new code. You only pair once — this browser remembers it.
          </p>
        </div>
      ) : (
        <button type="button" onClick={onUnpair} className="sv-btn-ghost mt-5">
          <Unplug className="size-4" aria-hidden /> Unpair this browser
        </button>
      )}

      <button type="button" onClick={onRecheck} className="sv-btn-ghost ml-2 mt-5">
        <RefreshCw
          className={`size-4 ${connection === "checking" ? "animate-spin" : ""}`}
          aria-hidden
        />
        Check again
      </button>
    </div>
  );
}
