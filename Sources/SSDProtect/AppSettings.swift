import AppKit
import ServiceManagement
import SwiftUI

struct AppSettings: View {
    @ObservedObject var model: MenuModel
    @Binding var restoresProtection: Bool
    let sessionOnlyCount: Int
    @ObservedObject var appIcons: AppIconSettings
    @StateObject var login = LoginItem()

    @State private var selection: SettingsSection = .general
    @AppStorage("hideFinderEject") private var hideFinderEject = false
    private var finderHelper: FinderRegistration { model.finderRegistration }

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, id: \.self, selection: $selection) { section in
                Label {
                    Text(section.rawValue)
                } icon: {
                    Image(systemName: section.symbol)
                        .foregroundStyle(selection == section ? Color.primary : Color.accentColor)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(ideal: 156)
        } detail: {
            Group {
                switch selection {
                case .general: general
                case .protection: protection
                case .about: AboutSettings(appIcons: appIcons)
                }
            }
            .navigationTitle(selection.rawValue)
        }
        .frame(minWidth: 630, idealWidth: 680, minHeight: 420, idealHeight: 470)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() {
        login.refresh()
        finderHelper.refresh()
    }

    private var general: some View {
        SettingsGroups {
            SettingsCard {
                Text("Appearance").font(.headline)
                HStack(spacing: 4) {
                    ForEach(AppIconChoice.allCases, id: \.self) { choice in
                        let selected = choice == appIcons.choice
                        Button { appIcons.select(choice) } label: {
                            VStack(spacing: 6) {
                                AppearancePreview(choice: choice)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 7)
                                            .strokeBorder(selected ? Color.accentColor : .secondary.opacity(0.25),
                                                          lineWidth: selected ? 2 : 1)
                                    }
                                Text(choice.title)
                                    .font(.callout.weight(selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? Color.accentColor : .primary)
                            }
                            .padding(6)
                            .background(selected ? Color.accentColor.opacity(0.1) : .clear,
                                        in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Appearance")
                if let error = appIcons.errorMessage { Text(error).foregroundStyle(.secondary) }
            }
            SettingsCard {
                Toggle(isOn: Binding(
                    get: { login.status == .enabled || login.status == .requiresApproval },
                    set: login.setRequested
                )) {
                    Text("Launch at Login")
                }
                Text(loginDescription).foregroundStyle(.secondary)
                if let error = login.errorMessage {
                    Text("macOS couldn’t update the login item. \(error) Check Login Items, then try again.")
                        .foregroundStyle(.secondary)
                }
                if login.status == .requiresApproval || login.status == .notFound || login.errorMessage != nil {
                    Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                }
            }
        }
    }

    private var protection: some View {
        SettingsGroups {
            SettingsCard {
                Toggle(isOn: $restoresProtection) {
                    Text("Restore protection on launch")
                }
                Text("Protect your selected drives again when SSD Protect opens or the drives reconnect.")
                    .foregroundStyle(.secondary)
                if restoresProtection && sessionOnlyCount > 0 {
                    Text("\(sessionOnlyCount) session-only. These drives lack a verified, unique identity.")
                        .foregroundStyle(.secondary)
                }
            }
            SettingsCard {
                Toggle(isOn: $hideFinderEject) { Text("Hide Finder Eject on protection changes") }
                Text("Hiding Eject remounts an eligible unencrypted APFS volume. This option applies only to unencrypted volumes.").foregroundStyle(.secondary)
            }
            SettingsCard {
                Toggle(isOn: Binding(
                    get: { finderHelper.requested },
                    set: { enabled in
                        if enabled { finderHelper.requestApproval() }
                        else { model.disableFinderHelper(finderHelper) }
                    }
                )) { Text("Hide Finder Eject on encrypted APFS") }
                .disabled(model.disablingFinderHelper || !model.finderRequests.isEmpty)
                if model.disablingFinderHelper {
                    ProgressView("Checking mounted volumes…").controlSize(.small)
                } else if let message = model.helperSettingsMessage, finderHelper.status == .notRegistered {
                    Text(message).foregroundStyle(.secondary)
                }
                Text("Turning this off lets you restore Finder Eject on eligible mounted volumes before removing the helper.")
                    .foregroundStyle(.secondary)
                FinderApprovalAction(registration: finderHelper)
                    .disabled(model.disablingFinderHelper || !model.finderRequests.isEmpty)
            }
        }
    }

    private var loginDescription: String {
        switch login.status {
        case .notRegistered: return "Open SSD Protect automatically when you sign in to your Mac."
        case .enabled: return "SSD Protect will open when you sign in to your Mac."
        case .requiresApproval: return "Allow SSD Protect in Login Items to finish enabling automatic launch."
        case .notFound: return "macOS couldn’t find this login item. Open the installed copy of SSD Protect and try again."
        @unknown default: return "macOS couldn’t report the login item’s status."
        }
    }
}

private struct SettingsGroups<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 14) { content }
                .padding(18)
        }
        .toggleStyle(SettingsSwitch())
    }
}

private struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) { content }
            .font(.callout)
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct SettingsSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label
                .font(.body.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.regular)
    }
}

private struct AppearancePreview: View {
    let choice: AppIconChoice

    var body: some View {
        Canvas { context, size in
            func window(dark: Bool, in context: GraphicsContext) {
                var drawing = context
                drawing.scaleBy(x: size.width / 132, y: size.height / 62)
                func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                          _ color: Color, radius: CGFloat = 0) {
                    drawing.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                                      cornerRadius: radius), with: .color(color))
                }
                rect(0, 0, 132, 62, dark ? Color(red: 0.17, green: 0.18, blue: 0.26) : Color(red: 0.76, green: 0.84, blue: 0.98))
                rect(13, 11, 125, 60, Color(white: dark ? 0.18 : 0.99), radius: 4)
                rect(13, 11, 125, 13, Color(white: dark ? 0.23 : 0.93), radius: 4)
                for (i, color) in [Color.red, .yellow, .green].enumerated() {
                    rect(19 + CGFloat(i) * 7, 15, 4, 4, color, radius: 2)
                }
                rect(13, 27, 32, 35, Color(white: dark ? 0.15 : 0.91))
                for i in 0..<3 {
                    let y = CGFloat(i) * 7
                    let line = Color(white: dark ? 0.42 : 0.76)
                    rect(19, 33 + y, 18 - CGFloat(i) * 2, 3, line, radius: 1.5)
                    rect(52, 31 + y, [43, 32, 38][i], 3, line, radius: 1.5)
                }
            }
            window(dark: choice == .dark, in: context)
            if choice == .system {
                var half = context
                var triangle = Path()
                triangle.move(to: CGPoint(x: size.width, y: 0))
                triangle.addLine(to: CGPoint(x: size.width, y: size.height))
                triangle.addLine(to: CGPoint(x: 0, y: size.height))
                triangle.closeSubpath()
                half.clip(to: triangle)
                window(dark: true, in: half)
            }
        }
        .aspectRatio(2.13, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .accessibilityHidden(true)
    }
}

private enum SettingsSection: String, CaseIterable {
    case general = "General"
    case protection = "Protection"
    case about = "About"

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .protection: "shield"
        case .about: "info.circle"
        }
    }
}

struct AboutSettings: View {
    @ObservedObject var appIcons: AppIconSettings
    var bundle = Bundle.main

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: appIcons.preview(appIcons.choice))
                .resizable()
                .interpolation(.high)
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text(value("CFBundleDisplayName") ?? value("CFBundleName") ?? "SSD Protect")
                .font(.title.bold())
            if let version = value("CFBundleShortVersionString"), let build = value("CFBundleVersion") {
                Text("Version \(version) (\(build))")
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private func value(_ key: String) -> String? { bundle.object(forInfoDictionaryKey: key) as? String }
}
