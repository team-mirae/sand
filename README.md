# sand

sand is a 3D game engine for Apple silicon Macs, written in Swift.

> Early development.

## Requirements

- Apple silicon Mac, macOS 15 or later
- Swift 6 toolchain (Xcode or the Command Line Tools)

## Layout

| Path | Contents |
| --- | --- |
| `Sources/sand/Math` | `Vector2`, `Vector3`, `Quaternion` (backed by `simd`, layout-compatible with Metal) |
| `Sources/sand/Core` | `Object`, `Entity`, `Transform`, `State`, `Time`, `Engine`, `Game` |
| `Sources/sand/IO` | `Disk`: sandboxed, atomic file I/O and JSON save/load |
| `Sources/sand/Render` | `Renderer` (Metal), `Camera`, `Mesh` (box, plane, sphere, lathe, extrude), `Texture`, `Material` |
| `Sources/sand/Platform` | AppKit window host and `Input` (keyboard, mouse, scroll, pinch) |
| `Sources/sandbox` | Demo: a chess game |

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
- Set `Configuration.window` to open a window; the engine then renders every entity that has a `Renderable` from `engine.camera`. Leave it `nil` to run headless.
- Shaders are compiled from source at runtime, so no full Xcode install is needed.
- Coordinates are right-handed: +X right, +Y up, -Z forward.

## sandbox: chess

`swift run sandbox` opens a two-player chess game with full rules (castling, en passant, promotion to queen, check, mate, stalemate and the draw rules). The game is saved after every move and resumes on launch.

| Input | Action |
| --- | --- |
| Click | Select a piece, then click a highlighted square to move |
| V / Space | Switch between the 2D bird's-eye board and the 3D orbit view |
| Drag (3D) | Orbit the camera |
| Scroll / pinch (3D) | Zoom |
| U | Undo |
| N | New game |
| Esc | Deselect |

The view change is a dolly zoom: the 2D board is a near-orthographic camera looking straight down, and the field of view widens as the camera tilts, while flat piece glyphs fade into 3D models.

## Build and test

```sh
swift build
swift run sandbox
scripts/test.sh
```

## License

MIT. See [LICENSE](LICENSE).
