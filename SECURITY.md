# Security Policy

## Reporting a vulnerability

Please report security issues **privately** through GitHub's
[private vulnerability reporting](https://github.com/epaxpax/gdesk/security/advisories/new)
instead of opening a public issue.

This is a small, single-maintainer project, so please allow a few days for a first
response. If a report is valid, the fix ships in the next release and you are credited
in the advisory unless you ask otherwise.

## Supported versions

Only the latest release receives fixes. There are no maintenance branches.

## Scope

GDesk has no server component. It talks only to Google's own sites and to the GitHub
releases API for update checks. The areas most worth scrutiny are:

- **The bridge between web pages and the app.** In-page scripts post messages to the app
  through WebKit message handlers. Messages are accepted only from `https` pages on
  `google.com` hosts.
- **Camera, microphone and screen capture.** Camera and microphone are granted
  automatically only to Meet, Chat and Gmail; other origins get a prompt. Screen sharing
  is allowed only for `meet.google.com`.
- **Navigation and links.** Which URLs stay inside GDesk and which open in the default
  browser, including links GDesk receives as the handler for Google URLs.
- **The Google session.** Cookies and site data live in the app's own WebKit data store
  on your Mac. GDesk does not store passwords or tokens of its own.
- **Update check.** GDesk reads the latest release from the GitHub API and only offers to
  open the download page. It does not download or install anything by itself.

## Not vulnerabilities

- **The app is self-signed, not notarized.** Gatekeeper warns on first launch of the DMG,
  and `spctl` rejects the bundle. This is a known consequence of shipping without a paid
  Apple Developer account; it is documented in the README. The Homebrew cask removes the
  quarantine flag.
- **Anything Google's web apps do.** GDesk shows Calendar, Gmail, Chat, Meet and Drive as
  they are. Report issues in those services to Google.
- **Breakage after a Google or macOS update.** The in-page observers and the private WebKit
  screen-sharing API can stop working when Google or Apple changes them. That is a bug,
  not a security issue; please open a normal issue.
