"use client";

import { CircleHelp, HardDrive, LockKeyhole, Tv, Wrench } from "lucide-react";

const FAQS: Array<{ question: string; answer: string[] }> = [
  {
    question: "Which quality should I pick for my TV?",
    answer: [
      "Choose “TV-compatible MP4” and 1080p. That gives Full HD picture in the MP4 format almost every TV, LCD and older Dell screen can play, with sound included.",
      "If a video offers 720p but not 1080p, ScreenVault simply takes the best one at or below your choice. Pick 720p when you want a smaller file, and “Maximum quality” only for a computer that can play VP9/AV1 and MKV files.",
    ],
  },
  {
    question: "Where do my downloaded files go?",
    answer: [
      "Files are saved on the laptop running ScreenVault Helper — not in this browser and not in the cloud. The exact folder is shown in Settings, and you can change it there.",
      "When a download finishes, use “Open file” to play it or “Open folder” to see it in the folder, right from the Queue or History tab.",
    ],
  },
  {
    question: "Does the helper need to stay open?",
    answer: [
      "Yes. This web page is just the remote control; the helper on your other laptop does the actual downloading. Keep its window open while downloads are running.",
      "You can close this browser tab — downloads keep going in the helper. Come back later and the Queue will show the latest progress.",
    ],
  },
  {
    question: "Why do I need a pairing code?",
    answer: [
      "The code proves this browser is yours, so nobody else on your network can ask your helper to download things. You enter it once; after that this browser stays paired until you unpair it in Settings.",
      "If the code expires, restart the helper and it will show a fresh one.",
    ],
  },
  {
    question: "Can I download a whole playlist or many links at once?",
    answer: [
      "Yes. Paste a playlist link, press “Check link”, tick the videos you want, then “Add selected to queue”.",
      "For separate videos, use “Add many links at once” on the Download tab: one link per line, then “Add all to queue”. The helper downloads a few at a time (you can change how many in Settings) and the rest wait their turn.",
    ],
  },
  {
    question: "It says I already downloaded this video. What now?",
    answer: [
      "ScreenVault noticed the same video is already in your downloads, so it stopped to save you a duplicate file. If you really want another copy — for example in a different quality — press “Download again anyway”.",
    ],
  },
  {
    question: "A download failed or looks stuck. What should I try?",
    answer: [
      "First press “Try again” on the failed item — temporary network problems fix themselves this way. Paused downloads can be resumed with “Resume”.",
      "If everything stops, check the helper window is still open on your other laptop, then press “Check again” on the Download tab. If the browser says it is no longer paired, restart the helper and pair again with the new code.",
      "Some videos cannot be downloaded at all (private, removed, or region-locked). ScreenVault shows the helper’s reason on the failed item.",
    ],
  },
  {
    question: "Is ScreenVault private?",
    answer: [
      "Yes — it is your personal tool. The helper only listens on your own laptop, pairing uses a short-lived code, and downloaded files never leave that laptop unless you move them yourself.",
      "Please only save videos you own or have permission to download, and keep them for your own personal use.",
    ],
  },
];

export function HelpView() {
  return (
    <section aria-labelledby="help-heading" className="mx-auto max-w-3xl">
      <p className="sv-eyebrow">Help</p>
      <h2 id="help-heading" className="mt-2 text-3xl font-black tracking-tight sm:text-4xl">
        Simple answers, no jargon
      </h2>
      <p className="sv-muted mt-3 text-lg leading-8">
        ScreenVault has two parts: this page (the remote control) and the helper on your other
        laptop (which saves the files). Here is everything you need to know.
      </p>

      <div className="mt-7 grid gap-3 sm:grid-cols-3">
        {[
          { icon: Tv, title: "Best for TV", text: "TV-compatible MP4 at 1080p plays almost anywhere." },
          { icon: HardDrive, title: "Files stay local", text: "Saved on your other laptop, in your chosen folder." },
          { icon: LockKeyhole, title: "Private & personal", text: "Paired with a code; only you can use your helper." },
        ].map((item) => (
          <div key={item.title} className="sv-card-flat p-5">
            <item.icon className="size-6" aria-hidden style={{ color: "var(--sv-accent)" }} />
            <h3 className="mt-3 font-black">{item.title}</h3>
            <p className="sv-muted mt-1 text-sm leading-6">{item.text}</p>
          </div>
        ))}
      </div>

      <div className="sv-card mt-6 p-5 sm:p-7">
        <h3 className="flex items-center gap-2 text-xl font-black">
          <CircleHelp className="size-5" aria-hidden /> Frequently asked questions
        </h3>
        <div className="mt-4 divide-y" style={{ borderColor: "var(--sv-border)" }}>
          {FAQS.map((faq) => (
            <details key={faq.question} className="sv-details py-2">
              <summary>{faq.question}</summary>
              {faq.answer.map((paragraph) => (
                <p key={paragraph.slice(0, 32)} className="sv-muted mt-2 leading-7">
                  {paragraph}
                </p>
              ))}
            </details>
          ))}
        </div>
      </div>

      <div className="sv-card-flat mt-6 p-5 sm:p-7">
        <h3 className="flex items-center gap-2 text-xl font-black">
          <Wrench className="size-5" aria-hidden /> Quick troubleshooting
        </h3>
        <ol className="sv-muted mt-3 list-decimal space-y-2 pl-5 leading-7">
          <li>“Helper offline”? Start ScreenVault Helper on your other laptop and keep it open.</li>
          <li>Pairing code not working? Restart the helper for a fresh code, then pair again.</li>
          <li>Download failed? Press “Try again”; if it keeps failing, read the reason on the item.</li>
          <li>Video won’t play on the TV? Download it again with “TV-compatible MP4”.</li>
          <li>Can’t find a file? Open History and press “Open folder” next to the video.</li>
        </ol>
      </div>
    </section>
  );
}
