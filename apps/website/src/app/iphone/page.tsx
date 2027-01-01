"use client";
// Abbas Buddy for iPhone — everyone can open this in Safari and use it
// directly. Add to Home Screen for an app-like icon. No sideload, no
// App Store, no pairing. Combined H.264+AAC files only = TV-safe.
import { useState } from "react";

type Format = { kind: string; ext: string; label: string; url: string; aurl?: string; ua: string; size?: number };
type Result = { title: string; durationSeconds: number; thumbnail?: string; formats: Format[] };

const mb = (n?: number) => (n ? ` · ${(n / 1048576).toFixed(1)} MB` : "");

export default function IPhonePage() {
  const [link, setLink] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [result, setResult] = useState<Result | null>(null);

  async function paste() {
    try { setLink(await navigator.clipboard.readText()); } catch { /* user can paste manually */ }
  }
  async function check() {
    setBusy(true); setError(""); setResult(null);
    try {
      const r = await fetch("/api/iphone", { method: "POST",
        headers: { "Content-Type": "application/json" }, body: JSON.stringify({ url: link }) });
      const data = await r.json();
      if (!r.ok) setError(data.error ?? "Kuch masla ho gaya, dobara try karein.");
      else setResult(data);
    } catch { setError("Internet masla lagta hai, dobara try karein."); }
    setBusy(false);
  }
  const dl = (f: Format) =>
    `/api/iphone/download?u=${encodeURIComponent(f.url)}${f.aurl ? `&a=${encodeURIComponent(f.aurl)}` : ""}&ua=${encodeURIComponent(f.ua)}` +
    `&name=${encodeURIComponent(`${result?.title ?? "abbas-buddy"}.${f.ext}`)}`;

  return (
    <main style={{ minHeight: "100dvh", background: "#FAF6F0", color: "#0B1F3A",
      fontFamily: "system-ui, -apple-system, sans-serif", padding: "0 18px 40px" }}>
      <header style={{ background: "linear-gradient(160deg,#0B1F3A,#071426)", color: "#FFF3E4",
        margin: "0 -18px", padding: "28px 18px 36px", borderRadius: "0 0 28px 28px", textAlign: "center" }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/abbas-buddy-logo-frameless.png" alt="Abbas Buddy" width={84} height={84}
          style={{ borderRadius: "50%", border: "3px solid #F97316", objectFit: "cover" }} />
        <h1 style={{ margin: "10px 0 4px", fontSize: 30 }}>Abbas Buddy</h1>
        <p style={{ margin: 0, opacity: 0.85 }}>iPhone version — Paste. Choose. Download.</p>
        <p style={{ margin: "8px 0 0", fontSize: 14, opacity: 0.75 }}>
          Koi install nahi. Safari mein kholo, use karo. Home Screen par add kar lo to app jaisa icon ban jayega.
        </p>
      </header>

      <section style={{ maxWidth: 560, margin: "22px auto 0" }}>
        <label style={{ fontWeight: 700, color: "#F97316" }}>1 · Paste link</label>
        <input value={link} onChange={(e) => setLink(e.target.value)} inputMode="url"
          placeholder="YouTube video ka link yahan paste karein"
          style={{ width: "100%", boxSizing: "border-box", marginTop: 8, padding: "16px",
            fontSize: 17, borderRadius: 16, border: "2px solid #F97316", background: "#fff" }} />
        <div style={{ display: "flex", gap: 10, marginTop: 10 }}>
          <button onClick={paste} style={{ flex: 1, padding: 14, borderRadius: 14, border: "none",
            background: "#0B1F3A", color: "#fff", fontSize: 16, fontWeight: 600 }}>Paste from clipboard</button>
          <button onClick={check} disabled={busy || !link.trim()}
            style={{ flex: 1, padding: 14, borderRadius: 14, border: "none", background: "#F97316",
              color: "#fff", fontSize: 16, fontWeight: 700, opacity: busy || !link.trim() ? 0.55 : 1 }}>
            {busy ? "Check ho raha hai…" : "2 · Video check karo"}</button>
        </div>

        {error && <p role="alert" style={{ background: "#FFF3E4", border: "1px solid #F97316",
          padding: 14, borderRadius: 14, marginTop: 16 }}>{error}</p>}

        {result && (
          <div style={{ background: "#fff", borderRadius: 20, padding: 16, marginTop: 18,
            boxShadow: "0 8px 30px rgba(11,31,58,.10)" }}>
            {result.thumbnail && /* eslint-disable-next-line @next/next/no-img-element */
              <img src={result.thumbnail} alt="" style={{ width: "100%", borderRadius: 14 }} />}
            <h2 style={{ fontSize: 18, margin: "12px 0 4px" }}>{result.title}</h2>
            <p style={{ margin: 0, opacity: 0.7, fontSize: 14 }}>
              TV-safe MP4 (H.264 + AAC) — TV/LCD par awaaz ke saath chalegi.
            </p>
            <p style={{ fontWeight: 700, margin: "16px 0 8px" }}>3 · Download</p>
            {result.formats.map((f) => (
              <a key={f.label} href={dl(f)} download
                style={{ display: "block", textAlign: "center", padding: 16, marginTop: 10,
                  borderRadius: 14, background: "#F97316", color: "#fff",
                  fontWeight: 700, fontSize: 17, textDecoration: "none" }}>
                ⬇ {f.label}{mb(f.size)}
              </a>
            ))}
            <p style={{ fontSize: 14, opacity: 0.75, marginTop: 14 }}>
              Download Files app mein save hoga. Wahan se Share → Save Video se Photos mein bhi rakh sakte hain.
              Download shuru hone mein kuch seconds lag sakte hain — video aur awaaz jod kar TV-safe file tayyar hoti hai.
            </p>
          </div>
        )}

        <p style={{ fontSize: 13, opacity: 0.65, marginTop: 24, textAlign: "center" }}>
          Sirf public videos, sirf apne personal use ke liye — jo video aapki hai ya jiski permission hai.
          Private, deleted ya blocked videos download nahi hoti.
        </p>
      </section>
    </main>
  );
}
