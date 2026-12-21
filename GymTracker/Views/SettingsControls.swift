import SwiftUI
import SwiftData

struct ExportFiles: Identifiable {
    var urls: [URL]
    var id: String { urls.map(\.path).joined() }
}

/// The system share sheet, for handing the export files to Files, AirDrop or mail.
struct ShareSheet: UIViewControllerRepresentable {
    var items: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// A number typed in place with its unit beside it, clamped to `range` when editing ends.
/// Steppers made a height or a bodyweight a long press away from the default; here it is the
/// number and Done.
struct ProfileNumberField: View {
    var label: String
    @Binding var value: Double
    var unit: String
    var range: ClosedRange<Double>
    var fraction = 0
    @State private var text = ""
    @FocusState private var focused: Bool

    init(_ label: String, value: Binding<Double>, unit: String, range: ClosedRange<Double>, fraction: Int = 0) {
        self.label = label
        _value = value
        self.unit = unit
        self.range = range
        self.fraction = fraction
    }

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            // Focused, the field starts empty with the current value as its placeholder: typing
            // replaces the number, and leaving it empty keeps it. Editing in place depended on
            // where the cursor landed, and a row scrolled back in while focused reset the text
            // under the cursor, so "30" then "35" became 3530.
            TextField(formatted(value), text: $text)
                .keyboardType(fraction > 0 ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .fieldWidth(84)
                .focused($focused)
                .accessibilityLabel("\(label) in \(unit)")
            Text(unit).foregroundStyle(.secondary)
        }
        .onAppear { if !focused { text = formatted(value) } }
        .onChange(of: value) { _, newValue in if !focused { text = formatted(newValue) } }
        .onChange(of: focused) { _, isFocused in
            if isFocused { text = "" } else { commit() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if focused {
                    Spacer()
                    Button("Done") { focused = false }
                }
            }
        }
    }

    private func formatted(_ number: Double) -> String { Units.number(number, maxFraction: fraction) }

    private func commit() {
        if let typed = Double(text.replacingOccurrences(of: ",", with: ".")) {
            value = min(max(typed, range.lowerBound), range.upperBound)
        }
        text = formatted(value)
    }
}

struct HeightPickerRow: View {
    @Binding var heightCm: Double

    private var feet: Binding<Int> {
        Binding(get: { Units.feetAndInches(fromCm: heightCm).feet },
                set: { heightCm = Units.cm(feet: $0, inches: Units.feetAndInches(fromCm: heightCm).inches) })
    }
    private var inches: Binding<Int> {
        Binding(get: { Units.feetAndInches(fromCm: heightCm).inches },
                set: { heightCm = Units.cm(feet: Units.feetAndInches(fromCm: heightCm).feet, inches: $0) })
    }

    var body: some View {
        HStack {
            Text("Height")
            Spacer()
            Picker("Feet", selection: feet) {
                ForEach(4...7, id: \.self) { Text("\($0) ft").tag($0) }
            }
            .labelsHidden()
            Picker("Inches", selection: inches) {
                ForEach(0...11, id: \.self) { Text("\($0) in").tag($0) }
            }
            .labelsHidden()
        }
    }
}
