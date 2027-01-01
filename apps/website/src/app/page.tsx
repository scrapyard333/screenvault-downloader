import Image from "next/image";

const VERSION = "1.8.0";
const WINDOWS_URL =
  process.env.NEXT_PUBLIC_WINDOWS_DOWNLOAD_URL ||
  "https://github.com/scrapyard333/screenvault-downloader/releases/download/v1.8.0/abbas-buddy-v1.8.0.zip";
const ANDROID_URL =
  process.env.NEXT_PUBLIC_ANDROID_DOWNLOAD_URL ||
  "https://github.com/scrapyard333/screenvault-downloader/releases/download/v1.8.0/AbbasBuddy.apk";

const features = [
  ["🎬", "Any public video", "Cartoons, naats, lectures, family videos — paste the link and Abbas Buddy handles the rest automatically."],
  ["📺", "Plays on your TV", "TV-compatible MP4 (H.264 + AAC) plays on TVs, LCDs and older Dell screens — not just on the laptop."],
  ["⚡", "No complexity", "No pairing, no codes, no terminals in daily use, no login screens to fight. One icon, one click."],
  ["📱", "Laptop OR phone", "Windows and Android each work completely by themselves. No QR code, no connecting devices together."],
  ["📋", "Queue & history", "Download several videos, watch progress, pause, resume, retry, and find everything again in History."],
  ["🔒", "Private & personal", "Everything runs and stays on your own device. Your downloads and settings never leave your laptop or phone."],
];

const faqs: [string, string][] = [
  ["A video will not download. What do I do?",
   "Press Try again on the item — Abbas Buddy automatically tries other methods. Only private, deleted, or region/copyright-blocked videos cannot be downloaded. On Windows, Settings also has an “Update download engine” button; YouTube changes sometimes, and updating fixes most refusals."],
  ["Which quality should I choose?",
   "1080p + TV-compatible MP4 is recommended for almost everything. Choose 720p for a smaller file, Maximum quality for the absolute best picture (older TVs may refuse it), or Audio only for just the sound."],
  ["Where do my videos go?",
   "On Windows: Downloads → Abbas Buddy. On Android: Downloads → Abbas Buddy. You can change the Windows folder in Settings."],
  ["Can I delete the zip after Windows setup?",
   "Yes. Abbas Buddy installs itself to a permanent safe place on your laptop. After setup, delete the zip and extracted folder freely — the desktop icon, your settings and your videos all keep working."],
  ["The desktop icon does nothing / Abbas Buddy does not open",
   "Double-click the icon once and wait a few seconds — it starts quietly and opens your browser. Clicking again is safe; it never starts duplicates. If it still does not open, double-click Install Abbas Buddy in the extracted folder once more; your settings and downloads are preserved."],
  ["Android says “Install unknown apps” or blocks the install",
   "That is normal for apps installed outside the Play Store. Tap Settings on that message, allow installs from your browser or Files app once, go back, and tap Install. You only do this once."],
  ["Do I need the website to keep using Abbas Buddy?",
   "No. Once installed, Windows and Android Abbas Buddy work by themselves. This website is only for downloading the product and reading the guides."],
  ["Is Abbas Buddy free? Can I share it?",
   "Yes, it is completely free. It is Kian’s personal product, shared with people who request it. Please only download videos you own or have permission to save, for your own personal use."],
];

function Steps({ items }: { items: [string, string][] }) {
  return (
    <div className="steps">
      {items.map(([title, body]) => (
        <div className="step" key={title}>
          <div>
            <h3>{title}</h3>
            <p dangerouslySetInnerHTML={{ __html: body }} />
          </div>
        </div>
      ))}
    </div>
  );
}

export default function Home() {
  return (
    <>
      <a className="skip" href="#main">Skip to content</a>
      <header>
        <div className="wrap nav">
          <a className="brand" href="#top">
            <Image src="/icon-192.png" alt="" width={46} height={46} />
            Abbas Buddy
          </a>
          <nav aria-label="Main">
            <a href="#download">Download</a>
            <a href="#features">Features</a>
            <a href="#install-windows">Install on Windows</a>
            <a href="#install-android">Install on Android</a>
            <a href="#how-to-use">How to use</a>
            <a href="#help">Help</a>
          </nav>
        </div>
      </header>

      <main id="main">
        <div className="hero" id="top">
          <div className="wrap hero-grid">
            <div>
              <span className="pill">● Version {VERSION} · Windows &amp; Android · Free</span>
              <h1>Paste a link.<br />Choose quality.<br /><span className="accent">Download.</span></h1>
              <p className="lead">
                Abbas Buddy is your personal video downloader. Save the videos you love in
                beautiful quality — up to <strong>1080p TV-compatible MP4</strong> that plays on
                your TV, LCD and older screens. No complexity, no conflicts, on your laptop
                or your phone.
              </p>
              <div className="cta" id="download">
                <a className="btn btn-primary" href={WINDOWS_URL}>⬇ Download for Windows</a>
                <a className="btn btn-navy" href={ANDROID_URL}>⬇ Download for Android</a>
                <a className="btn btn-navy" href="/iphone">🍎 Use on iPhone — no install</a>
              </div>
              <p className="small">
                Windows 10/11 laptop · Android 8 or newer · iPhone: open in Safari and use directly,
                Add to Home Screen for an app icon. Each works completely by itself —
                no QR code, no connecting devices.
              </p>
            </div>
            <div className="founder">
              <Image src="/abbas-buddy-logo-frameless.png" alt="Abbas Buddy founder portrait" width={390} height={390} priority />
              <p>Abbas Buddy</p>
              <span>Your buddy for every download</span>
            </div>
          </div>
        </div>

        <section id="features">
          <div className="wrap">
            <h2>How Abbas Buddy helps you</h2>
            <p className="lead">One simple product with Kian’s name — made so even a non-technical person can use it properly.</p>
            <div className="grid grid-3" style={{ marginTop: 28 }}>
              {features.map(([icon, title, body]) => (
                <article className="card" key={title}>
                  <div className="icon" aria-hidden="true">{icon}</div>
                  <h3>{title}</h3>
                  <p>{body}</p>
                </article>
              ))}
            </div>
            <div className="card" style={{ marginTop: 20 }}>
              <h3>Every quality you need</h3>
              <p>Choose the resolution that suits your screen and storage. Abbas Buddy automatically picks the best available file at or below your choice — no resolution errors.</p>
              <div className="res" aria-label="Available resolutions">
                <span>2160p</span><span>1440p</span><span className="hot">1080p ★ recommended</span>
                <span>720p</span><span>480p</span><span>360p</span><span>Audio only</span>
              </div>
            </div>
          </div>
        </section>

        <section className="alt" aria-label="Abbas Buddy preview">
          <div className="wrap grid grid-2" style={{ alignItems: "center" }}>
            <div>
              <h2>Simple on every screen</h2>
              <p className="lead">The same friendly Abbas Buddy on Windows and Android: paste, choose, download — then watch your queue finish.</p>
              <p className="small">Subtitles and thumbnail options, playlists and many links at once on Windows, share-to-Abbas-Buddy straight from YouTube on Android.</p>
            </div>
            <div className="mock" role="img" aria-label="Preview of Abbas Buddy: a pasted video link, 1080p TV-compatible MP4 selected, download progress at 72 percent">
              <div className="bar"><i /><i /><i /></div>
              <strong>1 · Paste link</strong>
              <div className="field">https://youtu.be/your-favourite-video</div>
              <div className="row">
                <span className="chip on">1080p</span><span className="chip">720p</span>
                <span className="chip on">TV-compatible MP4 ★</span>
              </div>
              <div className="progress"><i /></div>
              <p style={{ margin: "10px 0 0" }}>Downloading… 72% · saved to Downloads → Abbas Buddy</p>
            </div>
          </div>
        </section>

        <section id="install-windows">
          <div className="wrap">
            <h2>Install on Windows laptop</h2>
            <p className="lead">One-time setup, about a few minutes. After that, only the desktop icon.</p>
            <Steps items={[
              ["Download the Abbas Buddy zip", "Press <strong>Download for Windows</strong> above. One zip file (about 5 MB) downloads to your Downloads folder. It contains the complete Abbas Buddy for Windows."],
              ["Unzip it, double-click Install Abbas Buddy", "Right-click the zip, choose Extract All, open the extracted folder and double-click \"Install Abbas Buddy\", then click Run if Windows asks. Wait a while for the terminal setup to finish — it does everything by itself. After that, Abbas Buddy is added as a shortcut on your desktop and opens directly in your browser, ready to use. Keep internet on during this first setup."],
              ["Download your first video", "Paste a link, keep <strong>1080p + TV-compatible MP4</strong>, press <strong>Download</strong>. Your video is saved in <code>Downloads\\Abbas Buddy</code>."],
              ["Every day after that", "Whenever you want to use Abbas Buddy, double-click the Abbas Buddy icon on your desktop — it opens directly in your browser, already ready. After setup you may delete the downloaded zip and extracted folder."],
            ]} />
            <p className="small" style={{ marginTop: 16 }}>
              To stop: Start Menu → Abbas Buddy → Stop Abbas Buddy. To uninstall: Start Menu → Abbas Buddy → Uninstall Abbas Buddy (your videos and settings are kept by default).
            </p>
          </div>
        </section>

        <section className="alt" id="install-android">
          <div className="wrap">
            <h2>Install on Android phone</h2>
            <p className="lead">Standalone app — downloads directly on your phone. No laptop needed.</p>
            <Steps items={[
              ["Download AbbasBuddy.apk", "Press <strong>Download for Android</strong> above. The ready-to-install file <strong>AbbasBuddy.apk</strong> downloads directly to your phone — nothing to unzip."],
              ["Tap AbbasBuddy.apk", "Open it from your Downloads or Files app."],
              ["Allow install once", "If Android asks, allow <strong>Install unknown apps</strong> for your browser or Files app, then go back. This is a one-time permission."],
              ["Tap Install, then Open", "Abbas Buddy appears on your home screen with the founder sketch icon."],
              ["Download your first video", "Paste a link — or in YouTube tap <strong>Share → Abbas Buddy</strong> — keep <strong>1080p TV-compatible MP4</strong>, press <strong>Download</strong>. Videos are saved in <code>Downloads/Abbas Buddy</code> on your phone."],
            ]} />
          </div>
        </section>

        <section id="how-to-use">
          <div className="wrap">
            <h2>How to use Abbas Buddy</h2>
            <div className="grid grid-3" style={{ marginTop: 24 }}>
              <article className="card"><div className="icon" aria-hidden="true">🔗</div><h3>1 · Paste link</h3><p>Copy a video link and paste it in. Playlists and many links at once work on Windows too.</p></article>
              <article className="card"><div className="icon" aria-hidden="true">🎚️</div><h3>2 · Choose quality</h3><p>1080p TV-compatible MP4 is recommended. Or pick 720p, maximum quality, or audio only.</p></article>
              <article className="card"><div className="icon" aria-hidden="true">⬇️</div><h3>3 · Download</h3><p>Press Download and watch the progress. Play the finished file on your TV, LCD or phone.</p></article>
            </div>
            <div className="note" style={{ marginTop: 22 }}>
              <strong>Good to know:</strong> preview is optional — you can download directly.
              If YouTube refuses one way, Abbas Buddy quietly tries another way by itself.
              Only private, deleted, or region/copyright-blocked videos cannot be downloaded.
            </div>
          </div>
        </section>

        <section className="alt" id="help">
          <div className="wrap">
            <h2>Help &amp; troubleshooting</h2>
            <p className="lead" style={{ marginBottom: 24 }}>Version {VERSION}. Answers in plain language.</p>
            {faqs.map(([q, a]) => (
              <details key={q}>
                <summary>{q}</summary>
                <p>{a}</p>
              </details>
            ))}
          </div>
        </section>
      </main>

      <footer>
        <div className="wrap">
          <a className="brand" href="#top">
            <Image src="/icon-192.png" alt="" width={46} height={46} />
            Abbas Buddy
          </a>
          <p>
            Abbas Buddy v{VERSION} — Kian’s personal video downloader for Windows and Android.
            Primarily for Kian, shared with people who request it. Please only save videos you
            own or have permission to download, for your own personal use.
          </p>
          <p className="small">Installed apps keep working even if this website is temporarily down.</p>
        </div>
      </footer>
    </>
  );
}
