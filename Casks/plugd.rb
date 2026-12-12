# New installs use the copy in lncch/homebrew-tap:
#   brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
# This copy stays up to date for people who tapped lncch/plugd before.
# Plugd updates itself after that, so Homebrew leaves updates to the app.
cask "plugd" do
  version "0.4.1"
  sha256 "1ea0f84bbe1728a5161b0bf6401d46af5e021bd0ce6fa659c27a9e5fe2f681df"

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
