# GDesk

A lightweight, native macOS desktop app for Google Workspace. Calendar, Gmail, Chat, Meet and Drive
live in one window with a Teams-style sidebar, and a menu bar item shows your next meeting and unread
counts. You can join a meeting with one click.

GDesk is built with Swift, AppKit and WKWebView. It has no Electron and no Chromium, it doesn't need a
Google API key, and no OAuth app is involved.

## Features

- **One window, five apps.** Calendar, Mail, Chat, Meet and Drive share one signed-in session, and
  you switch between them with ⌘1–⌘5.
- **Menu bar item.** It shows today's date, a countdown to the next meeting, and separate unread
  counts for mail and chat. Its menu lists today's and tomorrow's meetings, with one-click join.
- **Meeting alerts.** A native notification arrives 1 minute before a meeting starts, with a **Join**
  button.
- **Message notifications.** New chat messages and new emails show up as native notifications with
  the sender and a preview (for example *"Laci: nem megy a cucc"*).
- **Meet works in the app.** Camera, microphone, background effects and screen sharing all run
  inside GDesk.
- **Smart link routing.** Meet, Calendar, Mail, Chat and Drive links open in the right tab, and other
  links open in your default browser.
- **Global hotkeys.** These work from any app: ⌥⌘M toggles the microphone, ⌥⌘V toggles the camera,
  and ⌥⌘J joins the next meeting.
- **Floating mini call window.** When you switch tabs or close the window during a call, Meet moves
  into a small always-on-top panel.
- **Full-screen meeting reminder.** It is hard to miss, and you can turn it off from the menu bar.
- **In-call mode.** The menu bar shows a red "In a call" indicator. Mail and chat notifications are
  held back during the call, and you get a summary when it ends.
- **Quick actions.** From the menu bar you can start a new email, a new event or an instant meeting,
  or search Drive.
- **Open Google links in GDesk (optional).** GDesk can act as your default browser: Google Workspace
  links open in GDesk, and every other link is passed on to your previous browser. You can also use
  `gdesk://meet.google.com/abc-defg-hij`-style links.
- **English and Hungarian UI.** The app follows your system language. To force a language, run
  `defaults write hu.falcsik.gdesk AppleLanguages -array hu`.
- **Lightweight startup.** Tabs load in priority order, Meet and Drive load only when you open them,
  and the app can start at login so everything stays warm.

## Requirements

- macOS 14.6 or later on Apple Silicon
- Xcode Command Line Tools (`xcode-select --install`). The full Xcode IDE isn't needed.
- For meetings in the menu bar: add your Google account to the macOS **Calendar** app
  (System Settings → Internet Accounts → Google). GDesk reads events through EventKit.

## Install

Download the latest `GDesk-x.y.z.zip` from Releases, unzip it, and move `GDesk.app` to
`/Applications`. GDesk is not notarized, so on first launch right-click the app and choose **Open**.

## Build from source

```sh
./scripts/make-cert.sh   # one-time: creates a local self-signed code-signing identity
./build.sh run           # builds build/GDesk.app and launches it
```

To create a release zip, run `./scripts/release.sh`.

The stable signing identity keeps macOS privacy permissions (camera, microphone, calendar, screen
recording) granted across rebuilds.

## How it works

- Each service runs in its own `WKWebView`. They share the default persistent website data store, so
  you sign in only once.
- The menu bar meetings and alerts come from **EventKit** (the macOS Calendar database), so no Google
  Cloud project or OAuth consent is needed.
- Gmail's unread count comes from the page title. Chat and mail notifications come from a small
  in-page observer that watches the conversation and inbox lists for new unread items.
- Screen sharing in `WKWebView` uses WebKit's private
  `_webView:requestDisplayCapturePermissionForOrigin:…` UI delegate. A future macOS update could
  break it.

## Limitations

- GDesk is not affiliated with or endorsed by Google.
- The in-page observers depend on Google's current web UI and may need updates when Google changes
  it.
- Chat notifications rely on the Chat home list. While a single conversation is open in the Chat
  tab, notifications from other conversations may be missed.

## License

MIT
