# Troubleshooting

## “Helper is offline”

- Make sure the ScreenVault helper window is still open.
- Start ScreenVault again with the desktop shortcut or start script.
- Click **Check again** in the interface.
- The helper address is `http://127.0.0.1:8765`. Opening it should show the
  ScreenVault Helper page.

## The pairing code does not work

- Codes expire after 10 minutes and stop working after five wrong tries.
- Restart the helper to get a fresh code.
- Type only the six digits, with no spaces.

## Analysis or download says unavailable/private

The video may be private, removed, age-restricted, region-blocked or require
sign-in. ScreenVault does not bypass access controls. Try a video you own or
have permission to save.

## The file will not play on my TV

Download it again with **TV-compatible MP4**. Maximum-quality files can use
VP9/AV1 video that older TVs and screens cannot play.

## Where did my file go?

Check **Downloads → ScreenVault**, or use **Open folder** on the finished
download. You can change the folder in Settings.

## Pause, resume and partial files

Pausing keeps a partial `.part` file in the download folder so resume can
continue. Cancelling stops the job; retrying can still reuse a partial file
when YouTube allows it.

## Update check cannot confirm a new version

The repository is private, so GitHub may not let the helper read releases
without sign-in. ScreenVault reports that honestly instead of guessing. Check
GitHub Releases yourself while signed in.

## Vercel page cannot reach the helper

Browsers can block an HTTPS page from calling a local `http://127.0.0.1`
helper. Use the all-in-one desktop start instead, and never expose the helper
to the public internet.
