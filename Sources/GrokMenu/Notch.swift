import AppKit
import SwiftUI

/// One bot line in the notch panel.
struct NotchRow: Identifiable, Equatable {
    enum Kind { case working, waiting, finished, failed, unread, idle }
    var bot: Bot
    var text: String
    var kind: Kind
    /// When a finished or failed turn ended.
    var since: Date?
    var unread = 0
    var id: String { bot.id }
}

/// Message with a button shown at the bottom of the panel (e.g. "Live status is off").
struct NotchNotice: Equatable {
    var text: String
    var action: String
}

final class NotchModel: ObservableObject {
    @Published var active: [NotchRow] = []
    @Published var others: [NotchRow] = []
    @Published var primary: NotchRow?
    @Published var notice: NotchNotice?
    @Published var unreadTotal = 0
    @Published var isExpanded = false
    /// The camera housing, or on displays without one the idle pill drawn in the menu bar.
    @Published var notch = CGSize(width: 185, height: 32)
    /// False on displays without a camera housing. The pill then floats in the menu bar and,
    /// with nothing to route around, shows the status text inside it.
    @Published var hasHardwareNotch = true

    var openBot: (String) -> Void = { _ in }
    var runNoticeAction: () -> Void = {}
    var openApp: () -> Void = {}
    var quit: () -> Void = {}

    static let maxRows = 7
    static let activeRowHeight: CGFloat = 48
    static let idleRowHeight: CGFloat = 42
    static let labelHeight: CGFloat = 20
    static let sectionGap: CGFloat = 8
    static let noticeHeight: CGFloat = 38
    static let sidePadding: CGFloat = 14
    static let bottomPadding: CGFloat = 12

    /// Outward flare where the shape meets the screen edge. The floating pill has none.
    var flare: CGFloat { hasHardwareNotch ? 6 : 0 }
    /// Gap between the screen edge and the floating pill.
    var topGap: CGFloat { hasHardwareNotch ? 0 : 2.5 }
    /// Space above the first line of the open panel.
    var topInset: CGFloat { hasHardwareNotch ? notch.height + 8 : 14 }

    /// Size of the black shape when the pointer is elsewhere: the bare notch or idle pill, grown
    /// to fit the active bot while one is working.
    var collapsedSize: CGSize {
        guard let primary else { return notch }
        guard hasHardwareNotch else {
            let text = Self.pillText(primary) as NSString
            let textWidth = ceil(text.size(withAttributes: [.font: Self.pillFont]).width)
            let count: CGFloat = (primary.kind == .unread ? unreadTotal : active.count) > 1 ? 13 : 0
            return CGSize(width: 5 + 16 + 6 + textWidth + 9 + 11 + count + 10, height: notch.height)
        }
        return CGSize(width: notch.width + 2 * wingWidth, height: notch.height)
    }

    var wingWidth: CGFloat { notch.height + 6 }

    static let pillFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    static func pillText(_ row: NotchRow) -> String { row.text.truncated(34) }

    var expandedSize: CGSize {
        var height = topInset + Self.bottomPadding
        if !active.isEmpty { height += Self.labelHeight + CGFloat(active.count) * Self.activeRowHeight }
        if !active.isEmpty && !others.isEmpty { height += Self.sectionGap }
        if !others.isEmpty { height += Self.labelHeight + CGFloat(others.count) * Self.idleRowHeight }
        if notice != nil || (active.isEmpty && others.isEmpty) { height += Self.noticeHeight }
        return CGSize(width: hasHardwareNotch ? max(360, notch.width + 170) : 340, height: height)
    }
}

/// Outline of the black shape. Over a camera housing it is square against the screen edge with
/// small outward flares; in the menu bar it is a free-floating continuous-corner pill.
struct NotchShape: Shape {
    var flare: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard flare > 0 else {
            return RoundedRectangle(cornerRadius: min(radius, rect.height / 2), style: .continuous).path(in: rect)
        }
        let t = flare, b = min(radius, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t), control: CGPoint(x: rect.minX + t, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        path.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY), control: CGPoint(x: rect.minX + t, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b), control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - t, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

private extension NotchRow.Kind {
    var color: Color {
        switch self {
        case .working, .finished: return Color(red: 0.24, green: 0.80, blue: 0.52)
        case .waiting: return Color(red: 1.0, green: 0.62, blue: 0.18)
        case .failed: return Color(red: 1.0, green: 0.36, blue: 0.36)
        case .unread: return Color(red: 0.30, green: 0.63, blue: 1.0)
        case .idle: return Color.white.opacity(0.5)
        }
    }
}

private struct PulseDot: View {
    var color: Color
    @State private var dim = false

    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7)
            .opacity(dim ? 0.3 : 1)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: dim)
            .onAppear { dim = true }
    }
}

/// The small mark at the trailing edge: pulsing while a bot is busy, a tick or cross once its
/// turn ended, a steady dot with a count for unread messages.
private struct StatusBadge: View {
    var kind: NotchRow.Kind
    var count = 0

    var body: some View {
        HStack(spacing: 4) {
            switch kind {
            case .working, .waiting: PulseDot(color: kind.color)
            case .finished: Image(systemName: "checkmark.circle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(kind.color)
            case .failed: Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(kind.color)
            case .unread: Circle().fill(kind.color).frame(width: 7, height: 7)
            case .idle: EmptyView()
            }
            if count > 1 {
                Text("\(count)").font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }
}

private struct SectionLabel: View {
    var text: String
    var color: Color

    var body: some View {
        Text(text).font(.system(size: 11, weight: .bold)).kerning(0.4).foregroundStyle(color)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: NotchModel.labelHeight, maxHeight: NotchModel.labelHeight, alignment: .leading)
    }
}

/// One bot. Active bots sit on a tinted card; the rest only light up under the pointer.
private struct BotRowView: View {
    var row: NotchRow
    var isAnimating: Bool
    var open: () -> Void
    @State private var hovering = false
    @State private var gaze: CGPoint?

    private var isActive: Bool { row.kind != .idle }
    private var avatarSize: CGFloat { isActive ? 28 : 26 }

    var body: some View {
        HStack(spacing: 10) {
            CharacterView(bot: row.bot, size: avatarSize, kind: row.kind, since: row.since, gaze: gaze,
                          isAnimating: isAnimating)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(row.bot.name).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isActive ? row.kind.color : .white)
                    if row.unread > 0 { StatusBadge(kind: .unread, count: row.unread) }
                }
                Text(row.text.isEmpty ? "No messages yet" : row.text).font(.system(size: 12))
                    .foregroundStyle(isActive ? row.kind.color.opacity(0.8) : Color.white.opacity(0.5))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if isActive { StatusBadge(kind: row.kind) }
        }
        .padding(.leading, 8).padding(.trailing, isActive ? 12 : 8)
        .frame(height: (isActive ? NotchModel.activeRowHeight : NotchModel.idleRowHeight) - 4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(
                isActive ? row.kind.color.opacity(hovering ? 0.24 : 0.15) : Color.white.opacity(hovering ? 0.1 : 0))
        )
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                if !hovering { Haptics.tap(soft: true) }
                hovering = true
                // The character watches the pointer: direction from its face, eased by distance.
                let face = CGPoint(x: 8 + avatarSize / 2, y: (isActive ? NotchModel.activeRowHeight : NotchModel.idleRowHeight) / 2 - 2)
                gaze = CGPoint(x: (point.x - face.x) / 140, y: (point.y - face.y) / 24)
            case .ended:
                hovering = false
                gaze = nil
            }
        }
        .onTapGesture(perform: open)
        .frame(height: isActive ? NotchModel.activeRowHeight : NotchModel.idleRowHeight)
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

struct NotchView: View {
    @ObservedObject var model: NotchModel

    // Measured from Alcove at 60 fps: opening overshoots by about 9% and peaks after 0.26 s,
    // closing settles without overshoot in roughly 0.45 s.
    private static let open = Animation.spring(response: 0.42, dampingFraction: 0.62)
    private static let close = Animation.spring(response: 0.37, dampingFraction: 1)

    var body: some View {
        let isOpen = model.isExpanded
        let size = isOpen ? model.expandedSize : model.collapsedSize
        let radius: CGFloat = isOpen ? 34 : (model.hasHardwareNotch ? 10 : size.height / 2)
        let shape = NotchShape(flare: model.flare, radius: radius)
        ZStack(alignment: .top) {
            collapsed
                .opacity(isOpen ? 0 : 1).blur(radius: isOpen ? 8 : 0)
            expanded
                .scaleEffect(isOpen ? 1 : 0.4, anchor: .top)
                .blur(radius: isOpen ? 0 : 14)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
        }
        .frame(width: size.width + 2 * model.flare, height: size.height, alignment: .top)
        .background(Color.black)
        .clipShape(shape)
        .contentShape(shape)
        .contextMenu {
            Button("Open Grok Bot") { model.openApp() }
            Divider()
            Button("Quit Grok Menu") { model.quit() }
        }
        .shadow(color: .black.opacity(isOpen ? 0.38 : 0), radius: 22, y: 12)
        .padding(.top, model.topGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(isOpen ? Self.open : Self.close, value: isOpen)
        .animation(Self.close, value: model.collapsedSize)
        .animation(Self.close, value: model.expandedSize)
        .environment(\.colorScheme, .dark)
    }

    /// What the closed shape shows while a bot is active: avatar and task inside the floating
    /// pill, or avatar and a dot on either side of a camera housing.
    @ViewBuilder
    private var collapsed: some View {
        if let primary = model.primary {
            let waiting = model.active.contains { $0.kind == .waiting }
            let busy = primary.kind == .working || primary.kind == .waiting
            let badge = StatusBadge(kind: busy && waiting ? .waiting : primary.kind,
                                    count: primary.kind == .unread ? model.unreadTotal : model.active.count)
            let animating = !model.isExpanded
            if model.hasHardwareNotch {
                HStack(spacing: 0) {
                    CharacterView(bot: primary.bot, size: 20, kind: primary.kind, since: primary.since, isAnimating: animating)
                        .frame(width: model.wingWidth)
                    Spacer(minLength: model.notch.width)
                    badge.frame(width: model.wingWidth)
                }
                .frame(width: model.collapsedSize.width, height: model.notch.height)
            } else {
                HStack(spacing: 0) {
                    CharacterView(bot: primary.bot, size: 16, kind: primary.kind, since: primary.since, isAnimating: animating)
                    Text(NotchModel.pillText(primary)).font(Font(NotchModel.pillFont))
                        .foregroundStyle(.white).lineLimit(1).fixedSize().padding(.leading, 6)
                    Spacer(minLength: 9)
                    badge
                }
                .padding(.leading, 5).padding(.trailing, 10)
                .frame(width: model.collapsedSize.width, height: model.notch.height)
            }
        }
    }

    private var expanded: some View {
        let size = model.expandedSize
        return VStack(spacing: 0) {
            if !model.active.isEmpty {
                SectionLabel(text: "ACTIVE", color: NotchRow.Kind.working.color)
                ForEach(model.active) { row in BotRowView(row: row, isAnimating: model.isExpanded) { model.openBot(row.id) } }
            }
            if !model.active.isEmpty && !model.others.isEmpty {
                Spacer().frame(height: NotchModel.sectionGap)
            }
            if !model.others.isEmpty {
                SectionLabel(text: "RECENT", color: .white.opacity(0.45))
                ForEach(model.others) { row in BotRowView(row: row, isAnimating: model.isExpanded) { model.openBot(row.id) } }
            }

            if let notice = model.notice {
                HStack {
                    Text(notice.text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Text(notice.action).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                        .contentShape(Capsule())
                        .onTapGesture { model.runNoticeAction() }
                }
                .padding(.horizontal, 8).frame(height: NotchModel.noticeHeight)
            } else if model.active.isEmpty && model.others.isEmpty {
                Text("No bots found. Open Grok Bot and sign in.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    .frame(height: NotchModel.noticeHeight)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NotchModel.sidePadding)
        .padding(.top, model.topInset)
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}

private final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Without this AppKit pushes the window down below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Owns the window that sits over the hardware notch. It is as large as the expanded panel and
/// lets clicks through except while the pointer is over the black shape.
final class NotchController {
    let model = NotchModel()
    /// Keeps the panel open regardless of the pointer (`--expanded`, for screenshots).
    var pinExpanded = false
    private(set) var isAvailable = false

    private var panel: NotchPanel?
    private var monitors: [Any] = []
    private var screenTop: CGFloat = 0
    private var isSuppressed = false
    private var centerX: CGFloat = 0

    private static let windowSize = CGSize(width: 600, height: 620)

    func start() {
        layout()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.layout() }

        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.trackPointer() }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.trackPointer()
            return event
        }) {
            monitors.append(local)
        }
        trackPointer()
    }

    /// Places the window at the top centre of the primary display: over the camera housing when
    /// it has one, otherwise as a small pill in the menu bar.
    private func layout() {
        guard let screen = NSScreen.screens.first else {
            isAvailable = false
            panel?.orderOut(nil)
            return
        }
        let left = screen.auxiliaryTopLeftArea?.width ?? 0
        let right = screen.auxiliaryTopRightArea?.width ?? 0
        if screen.safeAreaInsets.top > 0, left > 0, right > 0 {
            let width = screen.frame.width - left - right
            model.hasHardwareNotch = true
            model.notch = CGSize(width: width, height: screen.safeAreaInsets.top)
            centerX = screen.frame.minX + left + width / 2
        } else {
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            model.hasHardwareNotch = false
            model.notch = CGSize(width: 74, height: (menuBar > 20 ? menuBar : 30) - 5.5)
            centerX = screen.frame.midX
        }
        screenTop = screen.frame.maxY

        let panel = self.panel ?? makePanel()
        self.panel = panel
        let size = Self.windowSize
        panel.setFrame(NSRect(x: centerX - size.width / 2, y: screenTop - size.height,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        isAvailable = true
    }

    private func makePanel() -> NotchPanel {
        let panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .mainMenu + 3
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.contentView = FirstMouseHostingView(rootView: NotchView(model: model))
        return panel
    }

    /// Closes the panel after a click and keeps it closed until the pointer has moved off it,
    /// so it does not sit on top of the pop-out it just opened.
    func dismiss() {
        isSuppressed = true
        model.isExpanded = false
        panel?.ignoresMouseEvents = true
    }

    /// Where a pop-out should be centred: just below the closed pill, in screen points from
    /// the top left of the primary display.
    var popoutAnchor: CGPoint {
        CGPoint(x: centerX, y: model.topGap + model.notch.height + 34)
    }

    private func trackPointer() {
        guard isAvailable, let panel else { return }
        if isSuppressed {
            let open = model.expandedSize
            let area = NSRect(x: centerX - open.width / 2, y: screenTop - open.height - model.topGap,
                              width: open.width, height: open.height + model.topGap + 4)
            if area.contains(NSEvent.mouseLocation) { return }
            isSuppressed = false
        }
        let size = model.isExpanded ? model.expandedSize : model.collapsedSize
        // A little slack once open so the panel does not close on the way to a row.
        let pad: CGFloat = model.isExpanded ? 10 : 0
        let height = size.height + model.topGap
        let rect = NSRect(x: centerX - size.width / 2 - pad, y: screenTop - height - pad,
                          width: size.width + 2 * pad, height: height + pad + 4)
        let inside = pinExpanded || rect.contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !inside
        guard inside != model.isExpanded else { return }
        model.isExpanded = inside
        if inside { Haptics.tap() }
    }
}
