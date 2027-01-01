"use client";

import {
  Captions,
  FolderOpen,
  ImageDown,
  LoaderCircle,
  Monitor,
  Moon,
  RefreshCw,
  Save,
  Sun,
} from "lucide-react";
import {
  ABBAS_BUDDY_VERSION,
  RESOLUTION_OPTIONS,
  type HelperStatus,
  type QualityMode,
  type ResolutionHeight,
  type Settings,
  type UpdateStatus,
} from "@screenvault/contracts";
import type { HelperConnection } from "@/components/pairing-card";

export type ThemePreference = "light" | "dark" | "system";

export interface SettingsViewProps {
  paired: boolean;
  /** Connection token (empty when not connected). */
  token: string;
  /** Friendly name this device connected as. */
  deviceName?: string;
  /** Called after this device revokes itself: clear the connection. */
  onCurrentDeviceRevoked: () => void;
  connection: HelperConnection;
  helperStatus: HelperStatus | null;
  /** Kept for compatibility; not shown in the laptop experience. */
  advancedCode: string;
  advancedBusy: boolean;
  onAdvancedCodeChange: (code: string) => void;
  onConnectWithCode: () => void;
  onDisconnect: () => void;
  onRecheck: () => void;
  settings: Settings | null;
  settingsLoading: boolean;
  saving: boolean;
  pickingFolder: boolean;
  onSettingsChange: (patch: Partial<Settings>) => void;
  onSaveSettings: () => void;
  onPickFolder: () => void;
  theme: ThemePreference;
  onThemeChange: (theme: ThemePreference) => void;
  updates: UpdateStatus | null;
  checkingUpdates: boolean;
  onCheckUpdates: () => void;
  updatingEngine: boolean;
  engineMessage: string;
  onUpdateEngine: () => void;
}

const THEME_OPTIONS: Array<{ value: ThemePreference; label: string; detail: string; icon: typeof Sun }> = [
  { value: "light", label: "Light", detail: "Bright and warm", icon: Sun },
  { value: "dark", label: "Dark", detail: "Easy at night", icon: Moon },
  { value: "system", label: "System", detail: "Match this device", icon: Monitor },
];

const MODE_OPTIONS: Array<{ value: QualityMode; label: string }> = [
  { value: "tv-mp4", label: "TV-compatible MP4 (recommended)" },
  { value: "maximum", label: "Maximum quality (TV-safe MP4)" },
  { value: "audio-only", label: "Audio only" },
];

export function SettingsView(props: SettingsViewProps) {
  const {
    paired,
    settings,
    settingsLoading,
    saving,
    pickingFolder,
    onSettingsChange,
    onSaveSettings,
    onPickFolder,
    theme,
    onThemeChange,
    updates,
    checkingUpdates,
    onCheckUpdates,
    updatingEngine,
    engineMessage,
    onUpdateEngine,
  } = props;

  return (
    <section aria-labelledby="settings-heading" className="mx-auto max-w-3xl">
      <p className="sv-eyebrow">Settings</p>
      <h2 id="settings-heading" className="mt-2 text-3xl font-black tracking-tight sm:text-4xl">
        Make it yours
      </h2>
      <p className="sv-muted mt-3 text-lg leading-8">
        Choose where files are saved and the quality Abbas Buddy picks for you. Appearance is
        saved on this device; the rest is saved on your laptop.
      </p>

      <div className="sv-card mt-7 p-5 sm:p-7">
        <h3 className="text-xl font-black">Appearance</h3>
        <p className="sv-muted mt-1 text-sm leading-6">
          Light, dark, or follow this device. Your choice is remembered on this device.
        </p>
        <div className="mt-4 grid gap-3 sm:grid-cols-3" role="radiogroup" aria-label="Appearance">
          {THEME_OPTIONS.map((option) => (
            <button
              key={option.value}
              type="button"
              role="radio"
              aria-checked={theme === option.value}
              onClick={() => onThemeChange(option.value)}
              className="sv-option p-4"
            >
              <option.icon className="size-6" aria-hidden style={{ color: "var(--sv-accent)" }} />
              <span className="mt-3 block font-black">{option.label}</span>
              <span className="sv-muted mt-0.5 block text-sm">{option.detail}</span>
            </button>
          ))}
        </div>
      </div>


      <div className="sv-card mt-6 p-5 sm:p-7">
        <h3 className="text-xl font-black">Downloads</h3>
        {!paired ? (
          <p className="sv-alert sv-alert-warning mt-4">
            Abbas Buddy is not started yet. Double-click the Abbas Buddy icon on your
            desktop; this page then connects by itself and you can change the download
            folder and default quality here.
          </p>
        ) : settingsLoading && !settings ? (
          <p className="sv-muted mt-4 flex items-center gap-2 font-semibold" role="status">
            <LoaderCircle className="size-5 animate-spin" aria-hidden /> Loading your settings
            from your laptop…
          </p>
        ) : !settings ? (
          <p className="sv-alert sv-alert-warning mt-4">
            Settings could not be loaded. Make sure Abbas Buddy is still running on your
            laptop, then press Refresh above.
          </p>
        ) : (
          <form
            className="mt-5 space-y-6"
            onSubmit={(event) => {
              event.preventDefault();
              onSaveSettings();
            }}
          >
            <div>
              <label htmlFor="download-dir" className="text-sm font-black">
                Folder where files are saved (on your laptop)
              </label>
              <div className="mt-2 flex flex-col gap-3 sm:flex-row">
                <input
                  id="download-dir"
                  type="text"
                  value={settings.download_dir}
                  onChange={(event) => onSettingsChange({ download_dir: event.target.value })}
                  placeholder="For example C:\Users\Kian\Videos\Abbas Buddy"
                  className="sv-input min-w-0 flex-1"
                />
                <button
                  type="button"
                  onClick={onPickFolder}
                  disabled={pickingFolder}
                  className="sv-btn-ghost shrink-0 !rounded-2xl !py-3"
                >
                  {pickingFolder ? (
                    <LoaderCircle className="size-4 animate-spin" aria-hidden />
                  ) : (
                    <FolderOpen className="size-4" aria-hidden />
                  )}
                  Pick folder…
                </button>
              </div>
              <p className="sv-faint mt-2 text-sm leading-6">
                “Pick folder” opens a folder window on your laptop. You can also type or
                paste the folder path yourself.
              </p>
            </div>

            <div className="grid gap-5 sm:grid-cols-2">
              <div>
                <label htmlFor="default-resolution" className="text-sm font-black">
                  Default maximum resolution
                </label>
                <select
                  id="default-resolution"
                  value={settings.default_max_height}
                  onChange={(event) =>
                    onSettingsChange({
                      default_max_height: Number(event.target.value) as ResolutionHeight,
                    })
                  }
                  className="sv-input mt-2"
                >
                  {RESOLUTION_OPTIONS.map((option) => (
                    <option key={option.height} value={option.height}>
                      {option.label} — {option.detail}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label htmlFor="default-mode" className="text-sm font-black">
                  Default quality mode
                </label>
                <select
                  id="default-mode"
                  value={settings.quality_mode}
                  onChange={(event) =>
                    onSettingsChange({ quality_mode: event.target.value as QualityMode })
                  }
                  className="sv-input mt-2"
                >
                  {MODE_OPTIONS.map((option) => (
                    <option key={option.value} value={option.value}>
                      {option.label}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label htmlFor="concurrent-downloads" className="text-sm font-black">
                  Downloads at the same time
                </label>
                <select
                  id="concurrent-downloads"
                  value={settings.concurrent_downloads}
                  onChange={(event) =>
                    onSettingsChange({ concurrent_downloads: Number(event.target.value) })
                  }
                  className="sv-input mt-2"
                  aria-describedby="concurrent-hint"
                >
                  {[1, 2, 3].map((count) => (
                    <option key={count} value={count}>
                      {count} at a time
                    </option>
                  ))}
                </select>
                <p id="concurrent-hint" className="sv-faint mt-2 text-sm leading-6">
                  More at once is faster overall, but each one is slower. 2 is a good balance.
                </p>
              </div>
            </div>

            <fieldset>
              <legend className="text-sm font-black">Extras to include by default</legend>
              <div className="mt-3 flex flex-wrap gap-3">
                <button
                  type="button"
                  aria-pressed={settings.include_subtitles}
                  onClick={() =>
                    onSettingsChange({ include_subtitles: !settings.include_subtitles })
                  }
                  className="sv-chip"
                >
                  <Captions className="size-4" aria-hidden /> Subtitles
                </button>
                <button
                  type="button"
                  aria-pressed={settings.include_thumbnail}
                  onClick={() =>
                    onSettingsChange({ include_thumbnail: !settings.include_thumbnail })
                  }
                  className="sv-chip"
                >
                  <ImageDown className="size-4" aria-hidden /> Thumbnail picture
                </button>
              </div>
            </fieldset>

            <button type="submit" disabled={saving} className="sv-btn-primary w-full sm:w-auto">
              {saving ? (
                <LoaderCircle className="size-5 animate-spin" aria-hidden />
              ) : (
                <Save className="size-5" aria-hidden />
              )}
              {saving ? "Saving…" : "Save settings"}
            </button>
            <p className="sv-faint text-sm leading-6">
              Saving also applies these defaults to the Download tab right away.
            </p>
          </form>
        )}
      </div>

      <div className="sv-card mt-6 p-5 sm:p-7">
        <h3 className="text-xl font-black">Version &amp; updates</h3>
        <dl className="mt-4 space-y-3 text-sm">
          <div className="sv-inset flex justify-between gap-4 p-4">
            <dt className="sv-muted">This web page</dt>
            <dd className="font-black">v{ABBAS_BUDDY_VERSION}</dd>
          </div>
          <div className="sv-inset flex justify-between gap-4 p-4">
            <dt className="sv-muted">Abbas Buddy engine on your laptop</dt>
            <dd className="font-black">
              {props.helperStatus ? `v${props.helperStatus.version}` : "Not connected"}
            </dd>
          </div>
        </dl>
        <button
          type="button"
          onClick={onCheckUpdates}
          disabled={checkingUpdates}
          className="sv-btn-ghost mt-5"
        >
          <RefreshCw className={`size-4 ${checkingUpdates ? "animate-spin" : ""}`} aria-hidden />
          {checkingUpdates ? "Checking…" : "Check for updates"}
        </button>
        <button
          type="button"
          className="sv-btn sv-btn-ghost ml-2"
          onClick={onUpdateEngine}
          disabled={updatingEngine}
        >
          {updatingEngine ? "Updating engine…" : "Update download engine"}
        </button>
        <p className="sv-muted mt-2 text-sm">
          If YouTube ever refuses a download, update the engine here — no other setup needed.
        </p>
        {engineMessage && (
          <p className="sv-alert sv-alert-success mt-4" role="status">{engineMessage}</p>
        )}
        {updates && (
          <div
            className={`sv-alert mt-4 ${updates.update_available ? "sv-alert-info" : "sv-alert-success"}`}
            role="status"
          >
            <p className="font-bold">
              {updates.update_available
                ? `A newer version is available${updates.latest_version ? `: v${updates.latest_version}` : ""}.`
                : "You are up to date."}
            </p>
            <p className="mt-1">
              Current version v{updates.current_version}
              {updates.latest_version ? ` · Latest v${updates.latest_version}` : ""}
              {updates.message ? ` — ${updates.message}` : ""}
            </p>
          </div>
        )}
      </div>

    </section>
  );
}

