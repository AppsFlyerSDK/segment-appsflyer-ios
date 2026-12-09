import AppsFlyerLib
import SwiftUI

/// Ink / technical QA console look. Direction from unslop (heydamir/unslop, CC BY 4.0):
/// product = AF↔Segment bridge sample; character = exact, technical, quiet;
/// world = instrumentation; moments = conversion + deeplink payloads; signature = live pip.
private enum SampleTheme {
    static let page = Color(red: 0.961, green: 0.969, blue: 0.980) // #f5f7fa
    static let card = Color.white
    static let raised = Color(red: 0.925, green: 0.937, blue: 0.957) // #eceff4
    static let primary = Color(red: 0.067, green: 0.094, blue: 0.153) // #111827
    static let secondary = Color(red: 0.294, green: 0.333, blue: 0.396) // #4b5565
    static let muted = Color(red: 0.420, green: 0.455, blue: 0.529) // #6b7487
    static let accent = Color(red: 0.114, green: 0.306, blue: 0.847) // #1d4ed8
    static let live = Color(red: 0.086, green: 0.639, blue: 0.290) // #16a34a
    static let hairline = primary.opacity(0.08)
    static let radiusCard: CGFloat = 12
    static let radiusControl: CGFloat = 8
}

private struct PressableRowStyle: SwiftUI.ButtonStyle {
    var filled = false

    func makeBody(configuration: SwiftUI.ButtonStyle.Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? (filled ? 0.88 : 0.92) : 1.0)
            .shadow(
                color: Color.black.opacity(configuration.isPressed ? 0.14 : 0),
                radius: configuration.isPressed ? 8 : 0,
                x: 0,
                y: configuration.isPressed ? 4 : 0
            )
    }
}

struct ContentView: View {
    @ObservedObject private var model = SampleModel.shared
    @State private var eventName = ""
    @State private var propertiesJSON = #"{"foo":"bar","revenue":1.5}"#
    @State private var alertMessage: String?
    @State private var toastMessage: String?
    @State private var toastVisible = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    header
                    conversionSection
                    trackSection
                    deeplinkSection
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 40)
            }
            .background(SampleTheme.page.edgesIgnoringSafeArea(.all))

            if toastVisible, let message = toastMessage {
                Text(message)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(SampleTheme.primary.opacity(0.92))
                    .cornerRadius(SampleTheme.radiusControl)
                    .shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 6)
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .sheet(isPresented: Binding(
            get: { model.deeplinkSheetText != nil },
            set: { if !$0 { model.deeplinkSheetText = nil } }
        )) {
            if let text = model.deeplinkSheetText {
                NavigationView {
                    ScrollView {
                        Text(text)
                            .font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundColor(SampleTheme.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                    }
                    .background(SampleTheme.page.edgesIgnoringSafeArea(.all))
                    .navigationBarTitle("Deeplink", displayMode: .inline)
                    .navigationBarItems(trailing: Button("Done") {
                        model.deeplinkSheetText = nil
                    })
                }
            }
        }
        .alert(isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Alert(title: Text(alertMessage ?? ""), dismissButton: .default(Text("OK")))
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AF × Segment")
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(SampleTheme.primary)

            Text("Verify AppsFlyer attribution and Segment event bridging")
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(SampleTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Circle()
                    .fill(SampleTheme.live)
                    .frame(width: 8, height: 8)
                Text("AppsFlyer \(AppsFlyerLib.shared().getSdkVersion())")
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundColor(SampleTheme.muted)
            }
            .padding(.top, 4)
        }
    }

    private var conversionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Conversion")
            payloadCard(model.conversionText)
            caption("Install conversion from AppsFlyer")
        }
    }

    private var trackSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Track")
            VStack(spacing: 0) {
                actionRow(title: "Track purchase", symbol: "cart") {
                    guard let analytics = model.analytics else { return }
                    analytics.track(
                        name: "Purchase",
                        properties: ["revenue": 9.99, "currency": "USD"]
                    )
                    showToast("Tracked Purchase")
                }
                rowDivider
                actionRow(title: "Track event", symbol: "bolt") {
                    guard let analytics = model.analytics else { return }
                    analytics.track(name: "Test Event", properties: [:])
                    showToast("Tracked Test Event")
                }
                rowDivider
                fieldRow(title: "Name", text: $eventName, placeholder: "Event name")
                rowDivider
                fieldRow(title: "Properties", text: $propertiesJSON, placeholder: #"{"foo":"bar"}"#)
                rowDivider
                actionRow(title: "Track custom", symbol: "paperplane", filled: true) {
                    trackCustom()
                }
            }
            .background(SampleTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: SampleTheme.radiusCard))
            .overlay(
                RoundedRectangle(cornerRadius: SampleTheme.radiusCard)
                    .stroke(SampleTheme.hairline, lineWidth: 1)
            )
            caption("Events go Segment → AppsFlyer destination")
        }
    }

    private var deeplinkSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("Deeplink")
            payloadCard(model.deeplinkText)
            caption("Summary stays here; a found link also opens a sheet")
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(SampleTheme.secondary)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .regular))
            .foregroundColor(SampleTheme.muted)
    }

    private func payloadCard(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .regular, design: .monospaced))
            .foregroundColor(SampleTheme.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(SampleTheme.card)
            .cornerRadius(SampleTheme.radiusCard)
            .overlay(
                RoundedRectangle(cornerRadius: SampleTheme.radiusCard)
                    .stroke(SampleTheme.hairline, lineWidth: 1)
            )
    }

    private func actionRow(
        title: String,
        symbol: String,
        filled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(filled ? Color.white : SampleTheme.muted)
                    .frame(width: 18, alignment: .center)
                Text(title)
                    .font(.system(size: 15, weight: filled ? .medium : .regular))
                    .foregroundColor(filled ? Color.white : SampleTheme.primary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(filled ? SampleTheme.accent : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle(filled: filled))
    }

    private func fieldRow(title: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(SampleTheme.secondary)
                .frame(width: 84, alignment: .leading)
            TextField(placeholder, text: text)
                .font(.system(size: 15, weight: .regular, design: .monospaced))
                .foregroundColor(SampleTheme.primary)
                .autocapitalization(.none)
                .disableAutocorrection(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(SampleTheme.raised.opacity(0.35))
    }

    private var rowDivider: some View {
        SampleTheme.hairline
            .frame(height: 1)
            .padding(.leading, 44)
    }

    private func showToast(_ message: String) {
        toastMessage = message
        withAnimation(.easeOut(duration: 0.2)) {
            toastVisible = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeIn(duration: 0.2)) {
                toastVisible = false
            }
        }
    }

    private func trackCustom() {
        let name = eventName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            alertMessage = "Event name is required"
            return
        }
        let raw = propertiesJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        let properties: [String: Any]
        if raw.isEmpty {
            properties = [:]
        } else {
            guard let data = raw.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data),
                  let dict = json as? [String: Any] else {
                alertMessage = "Properties must be a JSON object"
                return
            }
            properties = dict
        }
        guard let analytics = model.analytics else { return }
        analytics.track(name: name, properties: properties)
        showToast("Tracked \(name)")
    }
}
