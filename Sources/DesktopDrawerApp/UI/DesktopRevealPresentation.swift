import AppKit
import ImageIO
import DesktopDrawerCore

/// Only wallpaper is drawn here. Removing a mask exposes Finder's own icon and
/// label, including thumbnails, wrapped names, tags and selection state.
@MainActor
final class DesktopRevealPresentation: DesktopSurfaceControlling {
    private var windows: [NSPanel] = []
    private var tiles: [(order: Int, layer: CALayer)] = []
    private var generation = 0

    func cover(at positions: [CGPoint]) throws {
        if positions.isEmpty { clear(); return }
        guard prepare(at: positions) else {
            throw NSError(domain: "DesktopDrawer.Display", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "无法读取当前静态壁纸。请在系统设置中选择可读取的静态图片壁纸后重试。"
            ])
        }
        for window in windows { window.ignoresMouseEvents = false }
    }

    func uncover() async { await finish() }

    func prepare(at positions: [CGPoint]) -> Bool {
        clear()
        guard !positions.isEmpty else { return false }
        let ordered = positions.sorted { $0.y == $1.y ? $0.x < $1.x : $0.y < $1.y }
        let height = CGDisplayBounds(CGMainDisplayID()).height
        var groups: [NSScreen: [(Int, CGPoint)]] = [:]
        for (i, p) in ordered.enumerated() {
            let global = CGPoint(x: p.x, y: height - p.y)
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(global) }) else { return false }
            groups[screen, default: []].append((i, CGPoint(x: global.x - screen.frame.minX,
                                                           y: global.y - screen.frame.minY)))
        }

        let desktop = UserDefaults.standard.persistentDomain(forName: "com.apple.finder")?["DesktopViewSettings"] as? [String: Any]
        let options = desktop?["IconViewSettings"] as? [String: Any]
        let size = CGFloat(options?["iconSize"] as? Double ?? 64)
        let line = CGFloat(options?["textSize"] as? Double ?? 12) + 4
        let below = options?["labelOnBottom"] as? Bool ?? true
        // Account for wrapped names and Finder's shadow as well as the image.
        let footprint = below
            ? CGRect(x: -max(size/2+22, 55), y: -size/2-3*line-8,
                     width: max(size+44, 110), height: size+3*line+16)
            : CGRect(x: -size/2-8, y: -size/2-9, width: size+200, height: size+18)

        // A system panel opening zoom would briefly project the wallpaper's own
        // lettering at the wrong coordinates. Only the final uncover is animated.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit(); CATransaction.flush() }
        for (screen, group) in groups {
            let bounds = CGRect(origin: .zero, size: screen.frame.size)
            guard let wallpaper = wallpaperLayer(for: screen) else { clear(); return false }
            let mask = CALayer()
            mask.frame = bounds
            wallpaper.mask = mask
            // Adjacent masks must not obscure an icon whose turn has already come.
            // Split only intersecting cells at the bisector of their visual centers.
            let cells = group.map { footprint.offsetBy(dx: $0.1.x, dy: $0.1.y) }
            for i in group.indices {
                let cell = cells[i]
                var polygon = [CGPoint(x: cell.minX, y: cell.minY), CGPoint(x: cell.maxX, y: cell.minY),
                               CGPoint(x: cell.maxX, y: cell.maxY), CGPoint(x: cell.minX, y: cell.maxY)]
                for j in group.indices where i != j && cell.intersects(cells[j]) {
                    let dx = cells[j].midX-cell.midX, dy = cells[j].midY-cell.midY
                    guard dx != 0 || dy != 0 else { clear(); return false }
                    let mid = CGPoint(x: cell.midX + dx/2, y: cell.midY + dy/2)
                    polygon = clip(polygon) { ($0.x-mid.x)*dx + ($0.y-mid.y)*dy }
                }
                guard let first = polygon.first else { clear(); return false }
                let path = CGMutablePath()
                func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - cell.minX, y: p.y - cell.minY) }
                path.move(to: local(first))
                for p in polygon.dropFirst() { path.addLine(to: local(p)) }
                path.closeSubpath()
                let tile = CAShapeLayer()
                tile.frame = cell
                tile.contentsScale = screen.backingScaleFactor
                tile.path = path
                tile.fillColor = NSColor.white.cgColor
                mask.addSublayer(tile)
                tiles.append((group[i].0, tile))
            }
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.animationBehavior = .none
            panel.setFrame(screen.frame, display: false)
            panel.title = "Desktop Drawer Reveal"
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            let surface = NSView(frame: bounds)
            surface.layer = wallpaper
            surface.wantsLayer = true
            panel.contentView = surface
            windows.append(panel)
        }
        tiles.sort { $0.order < $1.order }
        for window in windows { window.orderFrontRegardless(); window.displayIfNeeded() }
        return true
    }

    /// Clip a convex polygon to the side of a bisector containing this cell.
    private func clip(_ polygon: [CGPoint], distance: (CGPoint) -> CGFloat) -> [CGPoint] {
        guard var a = polygon.last else { return [] }
        var result: [CGPoint] = []
        for b in polygon {
            let da = distance(a), db = distance(b)
            if (da <= 0) != (db <= 0) {
                let t = da / (da-db)
                result.append(CGPoint(x: a.x+t*(b.x-a.x), y: a.y+t*(b.y-a.y)))
            }
            if db <= 0 { result.append(b) }
            a = b
        }
        return result
    }

    private func wallpaperLayer(for screen: NSScreen) -> CALayer? {
        let workspace = NSWorkspace.shared
        guard let url = workspace.desktopImageURL(for: screen), url.isFileURL,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) == 1 else { return nil }
        let opts = workspace.desktopImageOptions(for: screen) ?? [:]
        let scaling = (opts[.imageScaling] as? NSNumber).flatMap { NSImageScaling(rawValue: $0.uintValue) }
            ?? .scaleProportionallyUpOrDown
        let scale = screen.backingScaleFactor
        let limit = max(screen.frame.width, screen.frame.height) * scale
        let decode = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: limit] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, decode) else { return nil }
        let layer = CALayer()
        layer.frame = CGRect(origin: .zero, size: screen.frame.size)
        layer.contentsScale = scale
        layer.contents = image
        layer.masksToBounds = true
        switch scaling {
        case .scaleAxesIndependently: layer.contentsGravity = .resize
        case .scaleProportionallyUpOrDown:
            layer.contentsGravity = (opts[.allowClipping] as? Bool ?? false) ? .resizeAspectFill : .resizeAspect
        default: return nil  // Centered, unscaled images depend on Finder's source DPI.
        }
        layer.backgroundColor = (opts[.fillColor] as? NSColor ?? .black).cgColor
        return layer
    }

    func finish() async {
        guard !tiles.isEmpty else { return }
        let token = generation
        defer { if generation == token { clear() } }
        guard generation == token else { return }
        let start = CACurrentMediaTime()
        let step = min(0.075, 1.4 / Double(max(1, tiles.count-1)))
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.001 : 0.09
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, tile) in tiles {
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 1
            animation.toValue = 0
            animation.beginTime = tile.convertTime(start + Double(index)*step, from: nil)
            animation.duration = duration
            animation.fillMode = .backwards
            tile.opacity = 0
            tile.add(animation, forKey: "uncover")
        }
        CATransaction.commit()
        let span = Double(tiles.count-1)*step + duration
        try? await Task.sleep(for: .seconds(span + 0.03))
    }

    func clear() {
        generation &+= 1
        for window in windows { window.orderOut(nil) }
        windows.removeAll()
        tiles.removeAll()
    }
}
