import PencilKit
import SwiftUI
import UIKit

/// Renders a small raster of a notebook's first page for the library cover.
/// Only plain values leave the main actor, so SwiftData objects are never
/// touched from the render task, and results are cached by page and ink.
enum CoverPreviewRenderer {
    private static let cache = NSCache<NSString, UIImage>()

    struct Request: Equatable {
        let key: String
        let ink: Data?
        let backgroundHex: String
        let pageSize: CGSize
    }

    /// The first live page that has anything to show, as plain values.
    @MainActor
    static func request(for notebook: Notebook) -> Request? {
        guard let page = notebook.pages
            .filter({ $0.trashedAt == nil })
            .min(by: { $0.index < $1.index }),
            page.hasContent else { return nil }
        let inkKey = page.inkData.map { "\($0.count)-\($0.hashValue)" } ?? "none"
        return Request(key: "\(page.stableID.uuidString)-\(inkKey)-\(page.backgroundHex)",
                       ink: page.inkData,
                       backgroundHex: page.backgroundHex,
                       pageSize: page.pageOrientation.size)
    }

    static func image(for request: Request) async -> UIImage? {
        if let hit = cache.object(forKey: request.key as NSString) { return hit }
        let rendered = await Task.detached(priority: .utility) { () -> UIImage? in
            let width: CGFloat = 360
            let size = CGSize(width: width, height: width * request.pageSize.height / request.pageSize.width)
            let paper = UIColor(Color(hex: request.backgroundHex) ?? .white)
            return UIGraphicsImageRenderer(size: size).image { context in
                paper.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                guard let data = request.ink, let drawing = try? PKDrawing(data: data) else { return }
                // Draw in a light trait collection so dark ink shows on the paper.
                UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                    drawing.image(from: CGRect(origin: .zero, size: request.pageSize),
                                  scale: size.width / request.pageSize.width)
                        .draw(in: CGRect(origin: .zero, size: size))
                }
            }
        }.value
        if let rendered { cache.setObject(rendered, forKey: request.key as NSString) }
        return rendered
    }
}
