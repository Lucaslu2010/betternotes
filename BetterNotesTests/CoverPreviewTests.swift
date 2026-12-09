import PencilKit
import XCTest
@testable import BetterNotes

final class CoverPreviewTests: XCTestCase {
    private func stroke() -> PKStroke {
        let points = (0..<20).map { i in
            PKStrokePoint(location: CGPoint(x: 100 + CGFloat(i) * 20, y: 300), timeOffset: Double(i) * 0.01,
                          size: CGSize(width: 8, height: 8), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
    }

    func testPreviewShowsPaperAndInk() async throws {
        let ink = PKDrawing(strokes: [stroke()]).dataRepresentation()
        let size = CGSize(width: 800, height: 1000)
        let request = CoverPreviewRenderer.Request(key: UUID().uuidString, ink: ink, backgroundHex: "FFFFFF", pageSize: size)
        let rendered = await CoverPreviewRenderer.image(for: request)
        let image = try XCTUnwrap(rendered)
        XCTAssertEqual(image.size.width / image.size.height, size.width / size.height, accuracy: 0.01)

        // Paper is white, and the stroke leaves dark pixels.
        let cg = try XCTUnwrap(image.cgImage)
        var gray = [UInt8](repeating: 0, count: cg.width * cg.height)
        let drew: Bool = gray.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: cg.width, height: cg.height,
                                          bitsPerComponent: 8, bytesPerRow: cg.width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return true
        }
        XCTAssertTrue(drew)
        let count = gray.count
        let dark = gray.filter { $0 < 80 }.count
        XCTAssertGreaterThan(dark, 50, "the stroke did not reach the preview")
        XCTAssertLessThan(dark, count / 4, "the preview is mostly ink; the paper is missing")
    }

    func testPreviewIsCachedByKey() async throws {
        let request = CoverPreviewRenderer.Request(key: "cache-\(UUID())", ink: nil, backgroundHex: "FFF8E7",
                                                   pageSize: CGSize(width: 800, height: 1000))
        let first = await CoverPreviewRenderer.image(for: request)
        let second = await CoverPreviewRenderer.image(for: request)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second, "a repeat render should come from the cache")
    }
}
