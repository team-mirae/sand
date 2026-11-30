# sand

sand is a 3D game engine for Apple silicon Macs, written in Swift.

> Early development. Rendering (Metal) is not wired up yet; the core runtime is.

## Requirements

- Apple silicon Mac, macOS 15 or later
- Swift 6 toolchain (Xcode or the Command Line Tools)

## Layout

| Path | Contents |
| --- | --- |
| `Sources/sand/Math` | `Vector2`, `Vector3`, `Quaternion` (backed by `simd`, layout-compatible with Metal) |
| `Sources/sand/Core` | `Object`, `Entity`, `Transform`, `State`, `Time`, `Engine`, `Game` |
| `Sources/sand/IO` | `Disk`: sandboxed, atomic file I/O and JSON save/load |
| `Sources/sandbox` | Demo game |

## Quick start

```swift
import sand

@main
struct MyGame: Game {
    static var configuration: Configuration {
        Configuration(name: "My Game", bundleIdentifier: "com.teammirae.mygame")
    }

    func start(_ engine: Engine) {
        engine.state.add(Entity(name: "Player", transform: Transform(position: Vector3(0, 1, 0))))
    }

    func update(_ engine: Engine, time: Time) {
        // runs every fixed tick (60 Hz by default)
    }
}
```

- **Object** has a stable `ObjectID` and a name. **Entity** adds a `Transform`, a parent/child hierarchy and `start` / `update` / `stop` hooks; subclass it for behaviour.
- **State** holds every entity plus the simulation clock and can be saved to and loaded from a `StateRecord`.
- **Disk** is rooted at `~/Library/Application Support/<bundleIdentifier>`. It rejects paths that escape its root and writes atomically. `disk.save(state, to:)` and `disk.load(state, from:)` persist a whole world.
- Coordinates are right-handed: +X right, +Y up, -Z forward.

## Build and test

```sh
swift build
swift run sandbox
scripts/test.sh
```

## License

MIT. See [LICENSE](LICENSE).
