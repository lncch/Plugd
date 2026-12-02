# Install with:
#   brew tap lncch/plugd https://github.com/lncch/Plugd
#   brew trust lncch/plugd        (newer Homebrew asks for this once)
#   brew install --cask plugd
# Plugd updates itself after that, so Homebrew leaves updates to the app.
cask "plugd" do
  version "0.3.8"
  sha256 "586bfd57763df052baf68302c6b72d92dd799928ce44df4bf3f4308727ab9213"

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
