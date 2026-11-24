#if os(macOS)
import Foundation
import SwiftUI
import Testing
@testable import Evi

@Suite struct NotchLayoutTests {
    @Test(arguments: [CGFloat(0), 10, 22, 500])
    func shapeStaysInsideItsRect(radius: CGFloat) {
        let rect = CGRect(x: 0, y: 0, width: 396, height: 98)
        let bounds = NotchShape(ear: NotchView.ear, bottomRadius: radius).path(in: rect).boundingRect

        #expect(bounds.minX >= rect.minX && bounds.maxX <= rect.maxX)
        #expect(bounds.minY >= rect.minY && bounds.maxY <= rect.maxY)
        #expect(bounds.width == rect.width)
    }

    @Test func shapeFlaresIntoTopCornersOnly() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 32)
        let path = NotchShape(ear: 8, bottomRadius: 10).path(in: rect)

        #expect(path.contains(CGPoint(x: 100, y: 16)))
        #expect(path.contains(CGPoint(x: 7.5, y: 0.5)))
        #expect(!path.contains(CGPoint(x: 2, y: 30)))
        #expect(!path.contains(CGPoint(x: 198, y: 30)))
    }
}
#endif
