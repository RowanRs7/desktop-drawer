cask "desktop-drawer" do
  version "0.2.1"
  sha256 "c2ab31464dbd33cbeccf2469258b56056487a48225dad167d40dc9a3fdd9bcc7"

  url "https://github.com/RowanRs7/desktop-drawer/releases/download/v#{version}/DesktopDrawer-#{version}.dmg"
  name "Desktop Drawer"
  desc "Desktop icon drawer that keeps files visible in Finder"
  homepage "https://github.com/RowanRs7/desktop-drawer"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Desktop Drawer.app"
end
