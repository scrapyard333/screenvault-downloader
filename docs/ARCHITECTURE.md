# Architecture

ScreenVault is private and personal. It is not designed as a public
downloading service.

## Components

### Web interface (`apps/web`)

- Next.js, React, TypeScript and Tailwind CSS
- Runs locally with the helper, or deployed to Vercel
- Provides the premium interface, quality choices, queue and history views
- Does not download or store video files on Vercel

### Local helper (`apps/helper`)

- Python and FastAPI
- Installed and run on Kian's own device
- Binds to `127.0.0.1` by default
- Uses `yt-dlp` for analysis/downloading and FFmpeg for merging/converting
- Saves files directly to the folder Kian chooses on that laptop

### Shared contracts (`packages/contracts`)

TypeScript types shared by the interface and documented for the helper API:
resolutions, quality modes, media options, queue states and helper status.

## Why not download on Vercel?

Large high-resolution files are a poor fit for serverless functions because of
execution time, temporary storage, bandwidth and datacentre-IP blocking. A
public endpoint would also create abuse, copyright and account-risk problems.
Keeping the work on Kian's own device is faster, free and private.

## Quality strategy

- **TV-compatible MP4:** prefer H.264 (`avc1`) video and AAC (`mp4a`) audio in
  MP4. This is the safest mode for TVs, LCDs and older Dell screens/players.
- **Maximum quality:** allow the highest available stream even when it uses
  VP9/AV1 and MKV. Some older TVs may not play those codecs.
- **Audio only:** extract/convert audio without downloading a video track.
- Resolution choices are maximums: ScreenVault will show the actual formats a
  video provides instead of pretending every size exists.

## Security boundaries

- The helper listens on localhost only.
- Pairing uses a short-lived 6-digit code; the helper stores only a SHA-256 hash of the bearer token.
- The web interface must never expose the helper to the public internet.
- Secrets and downloaded media are excluded from Git.
- Only videos Kian owns or is permitted/licensed to save should be downloaded.
