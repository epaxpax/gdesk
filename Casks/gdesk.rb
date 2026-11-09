cask "gdesk" do
  version "0.2.0"
  sha256 "REPLACE_WITH_SHA256"

  url "https://github.com/OWNER/gdesk/releases/download/v#{version}/GDesk-#{version}.zip"
  name "GDesk"
  desc "Native macOS desktop app for Google Workspace"
  homepage "https://github.com/OWNER/gdesk"

  depends_on macos: ">= :sonoma"

  app "GDesk.app"

  caveats <<~EOS
    GDesk is not notarized. On first launch, right-click the app and choose Open,
    or run: xattr -dr com.apple.quarantine /Applications/GDesk.app
  EOS

  zap trash: [
    "~/Library/Caches/hu.falcsik.gdesk",
    "~/Library/Preferences/hu.falcsik.gdesk.plist",
    "~/Library/WebKit/hu.falcsik.gdesk",
  ]
end
