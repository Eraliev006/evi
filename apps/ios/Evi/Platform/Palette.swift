import SwiftUI

// Pure white is harsh on a full-screen canvas, so light mode gets soft grays; dark mode keeps the system colors.
struct Canvas: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        environment.colorScheme == .light ? AnyShapeStyle(Color(white: 0.955)) : AnyShapeStyle(.background)
    }
}

struct Surface: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        environment.colorScheme == .light ? AnyShapeStyle(Color(white: 0.985)) : AnyShapeStyle(.background)
    }
}

extension ShapeStyle where Self == Canvas {
    static var canvas: Canvas { Canvas() }
}

extension ShapeStyle where Self == Surface {
    static var surface: Surface { Surface() }
}
