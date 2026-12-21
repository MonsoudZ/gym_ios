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
