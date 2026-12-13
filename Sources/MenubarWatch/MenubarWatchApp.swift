import AppKit
import ServiceManagement
import SwiftUI

// MARK: - Settings keys

enum Keys {
    static let timeZoneID = "timeZoneID"
    static let label = "label"
    static let use24h = "use24h"
    static let showSeconds = "showSeconds"
    static let showDate = "showDate"
    static let dateStyle = "dateStyle"
}

/// Numeric date formats only: every value has the same length within a locale,
/// so the menu bar item keeps a constant width with a monospaced font.
enum DateStyle: String, CaseIterable, Identifiable {
    case dayMonth
    case weekdayDayMonth
    case dayMonthYear

    var id: Self { self }

    var template: String {
        switch self {
        case .dayMonth: "ddMM"
        case .weekdayDayMonth: "EEEddMM"
        case .dayMonthYear: "ddMMyyyy"
        }
    }
}

// MARK: - Ticker

/// Publishes the current date every second. Added to `.common` run loop mode
/// so the clock keeps ticking while the menu panel is open.
@MainActor
@Observable
final class Ticker {
    var now = Date()
    @ObservationIgnored private var timer: Timer?

    init() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.now = Date() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

// MARK: - Formatting

enum ClockFormat {
    /// `padHour` left-pads a single-digit 12-hour value with a space so the
    /// string length (and the menu bar width) stays the same at 9:59 → 10:00.
    static func time(_ date: Date, in tz: TimeZone, use24h: Bool, seconds: Bool, padHour: Bool = false) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        switch (use24h, seconds) {
        case (true, false): f.dateFormat = "HH:mm"
        case (true, true): f.dateFormat = "HH:mm:ss"
        case (false, false): f.dateFormat = "h:mm a"
        case (false, true): f.dateFormat = "h:mm:ss a"
        }
        let s = f.string(from: date)
        let singleDigitHour = s.firstIndex(of: ":") == s.index(after: s.startIndex)
        return padHour && singleDigitHour ? " " + s : s
    }

    static func shortDate(_ date: Date, in tz: TimeZone, style: DateStyle) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate(style.template)
        return f.string(from: date)
    }

    static func fullDate(_ date: Date, in tz: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale.current
        f.timeZone = tz
        f.dateStyle = .full
        f.timeStyle = .none
        return f.string(from: date)
    }

    static func offset(of tz: TimeZone, at date: Date) -> String {
        let secs = tz.secondsFromGMT(for: date)
        let sign = secs >= 0 ? "+" : "−"
        let h = abs(secs) / 3600
        let m = (abs(secs) % 3600) / 60
        return m == 0 ? "UTC\(sign)\(h)" : String(format: "UTC%@%d:%02d", sign, h, m)
    }
}

// MARK: - App

@main
struct MenubarWatchApp: App {
    @State private var ticker = Ticker()

    var body: some Scene {
        MenuBarExtra {
            SettingsPanel(ticker: ticker)
        } label: {
            ClockLabel(ticker: ticker)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menu bar label

struct ClockLabel: View {
    let ticker: Ticker
    @AppStorage(Keys.timeZoneID) private var timeZoneID = "UTC"
    @AppStorage(Keys.label) private var label = "UTC"
    @AppStorage(Keys.use24h) private var use24h = true
    @AppStorage(Keys.showSeconds) private var showSeconds = false
    @AppStorage(Keys.showDate) private var showDate = false
    @AppStorage(Keys.dateStyle) private var dateStyle = DateStyle.weekdayDayMonth

    private var text: String {
        let tz = TimeZone(identifier: timeZoneID) ?? .gmt
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        var parts: [String] = trimmed.isEmpty ? [] : [trimmed]
        if showDate {
            parts.append(ClockFormat.shortDate(ticker.now, in: tz, style: dateStyle))
        }
        parts.append(ClockFormat.time(ticker.now, in: tz, use24h: use24h, seconds: showSeconds, padHour: true))
        return parts.joined(separator: " ")
    }

    var body: some View {
        let text = text
        Image(nsImage: MenuBarText.image(text))
            .accessibilityLabel(text)
    }
}

/// MenuBarExtra keeps only the string of a `Text` label and drops font
/// modifiers, so the label is rendered to a template image with SF Mono.
@MainActor
enum MenuBarText {
    static func image(_ string: String) -> NSImage {
        let size = NSFont.menuBarFont(ofSize: 0).pointSize
        let renderer = ImageRenderer(
            content: Text(string)
                .font(.system(size: size, weight: .regular, design: .monospaced))
                .foregroundStyle(.black)
        )
        renderer.scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        let image = renderer.nsImage ?? NSImage()
        // Template: the menu bar tints it for light/dark and the highlighted state.
        image.isTemplate = true
        return image
    }
}

// MARK: - Panel

struct SettingsPanel: View {
    let ticker: Ticker
    @AppStorage(Keys.timeZoneID) private var timeZoneID = "UTC"
    @AppStorage(Keys.label) private var label = "UTC"
    @AppStorage(Keys.use24h) private var use24h = true
    @AppStorage(Keys.showSeconds) private var showSeconds = false
    @AppStorage(Keys.showDate) private var showDate = false
    @AppStorage(Keys.dateStyle) private var dateStyle = DateStyle.weekdayDayMonth
    @State private var search = ""

    private static let allIDs = TimeZone.knownTimeZoneIdentifiers.sorted()

    private var filteredIDs: [String] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return Self.allIDs }
        return Self.allIDs.filter {
            $0.localizedCaseInsensitiveContains(q)
                || (TimeZone(identifier: $0)?.abbreviation() ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    private var selection: Binding<String?> {
        Binding(
            get: { timeZoneID },
            set: { newValue in
                guard let newValue else { return }
                timeZoneID = newValue
                // Auto-fill label with the city name for convenience.
                label = Self.cityName(newValue)
            }
        )
    }

    private static func cityName(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id)
            .replacingOccurrences(of: "_", with: " ")
    }

    var body: some View {
        let tz = TimeZone(identifier: timeZoneID) ?? .gmt

        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ClockFormat.time(ticker.now, in: tz, use24h: use24h, seconds: true))
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("\(ClockFormat.fullDate(ticker.now, in: tz)) · \(ClockFormat.offset(of: tz, at: ticker.now))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(timeZoneID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            LabeledContent("Подпись") {
                TextField("напр. NY", text: $label)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
            }

            Toggle("24-часовой формат", isOn: $use24h)
            Toggle("Показывать секунды", isOn: $showSeconds)
            Toggle("Показывать дату", isOn: $showDate)

            Picker("Формат даты", selection: $dateStyle) {
                ForEach(DateStyle.allCases) { style in
                    Text(ClockFormat.shortDate(ticker.now, in: tz, style: style)).tag(style)
                }
            }
            .disabled(!showDate)

            Divider()

            TextField("Поиск часового пояса…", text: $search)
                .textFieldStyle(.roundedBorder)

            List(filteredIDs, id: \.self, selection: selection) { id in
                HStack {
                    Text(id)
                    Spacer()
                    if let z = TimeZone(identifier: id) {
                        Text(ClockFormat.offset(of: z, at: ticker.now))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .tag(id)
            }
            .frame(height: 200)

            HStack(alignment: .firstTextBaseline) {
                LaunchAtLoginToggle()
                Spacer()
                Button("Выйти") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 320)
    }
}

// MARK: - Launch at login

/// Reads the state from `SMAppService` instead of storing it: the user can
/// also turn the login item off in System Settings › General › Login Items.
struct LaunchAtLoginToggle: View {
    @State private var isOn = false
    @State private var needsApproval = false
    @State private var errorText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Открывать при входе", isOn: Binding(get: { isOn }, set: setEnabled))

            if needsApproval {
                HStack(spacing: 4) {
                    Text("Нужно разрешение в настройках.")
                    Button("Открыть") { SMAppService.openSystemSettingsLoginItems() }
                        .buttonStyle(.link)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    private func setEnabled(_ enabled: Bool) {
        errorText = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorText = error.localizedDescription
        }
        refresh()
    }
}
