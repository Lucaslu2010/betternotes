import SwiftData
import SwiftUI

/// How the library lists notebooks. Stored per device.
enum LibraryLayout: String, CaseIterable {
    case grid, list

    var label: String { self == .grid ? AppLocalization.text("Grid") : AppLocalization.text("List") }
    var icon: String { self == .grid ? "square.grid.2x2" : "list.bullet" }
}

enum LibraryDragSelect {
    static let space = "library-drag-select"

    /// Points per second to scroll while a drag-select finger rests near an
    /// edge of the visible area: 0 in the middle, negative (up) near the top,
    /// positive near the bottom, faster the closer to (or past) the edge.
    static func autoScrollVelocity(fingerY: CGFloat, top: CGFloat, bottom: CGFloat,
                                   zone: CGFloat = 90, maxSpeed: CGFloat = 900) -> CGFloat {
        if fingerY < top + zone {
            let depth = min(1.5, (top + zone - fingerY) / zone)
            return -maxSpeed * depth * depth / 1.5
        }
        if fingerY > bottom - zone {
            let depth = min(1.5, (fingerY - (bottom - zone)) / zone)
            return maxSpeed * depth * depth / 1.5
        }
        return 0
    }
}

/// Holds the UIScrollView behind a SwiftUI ScrollView once it is found.
final class ScrollViewBox {
    weak var view: UIScrollView?
}

/// Put in a ScrollView's content as a background. It finds the hosting
/// UIScrollView, so drag-select can scroll it while the finger is held still,
/// and gives it a press-and-hold recogniser for the drag itself.
///
/// This is UIKit rather than a SwiftUI `LongPressGesture` sequenced before a
/// `DragGesture`: that combination, attached to scrolling content, swallowed
/// the swipes that scroll it, so the library could not be scrolled at all
/// while selecting. A UIKit long press claims nothing until it fires.
///
/// Each callback gets the finger's location twice: in the coordinates of the
/// content this sits behind (the space the notebook frames are reported in),
/// and in the scroll view's own coordinates (for the edge zones).
struct LibraryDragSelectRecognizer: UIViewRepresentable {
    let box: ScrollViewBox
    var isEnabled: Bool
    var onBegan: (_ content: CGPoint, _ scroll: CGPoint) -> Void
    var onMoved: (_ content: CGPoint, _ scroll: CGPoint) -> Void
    var onEnded: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: LibraryDragSelectRecognizer
        weak var probe: UIView?
        init(_ parent: LibraryDragSelectRecognizer) { self.parent = parent }

        @objc func handle(_ recognizer: UILongPressGestureRecognizer) {
            guard let scroll = recognizer.view as? UIScrollView else { return }
            let inScroll = recognizer.location(in: scroll)
            let inContent = probe.map { recognizer.location(in: $0) } ?? inScroll
            switch recognizer.state {
            case .began:
                scroll.panGestureRecognizer.isEnabled = false
                parent.onBegan(inContent, inScroll)
            case .changed:
                parent.onMoved(inContent, inScroll)
            case .ended, .cancelled, .failed:
                scroll.panGestureRecognizer.isEnabled = true
                parent.onEnded()
            default:
                break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    final class Probe: UIView {
        var box: ScrollViewBox?
        weak var coordinator: Coordinator?
        var recognizer: UILongPressGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            var candidate = superview
            while let view = candidate, !(view is UIScrollView) { candidate = view.superview }
            let scroll = candidate as? UIScrollView
            box?.view = scroll
            if let recognizer, recognizer.view !== scroll { recognizer.view?.removeGestureRecognizer(recognizer) }
            guard let scroll, let coordinator, recognizer?.view !== scroll else { return }
            let press = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.handle(_:)))
            press.minimumPressDuration = 0.25
            press.allowableMovement = 12
            press.delegate = coordinator
            scroll.addGestureRecognizer(press)
            recognizer = press
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.box = box
        probe.coordinator = context.coordinator
        context.coordinator.probe = probe
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        context.coordinator.parent = self
        probe.box = box
        probe.coordinator = context.coordinator
        probe.recognizer?.isEnabled = isEnabled
    }
}

/// A notebook or a folder in the library. Both are selected, dragged over and
/// acted on through the same selection.
enum LibraryItemKey: Hashable {
    case notebook(UUID)
    case folder(String)
}

/// Where each notebook sits in the scrolling library, for drag-to-select.
struct NotebookFramesKey: PreferenceKey {
    static var defaultValue: [LibraryItemKey: CGRect] = [:]
    static func reduce(value: inout [LibraryItemKey: CGRect], nextValue: () -> [LibraryItemKey: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Reports this item's frame while the library is selecting.
    @ViewBuilder func selectionFrame(_ key: LibraryItemKey, enabled: Bool) -> some View {
        if enabled {
            background(GeometryReader { proxy in
                Color.clear.preference(key: NotebookFramesKey.self,
                                       value: [key: proxy.frame(in: .named(LibraryDragSelect.space))])
            })
        } else {
            self
        }
    }
}

/// A checkmark badge shown on a notebook while the library is selecting.
struct LibrarySelectionBadge: View {
    let isSelected: Bool

    var body: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .symbolRenderingMode(.palette)
            .foregroundStyle(isSelected ? Color.white : Color.secondary, isSelected ? Color.accentColor : Color.clear)
            .background(Circle().fill(.background.opacity(0.85)).padding(2))
            .accessibilityHidden(true)
    }
}

/// One notebook as a compact row: thumbnail, title, and the details that the
/// grid cover spreads over a tall card.
struct NotebookListRow: View {
    let notebook: Notebook
    var isSelecting = false
    var isSelected = false

    private var pageCount: Int { notebook.pages.filter { $0.trashedAt == nil }.count }

    var body: some View {
        HStack(spacing: 14) {
            if isSelecting { LibrarySelectionBadge(isSelected: isSelected) }
            ZStack {
                LinearGradient(colors: [notebook.coverColor, notebook.coverColor2],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let emoji = notebook.coverEmoji, !emoji.isEmpty { Text(emoji).font(.title3) }
            }
            .frame(width: 42, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 3, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if notebook.isFavorite { Image(systemName: "star.fill").foregroundStyle(.orange).font(.caption) }
                    Text(notebook.title).font(.headline).lineLimit(1)
                }
                HStack(spacing: 6) {
                    Text(notebook.modifiedAt, format: .dateTime.month().day().year())
                    Text("·")
                    Text("Pages: \(pageCount)")
                    if !notebook.folderName.isEmpty {
                        Text("·")
                        Label(notebook.folderName, systemImage: "folder").labelStyle(.titleAndIcon).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 72)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(isSelected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemGroupedBackground)))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notebook.title)
        .accessibilityValue("\(pageCount) pages")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Moves every selected notebook to one folder, or creates a folder for them.
struct MoveNotebooksSheet: View {
    let notebookIDs: [UUID]
    let existingFolders: [String]
    var onMoved: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var newFolder = ""
    @State private var parentFolder = ""
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Move To") {
                    Button("Notes", systemImage: "books.vertical") { apply("") }
                    ForEach(existingFolders, id: \.self) { folder in
                        Button(folder, systemImage: "folder") { apply(folder) }
                    }
                }
                Section("New Folder") {
                    Picker("Parent Folder", selection: $parentFolder) {
                        Text("Top Level").tag("")
                        ForEach(existingFolders, id: \.self) { Text($0).tag($0) }
                    }
                    TextField("Folder name", text: $newFolder)
                    Button("Create and Move", action: createAndMove)
                        .disabled(newFolder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Move \(notebookIDs.count) Notebooks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } } }
            .alert("Couldn’t Move Notebooks", isPresented: Binding(get: { saveError != nil },
                                                                   set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: { Text(saveError ?? "") }
        }
    }

    private func apply(_ folder: String) {
        do {
            _ = try NotebookFolders.move(notebookIDs: notebookIDs, to: folder, in: context)
            NotificationCenter.default.post(name: .noteCorpusDidChange, object: nil)
            onMoved()
            dismiss()
        } catch { saveError = error.localizedDescription }
    }

    private func createAndMove() {
        do {
            let folder = try NotebookFolders.create(newFolder, in: context, parentPath: parentFolder)
            apply(folder.path)
        } catch { saveError = error.localizedDescription }
    }
}

/// The last few searches, newest first, stored as one newline-separated string.
enum RecentSearches {
    static let limit = 8

    static func list(_ stored: String) -> [String] {
        stored.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
    }

    /// Adds `query` to the front, dropping an earlier copy that differs only by case.
    static func adding(_ query: String, to stored: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\n") else { return stored }
        var items = list(stored).filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        items.insert(trimmed, at: 0)
        return items.prefix(limit).joined(separator: "\n")
    }
}
