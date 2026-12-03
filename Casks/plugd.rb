# New installs use the copy in lncch/homebrew-tap:
#   brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
# This copy stays up to date for people who tapped lncch/plugd before.
# Plugd updates itself after that, so Homebrew leaves updates to the app.
cask "plugd" do
  version "0.3.9"
  sha256 "4743b0be624ac59be99f6375117b0a5781ee3a6c532596d071352ed6da3ff6ba"

  url "https://github.com/lncch/Plugd/releases/download/v#{version}/Plugd.dmg"
  name "Plugd"
  desc "Sets up and opens FORScan, and reads engine codes and live data"
  homepage "https://plugd.almoayyad.dev/"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: :monterey

  app "Plugd.app"

  zap trash: [
    "~/Library/Application Support/Plugd",
    "~/Library/Preferences/dev.almoayyad.plugd.plist",
  ]
end
