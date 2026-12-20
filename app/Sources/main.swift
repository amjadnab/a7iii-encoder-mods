// a7 III Cine — native SwiftUI control app for the a7III encoder mods.
// Runs re/run.sh via sudo (NOPASSWD rule /etc/sudoers.d/a7iii-race) and streams
// the claim-race live, in-app. No Terminal. RAM mods revert on battery pull.
import SwiftUI
import AppKit

// Build-time default (build.sh may rewrite this line). Resolved/overridden at runtime
// so the prebuilt app works on any Mac, not just the machine it was compiled on.
let RUN_SH_BUILTIN = "/Users/amjad/sony-a7iii/re/run.sh"

enum RunSh {
    static let key = "runShPath"
    // First existing run.sh: saved choice, build-time path, then common clone locations.
    static func resolve() -> String? {
        let fm = FileManager.default
        if let saved = UserDefaults.standard.string(forKey: key), fm.isExecutableFile(atPath: saved) { return saved }
        let home = fm.homeDirectoryForCurrentUser.path
        for c in [RUN_SH_BUILTIN, "\(home)/a7iii-encoder-mods/run.sh", "\(home)/sony-a7iii/re/run.sh"]
        where fm.isExecutableFile(atPath: c) { return c }
        return nil
    }
    // Ask the user to point at their clone's run.sh; persist the choice.
    @MainActor static func choose() -> String? {
        let panel = NSOpenPanel()
        panel.title = "Select run.sh from your a7iii-encoder-mods clone"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        UserDefaults.standard.set(url.path, forKey: key)
        return url.path
    }
}

// MARK: - Model

enum ModeKind { case apply, flash, revertRAM, revertFlash }

struct Mode: Identifiable {
    let id = UUID()
    let kind: ModeKind
    let cmd: String
    let icon: String
    let title: String
    let subtitle: String
    let tint: Color
    let destructive: Bool
}

let MODES: [Mode] = [
    Mode(kind: .apply, cmd: "trip", icon: "camera.aperture",
         title: "Apply mods",
         subtitle: "HD 4:2:2 10-bit (25/50/100p) + 4K stock, short-GOP · RAM only",
         tint: .blue, destructive: false),
    Mode(kind: .flash, cmd: "flash-trip", icon: "internaldrive",
         title: "Make permanent",
         subtitle: "Flash HD 4:2:2 + 4K stock · survives battery pull",
         tint: .indigo, destructive: false),
    Mode(kind: .revertRAM, cmd: "all-off", icon: "arrow.uturn.backward",
         title: "Revert RAM mods",
         subtitle: "Back to stock · this power cycle",
         tint: .secondary, destructive: false),
    Mode(kind: .revertFlash, cmd: "flash-all-off", icon: "trash.slash",
         title: "Revert flash",
         subtitle: "Undo Make permanent · restore stock flash",
         tint: .orange, destructive: true),
]

enum RunState: Equatable {
    case idle
    case running
    case success(String)   // VERDICT READY / NOCHANGE
    case failure(String)   // ABORT / nonzero exit
}

// MARK: - Runner

@MainActor
final class Runner: ObservableObject {
    @Published var log: String = ""
    @Published var state: RunState = .idle
    @Published var activeMode: Mode? = nil
    private var task: Process?

    func run(_ mode: Mode) {
        guard state != .running else { return }
        guard let runsh = RunSh.resolve() ?? RunSh.choose() else {
            activeMode = mode
            log = "run.sh not found. Place your a7iii-encoder-mods clone at ~/a7iii-encoder-mods, or pick run.sh when prompted.\n"
            state = .failure("run.sh not found")
            return
        }
        activeMode = mode
        log = ""
        state = .running

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sudo \(shellQuote(runsh)) \(mode.cmd) 2>&1"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        task = p

        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty, let s = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in self?.append(s) }
        }
        p.terminationHandler = { [weak self] proc in
            Task { @MainActor in self?.finish(exit: proc.terminationStatus) }
        }
        do { try p.run() } catch {
            append("Failed to launch run.sh: \(error.localizedDescription)\n")
            state = .failure("launch failed")
        }
    }

    func cancel() {
        task?.terminate()
        task = nil
        if state == .running { state = .idle }
        activeMode = nil
        log = ""
    }

    func reset() {
        state = .idle
        activeMode = nil
        log = ""
    }

    private func append(_ s: String) {
        log += s
        // keep the tail bounded
        if log.count > 20000 { log = String(log.suffix(18000)) }
    }

    private func finish(exit code: Int32) {
        task = nil
        let up = log.uppercased()
        if up.contains("VERDICT READY") || up.contains("FLASH DONE") || up.contains("ALL DONE") {
            state = .success("Done")
        } else if up.contains("NOCHANGE") || up.contains("NOTHING TO DO") || up.contains("ALREADY") {
            state = .success("Already set")
        } else if up.contains("ABORT") || up.contains("MISMATCH") || up.contains("TIMED OUT") || code != 0 {
            state = .failure(up.contains("ABORT") ? "Aborted — battery-pull 10s and retry" :
                             code != 0 ? "Exited with code \(code)" : "Did not complete")
        } else {
            state = .success("Finished")
        }
    }
}

func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

// MARK: - UI

struct RootView: View {
    @StateObject private var runner = Runner()

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor).ignoresSafeArea()
            VStack(spacing: 0) {
                Header()
                Divider().opacity(0.5)
                if runner.state == .idle {
                    ChooserView(runner: runner)
                        .transition(.opacity)
                } else {
                    RunView(runner: runner)
                        .transition(.opacity)
                }
            }
        }
        .frame(minWidth: 540, idealWidth: 560, minHeight: 600, idealHeight: 640)
        .animation(.easeInOut(duration: 0.22), value: runner.state)
    }
}

struct Header: View {
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.blue.gradient)
                    .frame(width: 44, height: 44)
                Image(systemName: "camera.aperture")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("a7 III Cine").font(.system(size: 20, weight: .bold))
                Text("4:2:2 10-bit encoder mods").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20).padding(.top, 30).padding(.bottom, 14)
    }
}

struct Checklist: View {
    let items = ["Camera ON", "USB → Mass Storage", "Plugged in"]
    var body: some View {
        HStack(spacing: 14) {
            ForEach(items, id: \.self) { t in
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 12))
                    Text(t).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }
}

struct ChooserView: View {
    @ObservedObject var runner: Runner
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Checklist().padding(.top, 16)
                ForEach(MODES) { mode in
                    ActionCard(mode: mode) { runner.run(mode) }
                }
                Text("RAM mods revert on battery pull. “Make permanent” writes flash — recovery is Revert flash or a Sony firmware update.")
                    .font(.system(size: 11)).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
    }
}

struct ActionCard: View {
    let mode: Mode
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(mode.tint.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Image(systemName: mode.icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(mode.tint == .secondary ? Color.secondary : mode.tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                    Text(mode.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.06), radius: 4, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(mode.destructive ? Color.orange.opacity(0.25) : Color.primary.opacity(0.06), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverCardStyle())
    }
}

// Press/hover feedback without @State (button style gets isPressed for free).
struct HoverCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct RunView: View {
    @ObservedObject var runner: Runner
    var body: some View {
        VStack(spacing: 0) {
            StatusBar(runner: runner).padding(.horizontal, 20).padding(.vertical, 14)
            LogView(text: runner.log)
                .padding(.horizontal, 20)
            HStack {
                if runner.state == .running {
                    Label("Flip power OFF → ON every ~2s until it says CLAIMED", systemImage: "bolt.circle")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                if runner.state == .running {
                    Button("Cancel") { runner.cancel() }.keyboardShortcut(.cancelAction)
                } else {
                    Button("Done") { runner.reset() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
    }
}

struct StatusBar: View {
    @ObservedObject var runner: Runner
    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 1) {
                Text(runner.activeMode?.title ?? "").font(.system(size: 14, weight: .semibold))
                Text(statusText).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
    @ViewBuilder var icon: some View {
        switch runner.state {
        case .running:
            ProgressView().controlSize(.small).frame(width: 24, height: 24)
        case .success:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(.green)
        case .failure:
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 22)).foregroundStyle(.orange)
        case .idle:
            EmptyView()
        }
    }
    var statusText: String {
        switch runner.state {
        case .running: return "Working — waiting for the camera…"
        case .success(let s): return s
        case .failure(let s): return s
        case .idle: return ""
        }
    }
}

struct LogView: View {
    let text: String
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Text(text.isEmpty ? "Starting…" : text)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
                    .id("log")
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            )
            .onChange(of: text) { _, _ in withAnimation { proxy.scrollTo("log", anchor: .bottom) } }
        }
    }
}

// MARK: - App

@main
struct A7Cine: App {
    var body: some Scene {
        WindowGroup("a7 III Cine") {
            RootView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 560, height: 640)
    }
}
