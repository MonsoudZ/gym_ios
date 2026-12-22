import SwiftUI
import UIKit

/// A file the lifter picked in Files, read inside its security scope.
enum PickedFile {
    enum Failure: Error, LocalizedError {
        case unreadable, notText

        var errorDescription: String? {
            switch self {
            case .unreadable: "The file could not be opened."
            case .notText: "The file is not text."
            }
        }
    }

    static func data(at url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw Failure.unreadable }
        return data
    }

    /// UTF-8, or Latin-1 for the older spreadsheet exports that write it.
    static func text(at url: URL) throws -> String {
        let data = try data(at: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw Failure.notText
        }
        return text
    }
}

extension Binding where Value == Bool {
    /// True while `optional` holds a value; dismissing clears it. For alerts and dialogs that
    /// show while something is set.
    init<Wrapped>(isPresent optional: Binding<Wrapped?>) {
        self.init(get: { optional.wrappedValue != nil }, set: { if !$0 { optional.wrappedValue = nil } })
    }
}

extension View {
    /// A Done button above the number pad, which has no return key, and a drag on the list that
    /// puts the keyboard away. For sheets: on the root of a navigation stack the button can be
    /// shown again on a pushed screen that has its own, so those roots use the drag alone.
    func numberPadDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// An alert with an OK button, shown while `message` is set.
    func errorAlert(_ title: String, message: Binding<String?>) -> some View {
        alert(title, isPresented: Binding(isPresent: message)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

/// A number field's width that grows with Dynamic Type, so "185.5" still fits at the larger
/// text sizes, capped so the label beside it keeps some room.
private struct FieldWidth: ViewModifier {
    @ScaledMetric private var width: CGFloat

    init(_ base: CGFloat) { _width = ScaledMetric(wrappedValue: base, relativeTo: .body) }

    func body(content: Content) -> some View { content.frame(width: min(width, 200)) }
}

extension View {
    func fieldWidth(_ base: CGFloat) -> some View { modifier(FieldWidth(base)) }
}

/// `leading` and `trailing` at either end of a line, or stacked at the accessibility text sizes,
/// where a name and a badge (or two buttons) no longer fit on one line and would break mid-word.
/// The spacer between them exists only side by side: stacked, it would stretch the row.
struct AdaptiveStack<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                leading
                // Wraps rather than truncates (a long badge) once it has a line of its own.
                trailing.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack {
                leading
                Spacer()
                trailing
            }
        }
    }
}
