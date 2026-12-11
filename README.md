# GDesk

[![CI](https://github.com/epaxpax/gdesk/actions/workflows/ci.yml/badge.svg)](https://github.com/epaxpax/gdesk/actions/workflows/ci.yml)
[![CodeQL](https://github.com/epaxpax/gdesk/actions/workflows/codeql.yml/badge.svg)](https://github.com/epaxpax/gdesk/actions/workflows/codeql.yml)
[![Latest release](https://img.shields.io/github/v/release/epaxpax/gdesk)](https://github.com/epaxpax/gdesk/releases/latest)
![Platform: macOS 26+, Apple Silicon](https://img.shields.io/badge/platform-macOS%2026%2B%20%C2%B7%20Apple%20Silicon-black?logo=apple)
![Swift, AppKit](https://img.shields.io/badge/Swift-AppKit-F05138?logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**[Website](https://epaxpax.github.io/gdesk/)** · *Languages: English | [Magyar](README.hu.md)*

GDesk is a lightweight, native macOS app for Google Workspace. Calendar, Gmail, Chat, Meet and Drive
live in one window with a sidebar, and a menu bar item shows your next meeting, a countdown and your
unread chats. Messages arrive as real macOS notifications, meetings are one click away, and calls can
float in a small panel while you keep working.

It is built with Swift, AppKit and WKWebView: no Electron, no Chromium, no Google API key and no OAuth
app.

![The GDesk main window with the sidebar and Google Chat open](docs/images/hero.svg)

<sub>All images in this README are illustrations with fictional data.</sub>

## Features

### One window for Workspace

- **Five apps, one sign-in.** Calendar, Mail, Chat, Meet and Drive share one session, so you sign in
  once. Switch with ⌘1–⌘5 or the sidebar; clicking the active tab again takes it back to its home page.
- **Unread badges** on the sidebar and the Dock icon (mail plus chat).
- **Quick switcher.** ⌘K, or ⌥⌘K from any app, searches your Chat conversations. Unread ones come
  first, ↩ opens a conversation, ⌘↩ opens it in its own window.
- **Conversations in separate windows.** Pop any Chat conversation out into a small floating window
  (⇧⌘O).
- **Zoom** from 67% to 200%, optionally text only, with back, forward and reload in the toolbar.
- **Close a Doc, Sheet or Slides file** with the ✕ button in the toolbar. Back also leaves an edited
  document in one step, and unsaved changes ask before leaving.
- **Chat touch-ups.** Read spaces are dimmed in the sidebar, avatars are a bit larger, and an open
  conversation stays scrolled to the newest message.
- **Chat reconnects after sleep.** When the Mac wakes up, Chat and the popped-out chats reload once
  the network is back, so the "Trying to connect" banner does not stick. Skipped during a call or
  while you are typing.
- **Light on resources.** Only Chat loads at launch; the other tabs load the first time you open
  them. Hidden tabs are put to sleep after a while (Meet sooner, Chat never), and more aggressively
  when macOS reports memory pressure. Tabs with an unsent draft or a running upload are left alone.
- **Native look.** Liquid Glass sidebar on macOS 26, and the window turns dark while you are in a
  Meet call.
- **English and Hungarian UI**, following your system language. You can pick a language for GDesk
  alone in System Settings → General → Language & Region → Applications.
- **Starts at login.** GDesk registers itself as a login item on first launch, so notifications
  keep working. You can turn this off in the GDesk menu (Launch at Login).

### Menu bar

![The GDesk menu bar menu with today's and tomorrow's meetings](docs/images/menubar.svg)

<sub>The menu bar menu: Chat status, today's and tomorrow's meetings, unread counts and quick actions.</sub>

- **Chat icon** with your unread chat count and a coloured dot for your Chat status (green, yellow or red). It works whether
  Google shows Chat in English or Hungarian.
- **Countdown.** From 30 minutes before a meeting the title and the time left appear next to the
  icon, turning orange at 5 minutes and red at 1 minute. During a meeting it shows the time
  remaining, and during a call a red "In a call" indicator.
- **Meetings menu.** Today's meetings and up to six of tomorrow's, with one-click **Join** for
  events that have a Meet link. All-day, cancelled and declined events are skipped.
- **Unread overview.** Mail and Chat unread counts, with the unread Chat conversations listed by name.
- **Chat status.** Set Automatic, Away or Do Not Disturb (30 minutes to 8 hours) without opening Chat.
- **Quick actions.** New email, new event, instant meeting, Drive search.
- **Hide meeting titles** in the menu bar, handy when you share your screen.

### Notifications

![A native macOS notification for a Chat message with a Reply field](docs/images/notification.svg)

<sub>A Chat message as a native notification, with inline Reply.</sub>

- **Chat messages** show up as native notifications with the sender's name, a preview and their
  avatar. **Reply** sends an answer straight from the notification; if that is not possible, the
  conversation opens in GDesk.
- **Meeting chat messages** notify you even during a call, and a red dot appears on Meet's chat
  button so you don't miss them.
- **New email** shows the sender and the subject, without sound.
- **Meeting alerts** arrive 1 minute before the start, with a **Join** button. An optional
  full-screen reminder (on by default) is hard to miss; it is not shown while you are already in a call.
- **Incoming Chat calls** pop up a small panel with **Answer** and **Decline**, and the Mac rings until you pick up. An answered call moves
  into the Meet tab.
- **Download notifications.** Files land in your Downloads folder; files from Chat open in Quick Look.

### Meetings and calls

![The floating mini call panel with mic, camera and leave buttons](docs/images/mini-call.svg)

<sub>The mini call panel stays on top while you work in other apps.</sub>

- **Meet runs inside GDesk**: camera, microphone, background effects and screen sharing. Screen
  sharing uses your display's native resolution at up to 30 fps, tuned for sharp text.
- **Mini call panel.** When you switch tabs, close or minimise the window during a call, Meet moves
  into a small always-on-top panel with mic, camera, leave and expand buttons. Make it bigger, or
  press ⌥⌘D, and it becomes a normal separate window.
- **Participant card.** Hover over someone in a call to see their photo, name and e-mail (taken
  from the meeting invite), with **Email**, **Schedule**, **Chat** and **Copy e-mail** buttons. **Email** opens a
  regular Gmail compose window with the address filled in.
- **Join muted.** By default GDesk turns off your mic and camera on Meet's pre-join screen. Both
  options can be switched off in the menu bar menu.
- **Global hotkeys** from any app: ⌥⌘M mic, ⌥⌘V camera, ⌥⌘J join the next meeting.
- **System mic sync.** If you mute the Mac's input device (for example with a headset button or a
  mute utility), Meet follows it, and unmuting works the same way.
- **In-call notification hold.** During a call, email notifications are held back and you get a
  summary when the call ends. Chat messages still come through. You can turn this off in the menu
  bar menu (Mute Notifications During Calls).
- **Automatic Do Not Disturb.** When a call starts and your Chat status is Automatic, GDesk sets Do
  Not Disturb, and switches it back after the call.
- **No sleep during calls.** The display stays awake while a call is running.

### Links and files

- **Strict link routing.** Meet, Calendar, Mail, Chat, Drive and Docs links open in the right tab.
  Google sign-in and account pages stay in the app. Everything else opens in your default browser,
  and only `http`, `https` and `mailto` links are passed on. Google's `google.com/url?q=` redirect
  wrappers are unwrapped first.
- **Drag and drop files** from Finder into Chat or Meet (up to 50 MB per file); they are attached to
  the message you are writing.
- **Downloads are quarantined** by macOS like Safari downloads, so Gatekeeper checks them before they
  open.
- **Open Google links in GDesk (optional).** GDesk can become your default browser: Workspace links
  open in GDesk and every other link is passed on to your previous browser. You can switch back from
  the same menu item. `gdesk://meet.google.com/abc-defg-hij` style links also work.
- **Status URLs.** `gdesk://status/dnd/60`, `gdesk://status/away` and `gdesk://status/active` set your
  Chat status, for example from Shortcuts.
- **Update check.** About 20 seconds after launch GDesk asks GitHub for the latest release and offers
  a download link if there is a newer version. You can also check from the GDesk menu.

## Requirements

- A Mac with Apple Silicon
- macOS 26 (Tahoe) or later
- A Google account (personal or Workspace)

## Install

With Homebrew:

```sh
brew trust epaxpax/tap
brew install --cask epaxpax/tap/gdesk
```

That's it: the cask removes the download quarantine, so GDesk starts right away.

Or download the latest `GDesk-x.y.z.dmg` from [Releases](https://github.com/epaxpax/gdesk/releases)
and drag `GDesk.app` to `/Applications`.

## First launch and permissions

![The macOS permission prompts GDesk asks for](docs/images/permissions.svg)

<sub>The permission prompts at first launch.</sub>

| Permission | When it is asked | What it is for | If you deny it |
|---|---|---|---|
| Notifications | First launch | Message, meeting and download notifications | No banners. Badges and the menu bar still work. |
| Calendars | First launch | Meetings in the menu bar, alerts, join next meeting | The menu shows **Allow Calendar Access…**, which opens the right settings page. |
| Camera, Microphone | First Meet call | Meet and Chat calls | Others can't see or hear you. Re-enable it in System Settings → Privacy & Security. |
| Screen & System Audio Recording | First screen share | Presenting in Meet | Sharing doesn't work. |

Screen recording is special: macOS doesn't show a simple Allow button. Turn GDesk on in **System
Settings → Privacy & Security → Screen & System Audio Recording**, then quit and reopen GDesk.

Then sign in to Google in any tab; the other tabs use the same session.

## Calendar setup

The menu bar meetings, the meeting alerts and ⌥⌘J don't read the Calendar tab. They read the macOS
Calendar database through EventKit. This is deliberate: GDesk has no Google API key and no OAuth app,
so there is nothing for a Workspace admin to block (many organisations block unverified OAuth apps),
no Google Cloud project, and the meeting list works offline too.

So macOS needs to know your Google calendar:

1. Open **System Settings → Internet Accounts**.
2. Add your Google account and turn on **Calendars**.
3. Your meetings show up in the GDesk menu bar shortly after the first sync.

If GDesk finds no Google calendar, it tells you once with a notification, and the menu bar menu shows
an **Add Your Google Account to Calendar…** item that opens Internet Accounts. Meet links are picked up
from the event URL, location or notes.

## Keyboard shortcuts

| Shortcut | Action | Scope |
|---|---|---|
| ⌥⌘M | Toggle microphone | Global |
| ⌥⌘V | Toggle camera | Global |
| ⌥⌘J | Join the next meeting (with a Meet link, starting within 15 minutes) | Global |
| ⌥⌘K | Quick switcher | Global |
| ⌘1 – ⌘5 | Calendar, Mail, Chat, Meet, Drive | App |
| ⌘K | Quick switcher | App |
| ↩ / ⌘↩ | Open conversation / open it in a window (in the quick switcher) | App |
| ⇧⌘O | Open the current conversation in a window | App |
| ⌥⌘D | Meet in a separate window / back to the mini panel | App |
| ⇧⌘W | Close Meet | App |
| ⌘R | Reload | App |
| ⌘[ / ⌘] | Back / Forward | App |
| ⌘+ / ⌘− / ⌘0 | Zoom in / out / actual size | App |
| ⌃⌘F | Full screen | App |
| ⌘0 | Bring back the main window (from another GDesk window) | App |

Global shortcuts work while another app is in front.

## Privacy

- No crash reporting, no tracking, no server of its own.
- GDesk talks to Google (the web apps themselves, the Gmail unread feed and notification
  avatars) and to the GitHub API for the release check.
- **Anonymous usage statistics are off by default.** About 30 seconds after the first launch GDesk
  asks once whether you want to send them, and never asks again. If you say yes, it sends one
  request a day to [GoatCounter](https://www.goatcounter.com/) with only the app version and the
  macOS version (e.g. `app/0.3.1/macos-26.1`). No account, no name, no hostname, no locale, no
  cookies, no ID that links one day to the next. You can switch it on or off any time with
  **Send Anonymous Usage Statistics** in the menu bar menu.
- The website (GitHub Pages) counts page views with GoatCounter too: no cookies, no personal data.
- Your calendar is read locally through EventKit. Nothing is uploaded.
- Your Google session lives in the app's own WebKit data store on your Mac.
- The system log (`log stream`) marks message content, names and file names as private, so they
  don't show up in plain logs.

## Build from source

You need Xcode Command Line Tools (`xcode-select --install`); the full Xcode isn't required.

```sh
./scripts/make-cert.sh
./build.sh run
```

`make-cert.sh` runs once and creates a local self-signed code-signing identity called "GDesk Dev".
A stable identity keeps the macOS permissions (camera, microphone, calendar, screen recording)
granted across rebuilds. `./build.sh` builds `build/GDesk.app`; with `run` it also launches it.

To run the checks that CI runs (embedded JavaScript syntax, ad-hoc signed build):

```sh
python3 -I tests/check_js.py
GDESK_SIGN_IDENTITY=- ./build.sh
```

Pull requests also run CodeQL and a guard: a gitleaks secret scan, GitHub noreply addresses in the
commit metadata, and a README update (both languages) whenever `Sources/` changes. If nothing
user-visible changed, add the `no-readme` label. Security issues: see [SECURITY.md](SECURITY.md).

To make a release, run `./scripts/release.sh`. It takes the version from `Resources/Info.plist`,
builds the app, creates `dist/GDesk-<version>.zip` and `dist/GDesk-<version>.dmg`, and updates the
version and SHA-256 of the cask in a sibling `homebrew-tap` checkout (`Casks/gdesk.rb`, override the path with
`GDESK_TAP`).

## How it works

- Each service runs in its own `WKWebView`. They share the default persistent website data store,
  so one sign-in covers all of them.
- Chat notifications come from Chat itself: GDesk replaces the page's Web Notification API and turns
  each notification into a native one. Small in-page observers watch the Chat sidebar for unread
  conversations, meeting chats and your status.
- Mail notifications and the Mail badge come from Gmail's Atom feed, polled every minute with your
  existing session, so they work even while the Mail tab is asleep.
- Call state is detected from WebRTC connections in Meet and Chat; mic and camera are toggled by
  clicking Meet's own buttons.
- Menu bar meetings and alerts come from EventKit, as described above.
- In-page scripts can send messages to the app only from `https` pages on `google.com` hosts, and
  camera and microphone are granted automatically only to Meet, Chat and Gmail.

## Limitations

- **Private WebKit API.** Screen sharing in `WKWebView` uses WebKit's private
  `_webView:requestDisplayCapturePermissionForOrigin:…` delegate method. A future macOS update could
  break it.
- **Google can change its UI.** The in-page observers rely on the current Chat, Gmail and Meet pages.
  When Google changes them, notifications, the red dot, status sync or the join-muted options may stop
  working until GDesk is updated.
- **Not notarized.** The Homebrew install handles this; with the DMG macOS asks once before the first
  launch.
- Only the first signed-in Google account (`/u/0/`) is used.

## Disclaimer

GDesk is an independent open-source project. It is not affiliated with, endorsed by or sponsored by
Google LLC. Google, Google Workspace, Gmail, Google Calendar, Google Chat, Google Meet and Google Drive
are trademarks of Google LLC. macOS is a trademark of Apple Inc.

## License

MIT © 2026 Viktor Falcsik. See [LICENSE](LICENSE).
