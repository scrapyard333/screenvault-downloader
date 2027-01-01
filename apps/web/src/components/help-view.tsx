"use client";

import { CircleHelp, HardDrive, LockKeyhole, MousePointerClick, Tv, Wrench } from "lucide-react";

const FAQS: Array<{ question: string; answer: string[] }> = [
  {
    question: "How do I download a video?",
    answer: [
      "Double-click Abbas Buddy on your laptop. Your browser opens already connected — there is no code to type and nothing to set up.",
      "Paste a YouTube link (Step 1), choose the quality (Step 2), tick the permission box, and press Download (Step 3). The file is saved on your laptop.",
    ],
  },
  {
    question: "Which quality should I pick for my TV?",
    answer: [
      "Choose “TV-compatible MP4” and 1080p. That gives Full HD picture in the MP4 format almost every TV, LCD and older Dell screen can play, with sound included.",
      "If a video offers 720p but not 1080p, Abbas Buddy simply takes the best one at or below your choice. Pick 720p when you want a smaller file. Every video mode now produces a TV-safe MP4 with sound, so there is no mode that can leave a TV silent.",
    ],
  },
  {
    question: "Does Abbas Buddy need to stay open on my laptop?",
    answer: [
      "Abbas Buddy runs quietly in the background on your laptop — no terminal window. Double-click the desktop icon any time to open this page.",
      "You can close this browser tab — downloads keep going. Double-click the Abbas Buddy icon later and the Queue will show the latest progress. To stop it fully: Start Menu, Abbas Buddy, Stop Abbas Buddy.",
    ],
  },
  {
    question: "Can I download a whole playlist or many links at once?",
    answer: [
      "Yes. Paste a playlist link, press “Check link”, tick the videos you want, then “Add selected to queue”.",
      "For separate videos, use “Add many links at once” on the Download tab: one link per line, then “Add all to queue”. Abbas Buddy downloads a few at a time (you can change how many in Settings) and the rest wait their turn.",
    ],
  },
  {
    question: "It says I already downloaded this video. What now?",
    answer: [
      "Abbas Buddy noticed the same video is already in your downloads, so it stopped to save you a duplicate file. If you really want another copy — for example in a different quality — press “Download again anyway”.",
    ],
  },
  {
    question: "A download failed or looks stuck. What should I try?",
    answer: [
      "First press “Try again” on the failed item — temporary network problems fix themselves this way. Paused downloads can be resumed with “Resume”.",
      "If everything stops, check Abbas Buddy is still open on your laptop. This page reconnects by itself once it is running again.",
      "Some videos cannot be downloaded at all (private, removed, or region-locked). Abbas Buddy shows the reason on the failed item.",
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
        Double-click the Abbas Buddy icon on your desktop — no terminal opens, your
        browser opens Abbas Buddy directly, already connected. Paste a link, choose the
        quality, and download.
      </p>

      <div className="mt-7 grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        {[
          { icon: Tv, title: "Best for TV", text: "TV-compatible MP4 at 1080p plays almost anywhere." },
          { icon: HardDrive, title: "Files stay local", text: "Saved on your laptop, in your chosen folder." },
          { icon: LockKeyhole, title: "Private & personal", text: "Laptop only. Files stay on your laptop." },
          { icon: MousePointerClick, title: "One double-click", text: "Desktop icon opens Abbas Buddy. No terminal, no code." },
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
          <li>“Not started yet”? Double-click the Abbas Buddy desktop icon, then this page connects by itself — no need to reload.</li>
          <li>Download failed? Press “Try again”; if it keeps failing, read the reason on the item.</li>
          <li>Video won’t play on the TV? Download it again with “TV-compatible MP4”.</li>
          <li>Can’t find a file? Open History and press “Open folder” next to the video.</li>
        </ol>
      </div>
    </section>
  );
}
