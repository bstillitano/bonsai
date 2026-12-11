import AppKit
import ServiceManagement
import SwiftUI

// MARK: - Root

struct ContentView: View {
    @Environment(Store.self) var store
    @State private var listHeight: CGFloat = 0
    @State private var window: NSWindow?
    @State private var contentHeight: CGFloat = 0
    var snapshot = false

    private func fit(_ window: NSWindow?, to height: CGFloat) {
        guard let window, height > 0 else { return }
        var frame = window.frame
        let delta = height - window.contentRect(forFrameRect: frame).height
        guard abs(delta) > 0.5 else { return }
        frame.origin.y -= delta
        frame.size.height += delta
        window.setFrame(frame, display: true)
    }

    var body: some View {
        VStack(spacing: 0) {
            Header()
                .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
            HeroCard()
                .padding(.horizontal, 12)
            list
                .padding(.top, 8)
            Footer()
        }
        .frame(width: 420)
        .tint(BonsaiColors.jade)
        .fixedSize(horizontal: false, vertical: true)
        .background(alignment: .top) { Ambient() }
        .background(WindowAccessor { if window !== $0 { window = $0; fit($0, to: contentHeight) } })
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0; fit(window, to: $0) }
        .animation(.smooth(duration: 0.35), value: store.worktrees.map(\.id))
        .overlay {
            if let confirmation = store.confirmation {
                ConfirmationCard(confirmation: confirmation)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
        .animation(.smooth(duration: 0.2), value: store.confirmation != nil)
        .onChange(of: store.pickingFolder) { _, kind in
            guard let kind else { return }
            store.pickingFolder = nil
            window?.close()
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.prompt = kind == .scan ? "Scan" : "Exclude"
                panel.message = kind == .scan ? "Choose a folder to scan for git repositories" : "Choose a folder Bonsai should ignore"
                if panel.runModal() == .OK, let url = panel.url { store.addFolder(url.path, as: kind) }
            }
        }
        .onAppear { store.launchAtLogin = Settings.launchAtLogin }
        .onDisappear { store.confirmation = nil }
    }

    @ViewBuilder private var list: some View {
        if store.worktrees.isEmpty {
            EmptyState(scanning: store.scanning)
                .frame(maxWidth: .infinity, minHeight: 130)
        } else if snapshot {
            rows
        } else {
            ScrollView {
                rows.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
            .scrollIndicators(.never)
            .frame(height: min(max(listHeight, 1), 600))
        }
    }

    private var rows: some View {
        LazyVStack(alignment: .leading, spacing: 1) {
            ForEach(store.byRepo, id: \.0) { repo, items in
                SectionHeader(title: repo, count: items.count, kb: items.reduce(0) { $0 + $1.sizeKB })
                ForEach(items) { WorktreeRow(wt: $0) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { onWindow(view.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { onWindow(view.window) }
    }
}

private struct Ambient: View {
    var body: some View {
        RadialGradient(colors: [BonsaiColors.moss.opacity(0.22), .clear],
                       center: .init(x: 0.1, y: 0), startRadius: 0, endRadius: 280)
            .frame(height: 260)
            .allowsHitTesting(false)
    }
}

// MARK: - Header

private struct Header: View {
    @Environment(Store.self) var store
    @Environment(Updater.self) var updater

    var body: some View {
        HStack(spacing: 10) {
            AppGlyph()
            VStack(alignment: .leading, spacing: 1) {
                Text("Bonsai")
                    .font(.system(size: 13.5, weight: .semibold))
                subtitle
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            Spacer()
            if let version = updater.available {
                Button { updater.install() } label: {
                    Label("Update to \(version)", systemImage: "arrow.down.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(BonsaiColors.jade.opacity(0.18)))
                        .foregroundStyle(BonsaiColors.jade)
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if updater.state == .installing {
                ProgressView().controlSize(.small)
            }
            Button { store.refresh() } label: {
                Image(systemName: "arrow.clockwise")
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: store.scanning)
            }
            .buttonStyle(IconButtonStyle())
            .disabled(store.scanning)
            .help("Rescan")
        }
    }

    @ViewBuilder private var subtitle: some View {
        if store.scanning {
            Text("Scanning…")
        } else if let last = store.lastScan {
            Text("Updated \(Text(last, style: .relative)) ago")
        } else {
            Text("Starting…")
        }
    }
}

private struct AppGlyph: View {
    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
            .resizable()
            .interpolation(.high)
            .frame(width: 34, height: 34)
            .padding(-3)
    }
}

// MARK: - Hero

private struct HeroCard: View {
    @Environment(Store.self) var store

    var body: some View {
        HStack(spacing: 16) {
            DiskRing(free: store.diskFree, total: store.diskTotal, reclaim: store.safeKB * 1024)
                .frame(width: 70, height: 70)
            VStack(alignment: .leading, spacing: 3) {
                Text("RECLAIMABLE")
                    .font(.system(size: 9.5, weight: .semibold)).tracking(1.1)
                    .foregroundStyle(.tertiary)
                Text(store.safeKB > 0 ? Format.size(store.safeKB) : "Nothing to clean")
                    .font(.system(size: store.safeKB > 0 ? 26 : 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(store.safeKB)))
                    .foregroundStyle(store.safeKB > 0 ? AnyShapeStyle(Palette.safe) : AnyShapeStyle(.primary))
                if let result = store.result {
                    Label(result.text, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.safe)
                        .lineLimit(1)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else if let progress = store.progress {
                    Text("\(progress.verb) \(min(progress.done + 1, progress.total)) of \(progress.total)…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let progress = store.progress {
                    ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                        .progressViewStyle(.linear)
                        .tint(Palette.safe)
                        .padding(.top, 4)
                        .animation(.smooth, value: progress.done)
                }
                if !store.ghReady {
                    Label("Install and sign in to gh to detect merged PRs", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCard()
        .animation(.smooth, value: store.safeKB)
        .animation(.smooth, value: store.result)
        .animation(.smooth, value: store.progress?.done)
    }

    private var detail: String {
        let total = store.worktrees.count
        var parts = ["\(store.safe.count) of \(total) safe to remove"]
        if store.buildKB > 0 { parts.append("\(Format.size(store.buildKB)) build output") }
        return parts.joined(separator: " · ")
    }
}

private struct DiskRing: View {
    let free: Int64
    let total: Int64
    let reclaim: Int64

    private var used: CGFloat { total > 0 ? CGFloat(total - free) / CGFloat(total) : 0 }
    private var back: CGFloat { total > 0 ? min(CGFloat(reclaim) / CGFloat(total), used) : 0 }

    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.07), lineWidth: 6)
            Circle()
                .trim(from: 0, to: used - back)
                .stroke(LinearGradient(colors: [.primary.opacity(0.55), .primary.opacity(0.25)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if back > 0.002 {
                Circle()
                    .trim(from: used - back, to: used)
                    .stroke(Palette.safe, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Palette.safe.opacity(0.6), radius: 4)
            }
            VStack(spacing: -1) {
                Text(Format.number(free))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("\(Format.unit(free)) FREE")
                    .font(.system(size: 7.5, weight: .semibold)).tracking(0.8)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(3)
        .help("\(Format.bytes(free)) free of \(Format.bytes(total))")
        .animation(.smooth(duration: 0.6), value: back)
    }
}

// MARK: - List

private struct SectionHeader: View {
    let title: String
    let count: Int
    let kb: Int64

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill").font(.system(size: 9)).foregroundStyle(.tertiary)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
            Spacer()
            Text(Format.size(kb))
                .font(.system(size: 10, weight: .medium)).monospacedDigit()
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 3)
    }
}

struct WorktreeRow: View {
    @Environment(Store.self) var store
    let wt: Worktree
    @State private var hovering = false

    private var busy: Bool { store.busy.contains(wt.path) }
    private var showActions: Bool { hovering && wt.checked && !busy }

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(wt: wt)
            VStack(alignment: .leading, spacing: 2) {
                Text(wt.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(wt.branch ?? "detached HEAD")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            ZStack(alignment: .trailing) {
                Trailing(wt: wt, busy: busy)
                    .opacity(showActions ? 0 : 1)
                    .offset(x: showActions ? -6 : 0)
                if showActions {
                    RowActions(wt: wt)
                        .transition(.opacity.combined(with: .offset(x: 6)))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.primary.opacity(hovering ? 0.055 : 0))
        )
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.smooth(duration: 0.2)) { hovering = h } }
        .opacity(busy ? 0.5 : 1)
        .contextMenu { RowMenu(wt: wt) }
    }
}

private struct StatusDot: View {
    let wt: Worktree
    @State private var pulse = false

    var body: some View {
        let tint = Palette.tint(wt)
        Circle()
            .fill(tint)
            .frame(width: 7, height: 7)
            .shadow(color: wt.checked && wt.verdict.isSafe ? tint.opacity(0.8) : .clear, radius: 3)
            .opacity(wt.checked ? 1 : (pulse ? 0.25 : 0.7))
            .frame(width: 12)
            .onAppear {
                guard !wt.checked else { return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever()) { pulse = true }
            }
            .animation(.smooth, value: wt.checked)
    }
}

private struct Trailing: View {
    let wt: Worktree
    let busy: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if busy {
                ProgressView().controlSize(.small)
            } else {
                Group {
                    if wt.sized {
                        Text(Format.size(wt.sizeKB))
                            .contentTransition(.numericText(value: Double(wt.sizeKB)))
                    } else {
                        Text("—").foregroundStyle(.quaternary)
                    }
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)

                HStack(spacing: 3) {
                    if wt.checked { Image(systemName: Palette.symbol(wt)).font(.system(size: 8.5, weight: .bold)) }
                    Text(wt.checked ? wt.verdict.reason : "Checking")
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Palette.label(wt))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 170, alignment: .trailing)
                .help(wt.locked.map { $0.isEmpty ? "Locked" : "Locked: \($0)" } ?? wt.verdict.reason)
            }
        }
    }
}

private struct RowActions: View {
    @Environment(Store.self) var store
    let wt: Worktree

    var body: some View {
        HStack(spacing: 1) {
            if wt.buildKB > 100_000 && store.progress == nil {
                Button { store.cleanBuild(wt) } label: { Image(systemName: "hammer") }
                    .help("Delete build output (\(Format.size(wt.buildKB)))")
            }
            Button { store.remove([wt]) } label: { Image(systemName: "trash") }
                .help("Remove worktree and local branch")
                .disabled(store.progress != nil)
            Menu { RowMenu(wt: wt) } label: { Image(systemName: "ellipsis") }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .fixedSize()
        }
        .buttonStyle(IconButtonStyle())
        .padding(2)
        .background(Capsule().fill(.primary.opacity(0.06)))
    }
}

private struct RowMenu: View {
    @Environment(Store.self) var store
    let wt: Worktree

    var body: some View {
        if !wt.missing {
            Button("Reveal in Finder", systemImage: "folder") {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: wt.path)
            }
        }
        if let pr = wt.pr, let url = URL(string: pr.url) {
            Button("Open PR #\(pr.number)", systemImage: "arrow.up.forward.square") { NSWorkspace.shared.open(url) }
        }
        Button("Exclude \(wt.repo)", systemImage: "eye.slash") { store.addFolder(wt.repoPath, as: .exclude) }
        Button("Copy Path", systemImage: "doc.on.doc") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(wt.path, forType: .string)
        }
        if wt.buildKB > 0 {
            Divider()
            Button("Delete Build Output (\(Format.size(wt.buildKB)))", systemImage: "hammer") { store.cleanBuild(wt) }
        }
        Divider()
        Button("Remove Worktree…", systemImage: "trash", role: .destructive) { store.remove([wt]) }
    }
}

private struct EmptyState: View {
    let scanning: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: scanning ? "magnifyingglass" : "checkmark.circle")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(.secondary)
                .symbolEffect(.pulse, isActive: scanning)
            Text(scanning ? "Looking for worktrees" : "No extra worktrees")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Confirmation

private struct ConfirmationCard: View {
    @Environment(Store.self) var store
    let confirmation: Confirmation

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(0.32))
                .onTapGesture { store.confirmation = nil }
            VStack(alignment: .leading, spacing: 10) {
                Text(confirmation.title)
                    .font(.system(size: 13.5, weight: .semibold))
                ScrollView {
                    Text(confirmation.message)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 220)
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Spacer()
                    if confirmation.showsCancel {
                        Button("Cancel") { store.confirmation = nil }
                            .buttonStyle(SecondaryButtonStyle())
                            .keyboardShortcut(.cancelAction)
                    }
                    Button(confirmation.button) {
                        store.confirmation = nil
                        confirmation.action(store)
                    }
                    .buttonStyle(PrimaryButtonStyle(destructive: confirmation.destructive))
                }
                .padding(.top, 4)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.regularMaterial))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.primary.opacity(0.16), .primary.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            )
            .shadow(color: .black.opacity(0.3), radius: 18, y: 6)
            .padding(18)
        }
    }
}

// MARK: - Footer

private struct Footer: View {
    @Environment(Store.self) var store

    var body: some View {
        HStack(spacing: 8) {
            SettingsMenu()
            Spacer()
            Button { store.remove(store.safe) } label: {
                if let progress = store.progress {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("\(progress.verb) \(progress.done) of \(progress.total)").monospacedDigit()
                    }
                } else {
                    Text(store.safe.isEmpty ? "Clean Up" : "Clean Up \(store.safe.count)")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(store.safe.isEmpty || store.scanning || store.progress != nil)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(alignment: .top) {
            Rectangle().fill(.primary.opacity(0.07)).frame(height: 0.5)
        }
    }
}

private struct SettingsMenu: View {
    @Environment(Store.self) var store
    @Environment(Updater.self) var updater

    var body: some View {
        menu
    }

    private var menu: some View {
        Menu {
            Menu("Scan Folders") {
                folderItems(store.scanRoots, kind: .scan)
                Divider()
                Button("Add Folder…") { store.pickingFolder = .scan }
            }
            Menu("Excluded Folders") {
                if store.excluded.isEmpty {
                    Text("None")
                } else {
                    folderItems(store.excluded, kind: .exclude)
                }
                Divider()
                Button("Exclude Folder…") { store.pickingFolder = .exclude }
            }
            Toggle("Launch at Login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
            Divider()
            if Updater.repo != nil {
                Button(updateTitle) { updater.available == nil ? updater.check() : updater.install() }
                    .disabled(updater.state == .checking || updater.state == .installing)
            }
            Text("Version \(Updater.current)")
            Divider()
            Button("Quit Bonsai") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(IconButtonStyle())
        .fixedSize()
    }

    @ViewBuilder private func folderItems(_ folders: [String], kind: Store.FolderPick) -> some View {
        ForEach(folders, id: \.self) { folder in
            Menu((folder as NSString).abbreviatingWithTildeInPath) {
                Button("Reveal in Finder") { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folder) }
                Button(kind == .scan ? "Stop Scanning" : "Include Again", role: kind == .scan ? .destructive : nil) {
                    store.removeFolder(folder, from: kind)
                }
                .disabled(kind == .scan && folders.count == 1)
            }
        }
    }

    private var updateTitle: String {
        switch updater.state {
        case .checking: "Checking for Updates…"
        case .available(let v): "Install Update \(v)"
        case .installing: "Installing…"
        case .upToDate: "Up to Date · Check Again"
        case .failed(let message): "\(message) · Retry"
        case .idle: "Check for Updates"
        }
    }
}

// MARK: - Styling

enum Palette {
    static let safe = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.44, green: 0.80, blue: 0.56, alpha: 1)
            : NSColor(red: 0.16, green: 0.55, blue: 0.34, alpha: 1)
    })

    static func tint(_ wt: Worktree) -> Color {
        guard wt.checked else { return .secondary }
        switch wt.verdict {
        case .safe: return safe
        case .review: return .orange
        case .keep: return Color.primary.opacity(0.28)
        }
    }

    static func label(_ wt: Worktree) -> AnyShapeStyle {
        guard wt.checked else { return AnyShapeStyle(.tertiary) }
        switch wt.verdict {
        case .safe: return AnyShapeStyle(safe)
        case .review: return AnyShapeStyle(Color.orange)
        case .keep: return AnyShapeStyle(.tertiary)
        }
    }

    static func symbol(_ wt: Worktree) -> String {
        switch wt.verdict {
        case .safe: return wt.missing ? "questionmark" : "checkmark"
        case .review: return "exclamationmark"
        case .keep: return wt.pr?.state == "OPEN" ? "arrow.triangle.pull" : "pencil"
        }
    }
}

extension View {
    func glassCard() -> some View {
        background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [.primary.opacity(0.14), .primary.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.75)
        )
    }
}

struct IconButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        IconButton(configuration: configuration, enabled: enabled)
    }

    private struct IconButton: View {
        let configuration: Configuration
        let enabled: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(hovering ? .primary : .secondary)
                .frame(width: 26, height: 26)
                .background(
                    Circle().fill(.primary.opacity(configuration.isPressed ? 0.14 : hovering ? 0.08 : 0))
                )
                .contentShape(Circle())
                .opacity(enabled ? 1 : 0.35)
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.12), value: hovering)
        }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var destructive = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(!enabled ? AnyShapeStyle(.tertiary) : destructive ? AnyShapeStyle(.white) : AnyShapeStyle(.background))
            .padding(.horizontal, 16).padding(.vertical, 6.5)
            .background(Capsule().fill(!enabled ? AnyShapeStyle(.primary.opacity(0.06)) : destructive ? AnyShapeStyle(Color.red.gradient) : AnyShapeStyle(.primary)))
            .shadow(color: .black.opacity(enabled ? 0.2 : 0), radius: 4, y: 2)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 14).padding(.vertical, 6.5)
            .background(Capsule().fill(.primary.opacity(configuration.isPressed ? 0.14 : 0.08)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}
