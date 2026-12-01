/// A keyboard key. Printable keys are named by their lowercase character.
public struct Key: Hashable, Sendable, CustomStringConvertible {
    public let name: String

    public init(_ name: String) { self.name = name.lowercased() }

    public static let escape = Key("escape")
    public static let space = Key("space")
    public static let enter = Key("enter")
    public static let tab = Key("tab")
    public static let delete = Key("delete")
    public static let leftArrow = Key("left")
    public static let rightArrow = Key("right")
    public static let upArrow = Key("up")
    public static let downArrow = Key("down")

    public var description: String { name }
}

public enum MouseButton: Hashable, Sendable {
    case left, right, other
}

/// Keyboard and mouse state, sampled per tick.
///
/// "Pressed" and "released" are true for exactly one tick after the event, and
/// deltas accumulate until the next tick consumes them.
@MainActor
public final class Input {
    /// Mouse position in view points, origin at the bottom-left.
    public internal(set) var mousePosition = Vector2.zero
    /// Size of the view in points.
    public internal(set) var viewSize = Vector2(1, 1)
    /// Mouse movement since the last tick, in points (+Y up).
    public internal(set) var mouseDelta = Vector2.zero
    /// Scroll since the last tick, in points (+Y means content moves up / scroll away).
    public internal(set) var scrollDelta = Vector2.zero
    /// Pinch magnification since the last tick (positive = zoom in).
    public internal(set) var magnification: Float = 0

    private var buttonsDown: Set<MouseButton> = []
    private var buttonsPressed: Set<MouseButton> = []
    private var buttonsReleased: Set<MouseButton> = []
    private var keysDown: Set<Key> = []
    private var keysPressed: Set<Key> = []

    public init() {}

    /// Width / height of the view.
    public var aspect: Float { viewSize.y > 0 ? viewSize.x / viewSize.y : 1 }

    /// Mouse position in normalized device coordinates (-1...1, +Y up).
    public var mouseNDC: Vector2 {
        Vector2(mousePosition.x / max(viewSize.x, 1) * 2 - 1, mousePosition.y / max(viewSize.y, 1) * 2 - 1)
    }

    public func isDown(_ button: MouseButton) -> Bool { buttonsDown.contains(button) }
    public func wasPressed(_ button: MouseButton) -> Bool { buttonsPressed.contains(button) }
    public func wasReleased(_ button: MouseButton) -> Bool { buttonsReleased.contains(button) }
    public func isDown(_ key: Key) -> Bool { keysDown.contains(key) }
    public func wasPressed(_ key: Key) -> Bool { keysPressed.contains(key) }

    // MARK: Event intake (called by the platform layer)

    func mouseMoved(to position: Vector2) {
        mouseDelta += position - mousePosition
        mousePosition = position
    }

    func buttonDown(_ button: MouseButton, at position: Vector2) {
        mousePosition = position
        buttonsDown.insert(button)
        buttonsPressed.insert(button)
    }

    func buttonUp(_ button: MouseButton, at position: Vector2) {
        mousePosition = position
        buttonsDown.remove(button)
        buttonsReleased.insert(button)
    }

    func scrolled(by delta: Vector2) { scrollDelta += delta }
    func magnified(by amount: Float) { magnification += amount }

    func keyDown(_ key: Key, isRepeat: Bool) {
        keysDown.insert(key)
        if !isRepeat { keysPressed.insert(key) }
    }

    func keyUp(_ key: Key) { keysDown.remove(key) }

    /// Drops held keys and buttons, e.g. when the window loses focus.
    func releaseAll() {
        buttonsReleased.formUnion(buttonsDown)
        buttonsDown.removeAll()
        keysDown.removeAll()
    }

    /// Clears one-tick state. Called by the engine after every tick.
    func endTick() {
        buttonsPressed.removeAll()
        buttonsReleased.removeAll()
        keysPressed.removeAll()
        mouseDelta = .zero
        scrollDelta = .zero
        magnification = 0
    }
}
