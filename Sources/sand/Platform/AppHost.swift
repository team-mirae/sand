import AppKit
import MetalKit

/// Window settings. Set ``Configuration/window`` to run with a window.
public struct WindowConfiguration: Sendable {
    public var width: Int
    public var height: Int
    public var title: String?
    public var isResizable: Bool

    public init(width: Int = 1280, height: Int = 800, title: String? = nil, isResizable: Bool = true) {
        self.width = width
        self.height = height
        self.title = title
        self.isResizable = isResizable
    }
}

/// The view that receives input and is drawn into.
final class SandView: MTKView {
    weak var input: Input?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func location(_ event: NSEvent) -> Vector2 {
        let p = convert(event.locationInWindow, from: nil)
        return Vector2(Float(p.x), Float(p.y))
    }

    override func mouseDown(with event: NSEvent) { input?.buttonDown(.left, at: location(event)) }
    override func mouseUp(with event: NSEvent) { input?.buttonUp(.left, at: location(event)) }
    override func rightMouseDown(with event: NSEvent) { input?.buttonDown(.right, at: location(event)) }
    override func rightMouseUp(with event: NSEvent) { input?.buttonUp(.right, at: location(event)) }
    override func otherMouseDown(with event: NSEvent) { input?.buttonDown(.other, at: location(event)) }
    override func otherMouseUp(with event: NSEvent) { input?.buttonUp(.other, at: location(event)) }
    override func mouseMoved(with event: NSEvent) { input?.mouseMoved(to: location(event)) }
    override func mouseDragged(with event: NSEvent) { input?.mouseMoved(to: location(event)) }
    override func rightMouseDragged(with event: NSEvent) { input?.mouseMoved(to: location(event)) }
    override func otherMouseDragged(with event: NSEvent) { input?.mouseMoved(to: location(event)) }

    override func scrollWheel(with event: NSEvent) {
        let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
        input?.scrolled(by: Vector2(Float(event.scrollingDeltaX * scale), Float(event.scrollingDeltaY * scale)))
    }

    override func magnify(with event: NSEvent) { input?.magnified(by: Float(event.magnification)) }

    override func keyDown(with event: NSEvent) {
        guard let key = Self.key(for: event) else { return }
        input?.keyDown(key, isRepeat: event.isARepeat)
    }

    override func keyUp(with event: NSEvent) {
        guard let key = Self.key(for: event) else { return }
        input?.keyUp(key)
    }

    static func key(for event: NSEvent) -> Key? {
        switch event.keyCode {
        case 53: return .escape
        case 49: return .space
        case 36, 76: return .enter
        case 48: return .tab
        case 51, 117: return .delete
        case 123: return .leftArrow
        case 124: return .rightArrow
        case 125: return .downArrow
        case 126: return .upArrow
        default:
            guard let c = event.charactersIgnoringModifiers?.first else { return nil }
            return Key(String(c))
        }
    }
}

/// A transparent view over the Metal view for the engine's 2D overlay. Ignores the mouse.
final class OverlayView: NSView {
    var draw: (@MainActor (CGContext, CGSize) -> Void)?

    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        draw?(context, bounds.size)
    }
}

/// Owns the NSApplication, window and view; calls back into the engine every display frame.
@MainActor
final class AppHost: NSObject, MTKViewDelegate, NSWindowDelegate {
    private let engine: Engine
    private let renderer: Renderer
    private let frame: (Double) throws -> Void
    private let window: NSWindow
    private let view: SandView
    private let overlayView: OverlayView
    private var lastFrame: ContinuousClock.Instant?
    private var finished = false
    private(set) var error: Error?

    init(engine: Engine, configuration: WindowConfiguration, frame: @escaping (Double) throws -> Void) throws {
        self.engine = engine
        self.frame = frame
        renderer = try Renderer()

        let app = NSApplication.shared
        app.setActivationPolicy(.regular)

        let rect = NSRect(x: 0, y: 0, width: configuration.width, height: configuration.height)
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if configuration.isResizable { style.insert(.resizable) }
        window = NSWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
        window.title = configuration.title ?? engine.configuration.name
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed = false
        window.center()

        view = SandView(frame: rect, device: renderer.device)
        view.input = engine.input
        view.preferredFramesPerSecond = 120
        renderer.configure(view)
        overlayView = OverlayView(frame: view.bounds)
        overlayView.autoresizingMask = [.width, .height]
        overlayView.wantsLayer = true
        view.addSubview(overlayView)

        super.init()
        view.delegate = self
        window.delegate = self
        window.contentView = view
        installMenu(appName: engine.configuration.name)
    }

    /// Blocks in the AppKit run loop until the engine stops or the window closes.
    func run() {
        let app = NSApplication.shared
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        app.activate()
        app.run()
        window.orderOut(nil)
    }

    var title: String {
        get { window.title }
        set { window.title = newValue }
    }

    // MARK: MTKViewDelegate

    nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    nonisolated func draw(in view: MTKView) {
        MainActor.assumeIsolated { drawFrame() }
    }

    private func drawFrame() {
        guard !finished else { return }
        let now = ContinuousClock.now
        let elapsed = lastFrame.map { (now - $0) / .seconds(1) } ?? 0
        lastFrame = now
        engine.input.viewSize = Vector2(Float(view.bounds.width), Float(view.bounds.height))

        do {
            try frame(elapsed)
        } catch {
            self.error = error
            engine.stop()
        }
        renderer.draw(engine.state, camera: engine.camera, settings: engine.renderSettings, in: view)
        overlayView.draw = engine.overlay
        overlayView.isHidden = engine.overlay == nil
        if engine.overlay != nil { overlayView.needsDisplay = true }
        if engine.phase != .running { finish() }
    }

    // MARK: NSWindowDelegate

    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            engine.stop()
            finish()
        }
    }

    nonisolated func windowDidResignKey(_ notification: Notification) {
        MainActor.assumeIsolated { engine.input.releaseAll() }
    }

    // MARK: Lifecycle

    @objc private func quit(_ sender: Any?) {
        engine.stop()
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        view.isPaused = true
        let app = NSApplication.shared
        app.stop(nil)
        // `stop` takes effect after the next event; post one so `run` returns now.
        if let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [],
                                          timestamp: 0, windowNumber: 0, context: nil,
                                          subtype: 0, data1: 0, data2: 0) {
            app.postEvent(event, atStart: false)
        }
    }

    private func installMenu(appName: String) {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        let quitItem = NSMenuItem(title: "Quit \(appName)", action: #selector(quit(_:)), keyEquivalent: "q")
        quitItem.target = self
        appMenu.addItem(quitItem)
        appItem.submenu = appMenu

        let windowItem = NSMenuItem()
        menu.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)),
                                      keyEquivalent: "m"))
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)),
                                      keyEquivalent: "w"))
        windowMenu.addItem(NSMenuItem(title: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)),
                                      keyEquivalent: "f"))
        windowMenu.items.last?.keyEquivalentModifierMask = [.command, .control]
        windowItem.submenu = windowMenu
        NSApplication.shared.mainMenu = menu
    }
}
