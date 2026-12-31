import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  // The title bar is hidden and Flutter draws its own tab bar in its place, so
  // the traffic lights are moved to sit vertically centred in that bar. Zero
  // height keeps AppKit's native layout (e.g. windows without a tab bar).
  private var trafficLightBarHeight: CGFloat = 0
  private var trafficLightLeading: CGFloat = 0
  private var glassBackground: NSVisualEffectView?
  private var cleanerVolumeEvents: CleanerVolumeEvents?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    LocalAiRuntimeChannel.register(with: flutterViewController.engine.binaryMessenger)
    FolderOpenChannel.register(with: flutterViewController.engine.binaryMessenger)
    let volumeEvents = CleanerVolumeEvents()
    cleanerVolumeEvents = volumeEvents
    FlutterEventChannel(
      name: "cb_file_manager/cleaner_volumes",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setStreamHandler(volumeEvents)

    let channel = FlutterMethodChannel(
      name: "cb_file_manager/macos_window",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "folderDefaultStatus":
        result(FolderDefaults.status())
      case "setFolderDefault":
        FolderDefaults.change(restore: false, result: result)
      case "restoreFolderDefault":
        FolderDefaults.change(restore: true, result: result)
      case "openCleanerTrash":
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
        result(NSWorkspace.shared.open(url))
      case "getCleanerVolumes":
        DispatchQueue.global(qos: .utility).async {
          let manager = FileManager.default
          let data = "/System/Volumes/Data"
          let primary = URL(fileURLWithPath: manager.fileExists(atPath: data) ? data : "/", isDirectory: true)
          let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey, .volumeIsLocalKey]
          let mounted = manager.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: []) ?? []
          var seen = Set<String>()
          let rows: [[String: Any]] = ([primary] + mounted.filter { $0.path.hasPrefix("/Volumes/") }).compactMap { url in
            let path = url.resolvingSymlinksInPath().standardizedFileURL.path
            // /Volumes/Macintosh HD can be an alias for the system volume.
            guard !(path == "/" && primary.path != "/"),
              seen.insert(path).inserted else { return nil }
            let values = try? url.resourceValues(forKeys: keys)
            guard values?.volumeIsLocal != false else { return nil }
            // Read-only volumes (for example NTFS) can still be scanned.
            // Missing capacity metadata must not hide a mounted disk either.
            return ["path": path, "label": values?.volumeName ?? url.lastPathComponent,
              "totalBytes": values?.volumeTotalCapacity ?? 0,
              "freeBytes": values?.volumeAvailableCapacity ?? 0]
          }
          DispatchQueue.main.async { result(rows) }
        }
      case "getMountedVolumes":
        // What Finder lists: hidden mounts (Recovery, Preboot, simulator
        // runtimes) stay out and the boot volume is `/` itself.
        DispatchQueue.global(qos: .utility).async {
          let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey, .volumeLocalizedFormatDescriptionKey,
            .volumeIsRootFileSystemKey, .volumeIsLocalKey, .volumeIsInternalKey,
            .volumeIsRemovableKey, .volumeIsEjectableKey]
          let mounted = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
          var seen = Set<String>()
          let rows: [[String: Any]] = mounted.compactMap { url in
            let path = url.resolvingSymlinksInPath().standardizedFileURL.path
            guard seen.insert(path).inserted else { return nil }
            let values = try? url.resourceValues(forKeys: Set(keys))
            return ["path": path, "label": values?.volumeName ?? url.lastPathComponent,
              "filesystem": values?.volumeLocalizedFormatDescription ?? "",
              "totalBytes": values?.volumeTotalCapacity ?? 0,
              "freeBytes": values?.volumeAvailableCapacity ?? 0,
              "isRoot": values?.volumeIsRootFileSystem ?? (path == "/"),
              "isLocal": values?.volumeIsLocal ?? true,
              "isInternal": values?.volumeIsInternal ?? false,
              "isRemovable": values?.volumeIsRemovable ?? false,
              "isEjectable": values?.volumeIsEjectable ?? false]
          }
          DispatchQueue.main.async { result(rows) }
        }
      case "trashCleanerItems":
        let args = call.arguments as? [String: Any]
        let paths = args?["paths"] as? [String] ?? []
        // The user is waiting on this. At .utility, trashItem in iCloud/File
        // Provider folders (Desktop, Documents) took ~0.5-0.9 s per item, so
        // a 64-item batch looked frozen for over a minute.
        DispatchQueue.global(qos: .userInitiated).async {
          let rows: [[String: Any]] = paths.map { path in
            guard path.hasPrefix("/"), path != "/",
              !path.split(separator: "/").contains("..") else {
              return ["path": path, "error": "Invalid Trash target"]
            }
            do {
              try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
              return ["path": path]
            } catch {
              return ["path": path, "error": error.localizedDescription]
            }
          }
          DispatchQueue.main.async { result(rows) }
        }
      case "cleanerAppIcon":
        // The Finder icon of an app bundle (or any file), as PNG bytes.
        let args = call.arguments as? [String: Any]
        let path = args?["path"] as? String ?? ""
        let pixels = max(16, min((args?["size"] as? NSNumber)?.intValue ?? 64, 512))
        DispatchQueue.global(qos: .userInitiated).async {
          let png = Self.iconPng(path: path, pixels: pixels)
          DispatchQueue.main.async {
            result(png.map { FlutterStandardTypedData(bytes: $0) })
          }
        }
      case "getSidebarUserFolders":
        result(self.sidebarUserFolders())
      case "setGlassBackground":
        let args = call.arguments as? [String: Any]
        self.setGlassBackground(
          enabled: args?["enabled"] as? Bool ?? false,
          dark: args?["dark"] as? Bool ?? false,
          strength: args?["strength"] as? Double ?? 1,
          controller: flutterViewController)
        result(nil)
      case "setTrafficLightLayout":
        let args = call.arguments as? [String: Any]
        self.trafficLightBarHeight = CGFloat(
          (args?["barHeight"] as? NSNumber)?.doubleValue ?? 0)
        self.trafficLightLeading = CGFloat(
          (args?["leading"] as? NSNumber)?.doubleValue ?? 0)
        // Report where the buttons end so Flutter can reserve exactly that.
        result(self.layoutTrafficLights())
      case "showFullDiskAccessHelper":
        let args = call.arguments as? [String: Any]
        if FullDiskAccessHelperPanel.usesGuidedGrant {
          FullDiskAccessHelperPanel.show(
            title: args?["guideTitle"] as? String ?? "",
            steps: args?["guideSteps"] as? [String] ?? [])
        } else {
          FullDiskAccessHelperPanel.show(
            title: args?["dragTitle"] as? String ?? "",
            message: args?["dragMessage"] as? String ?? "")
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // AppKit lays the title bar out again on these, dropping the custom position.
    for name in [
      NSWindow.didResizeNotification,
      NSWindow.didEndLiveResizeNotification,
      NSWindow.didEnterFullScreenNotification,
      NSWindow.didExitFullScreenNotification,
      NSWindow.didBecomeKeyNotification,
      NSWindow.didResignKeyNotification,
    ] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(windowLayoutChanged(_:)), name: name, object: self)
    }

    super.awakeFromNib()
  }

  /// Draws the file's icon into a square bitmap. Nil when nothing exists
  /// at [path] or the bitmap cannot be made.
  static func iconPng(path: String, pixels: Int) -> Data? {
    guard !path.isEmpty, FileManager.default.fileExists(atPath: path),
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    let icon = NSWorkspace.shared.icon(forFile: path)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    icon.draw(
      in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
      from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
  }

  private func sidebarUserFolders() -> [[String: String]] {
    let manager = FileManager.default
    var folders: [[String: String]] = []
    func add(_ kind: String, _ url: URL?) {
      guard let url = url else { return }
      var directory: ObjCBool = false
      guard manager.fileExists(atPath: url.path, isDirectory: &directory),
        directory.boolValue else { return }
      folders.append(["kind": kind, "path": url.standardizedFileURL.path])
    }
    add("applications", manager.urls(for: .applicationDirectory, in: .localDomainMask).first)
    add("desktop", manager.urls(for: .desktopDirectory, in: .userDomainMask).first)
    add("documents", manager.urls(for: .documentDirectory, in: .userDomainMask).first)
    add("downloads", manager.urls(for: .downloadsDirectory, in: .userDomainMask).first)
    add("home", manager.homeDirectoryForCurrentUser)
    add("pictures", manager.urls(for: .picturesDirectory, in: .userDomainMask).first)
    add("music", manager.urls(for: .musicDirectory, in: .userDomainMask).first)
    add("movies", manager.urls(for: .moviesDirectory, in: .userDomainMask).first)
    return folders
  }

  private func setGlassBackground(
    enabled: Bool, dark: Bool, strength: Double, controller: FlutterViewController
  ) {
    appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    if !enabled {
      glassBackground?.removeFromSuperview()
      glassBackground = nil
      isOpaque = true
      backgroundColor = .windowBackgroundColor
      controller.backgroundColor = .windowBackgroundColor
      return
    }
    guard let content = contentView,
      let frameView = content.superview else { return }
    let background = glassBackground ?? WindowGlassBackdrop(frame: content.frame)
    background.autoresizingMask = [.width, .height]
    background.material = .underWindowBackground
    background.blendingMode = .behindWindow
    background.state = .followsWindowActiveState
    // AppKit owns the blur kernel. Vary the material's contribution together
    // with Flutter's tint and content blur; never use private blur APIs.
    background.alphaValue = CGFloat(min(max(strength.isFinite ? strength / 2 : 0.5, 0), 1))
    // Keep the Flutter view controller as the window's content controller:
    // plugins depend on it, and the backdrop must sit below Flutter's layer.
    if background.superview !== frameView {
      frameView.addSubview(background, positioned: .below, relativeTo: content)
    }
    background.frame = content.frame
    glassBackground = background
    isOpaque = false
    backgroundColor = .clear
    controller.backgroundColor = .clear
  }

  @objc private func windowLayoutChanged(_ notification: Notification) {
    layoutTrafficLights()
    if let background = glassBackground, let content = contentView,
      let frameView = content.superview {
      if background.superview !== frameView {
        frameView.addSubview(background, positioned: .below, relativeTo: content)
      }
      background.frame = content.frame
    }
  }

  /// Returns the zoom button's right edge in window points, or nil when the
  /// native layout is in charge.
  @discardableResult
  private func layoutTrafficLights() -> Double? {
    guard trafficLightBarHeight > 0,
      !styleMask.contains(.fullScreen),
      let close = standardWindowButton(.closeButton),
      let miniaturize = standardWindowButton(.miniaturizeButton),
      let zoom = standardWindowButton(.zoomButton),
      let titlebarView = close.superview,
      let containerView = titlebarView.superview
    else { return nil }

    var containerFrame = containerView.frame
    containerFrame.size.height = trafficLightBarHeight
    containerFrame.origin.y = frame.height - trafficLightBarHeight
    containerView.frame = containerFrame

    let spacing = miniaturize.frame.minX - close.frame.minX
    for (index, button) in [close, miniaturize, zoom].enumerated() {
      button.setFrameOrigin(
        NSPoint(
          x: trafficLightLeading + CGFloat(index) * spacing,
          y: (titlebarView.bounds.height - button.frame.height) / 2))
    }
    return Double(zoom.convert(zoom.bounds, to: nil).maxX)
  }
}

/// Mount events are scoped to Flutter listeners and delivered on the UI thread.
private final class CleanerVolumeEvents: NSObject, FlutterStreamHandler {
  private var observers: [NSObjectProtocol] = []

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    removeObservers()
    let center = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
      NSWorkspace.didRenameVolumeNotification] {
      observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
        events("changed")
      })
    }
    // Refresh after registration so a mount during initial loading is not lost.
    events("changed")
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    removeObservers()
    return nil
  }

  private func removeObservers() {
    let center = NSWorkspace.shared.notificationCenter
    for observer in observers { center.removeObserver(observer) }
    observers.removeAll()
  }

  deinit { removeObservers() }
}

/// Decorative window material stays outside Flutter's platform-view hierarchy
/// and can never become the mouse target, including during window relayout.
private final class WindowGlassBackdrop: NSVisualEffectView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Floating card shown beside System Settings while the user grants Full Disk
/// Access. macOS lets no app add itself to that list. Before 27.3 the card
/// holds the app's icon for the user to drag in; from 27.3 the list takes no
/// drops, so it spells out the steps instead. It follows the Settings windows
/// and closes once access is granted or Settings quits.
final class FullDiskAccessHelperPanel: NSPanel {
  private static var current: FullDiskAccessHelperPanel?
  private static let settingsBundleId = "com.apple.systempreferences"
  private static let width: CGFloat = 280
  private static let bodyFont = NSFont.systemFont(ofSize: 12)

  private var watchTimer: Timer?
  private var sawSettings = false
  private var ticks = 0
  private var placedAt: NSPoint?

  /// macOS 27.3 or later. The Darwin release matches from macOS 27 on (26 was
  /// Darwin 25), and unlike ProcessInfo it is never masked for apps built with
  /// an older SDK.
  static var usesGuidedGrant: Bool {
    var size = 0
    sysctlbyname("kern.osrelease", nil, &size, nil, 0)
    guard size > 0 else { return false }
    var release = [CChar](repeating: 0, count: size)
    sysctlbyname("kern.osrelease", &release, &size, nil, 0)
    return String(cString: release).compare("27.3", options: .numeric) != .orderedAscending
  }

  static func show(title: String, message: String) {
    let label = NSTextField(wrappingLabelWithString: message)
    label.font = bodyFont
    label.textColor = .secondaryLabelColor
    label.alignment = .center
    present(title: title, body: [label])
  }

  static func show(title: String, steps: [String]) {
    let indent = NSMutableParagraphStyle()
    indent.headIndent = 18
    indent.tabStops = [NSTextTab(textAlignment: .left, location: 18)]
    present(title: title, body: steps.enumerated().map { index, step in
      let label = NSTextField(wrappingLabelWithString: "")
      label.attributedStringValue = NSAttributedString(
        string: "\(index + 1).\t\(step)",
        attributes: [
          .font: bodyFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: indent,
        ])
      return label
    })
  }

  private static func present(title: String, body: [NSTextField]) {
    current?.close()
    let panel = FullDiskAccessHelperPanel(title: title, body: body)
    current = panel
    panel.startWatching()
  }

  private init(title: String, body: [NSTextField]) {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 190),
      styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView],
      backing: .buffered, defer: false)
    isFloatingPanel = true
    level = .floating
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isMovableByWindowBackground = true
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    let background = NSVisualEffectView()
    background.material = .popover
    background.state = .active

    let icon = AppIconDragView()
    icon.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      icon.widthAnchor.constraint(equalToConstant: 64),
      icon.heightAnchor.constraint(equalToConstant: 64),
    ])

    let titleLabel = NSTextField(wrappingLabelWithString: title)
    titleLabel.font = .boldSystemFont(ofSize: 13)
    titleLabel.alignment = .center

    let stack = NSStackView(views: [icon, titleLabel] + body)
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 8
    stack.translatesAutoresizingMaskIntoConstraints = false
    background.addSubview(stack)
    let textWidth = Self.width - 40
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 20),
      stack.widthAnchor.constraint(equalToConstant: textWidth),
      stack.topAnchor.constraint(equalTo: background.topAnchor, constant: 28),
      stack.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -20),
    ])
    for label in [titleLabel] + body {
      label.preferredMaxLayoutWidth = textWidth
      label.widthAnchor.constraint(equalToConstant: textWidth).isActive = true
    }
    contentView = background
    setContentSize(NSSize(width: Self.width, height: background.fittingSize.height))
  }

  override func close() {
    watchTimer?.invalidate()
    watchTimer = nil
    if Self.current === self { Self.current = nil }
    super.close()
  }

  private func startWatching() {
    watchTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
      self?.tick()
    }
    tick()
  }

  private func tick() {
    ticks += 1
    if Self.hasFullDiskAccess() {
      close()
      return
    }
    guard
      let settings = NSRunningApplication.runningApplications(
        withBundleIdentifier: Self.settingsBundleId
      ).first
    else {
      // Settings is still launching, or the user quit it.
      if sawSettings || ticks > 25 { close() }
      return
    }
    sawSettings = true
    let windows = Self.windowFrames(of: settings.processIdentifier)
    guard !windows.isEmpty else { return }
    // Move only when Settings did, so the user can drag the card elsewhere.
    let origin = origin(beside: windows)
    if origin != placedAt {
      placedAt = origin
      setFrameOrigin(origin)
    }
    if !isVisible { orderFrontRegardless() }
  }

  /// The first spot around the Settings [windows] (front to back) that is on
  /// screen and leaves the front one, often an open panel, uncovered.
  private func origin(beside windows: [NSRect]) -> NSPoint {
    let front = windows[0]
    let all = windows.reduce(front) { $0.union($1) }
    let screen =
      NSScreen.screens.first { $0.frame.intersects(front) }?.visibleFrame
      ?? NSScreen.main?.visibleFrame ?? front
    let gap: CGFloat = 12
    let y = min(max(all.midY - frame.height / 2, screen.minY), screen.maxY - frame.height)
    let corner = screen.maxX - frame.width - gap
    let spots = [
      NSPoint(x: all.maxX + gap, y: y),
      NSPoint(x: all.minX - gap - frame.width, y: y),
      NSPoint(x: front.maxX + gap, y: y),
      NSPoint(x: front.minX - gap - frame.width, y: y),
      NSPoint(x: corner, y: front.minY - gap - frame.height),
      NSPoint(x: corner, y: front.maxY + gap),
    ]
    return spots.first {
      let spot = NSRect(origin: $0, size: frame.size)
      return screen.contains(spot) && !spot.intersects(front)
    } ?? NSPoint(x: corner, y: screen.minY + gap)
  }

  /// Frames of the Settings windows in Cocoa screen coordinates, front to
  /// back, including its modal open panel. Window bounds are readable without
  /// Screen Recording permission (titles are not).
  private static func windowFrames(of pid: pid_t) -> [NSRect] {
    guard
      let infos = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]],
      let primaryHeight = NSScreen.screens.first?.frame.height
    else { return [] }
    let levels = 0...Int(CGWindowLevelForKey(.modalPanelWindow))
    return infos.compactMap { info in
      guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
        let level = info[kCGWindowLayer as String] as? Int, levels.contains(level),
        let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        let rect = CGRect(dictionaryRepresentation: bounds),
        rect.width > 200
      else { return nil }
      // CoreGraphics measures from the top of the primary screen, Cocoa from the bottom.
      return NSRect(
        x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
  }

  /// Same probe as PermissionStateService on the Dart side.
  private static func hasFullDiskAccess() -> Bool {
    guard
      let handle = FileHandle(
        forReadingAtPath: "/Library/Application Support/com.apple.TCC/TCC.db")
    else { return false }
    handle.closeFile()
    return true
  }
}

/// The app icon, draggable as the app bundle's file URL, which is what the
/// Full Disk Access list accepts.
private final class AppIconDragView: NSView, NSDraggingSource {
  private let icon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)

  override func draw(_ dirtyRect: NSRect) {
    icon.draw(in: bounds)
  }

  // The panel never activates the app, so the first click must start the drag.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .openHand)
  }

  override func mouseDragged(with event: NSEvent) {
    let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
    item.setDraggingFrame(bounds, contents: icon)
    beginDraggingSession(with: [item], event: event, source: self)
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    [.copy, .link, .generic]
  }
}
