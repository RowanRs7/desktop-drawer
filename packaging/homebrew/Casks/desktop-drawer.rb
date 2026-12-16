cask "desktop-drawer" do
  version "0.2.0"
  sha256 "2ed138f772dee59bf0b01bc7b74202484460257d20146cb89859230ef5a29fcf"

  url "https://github.com/RowanRs7/desktop-drawer/releases/download/v#{version}/DesktopDrawer-#{version}.dmg"
  name "Desktop Drawer"
  desc "Desktop icon drawer that keeps files visible in Finder"
  homepage "https://github.com/RowanRs7/desktop-drawer"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  app "Desktop Drawer.app"
end
