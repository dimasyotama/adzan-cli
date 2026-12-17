// adzanwidget pins a prayer-times card to the macOS desktop. Like adzantray it
// holds no schedule logic: it asks the adzand daemon for its status over the
// same local socket and counts down to whatever the daemon says is next.
//
// It is a plain borderless window at desktop level rather than a WidgetKit
// widget: WidgetKit needs Xcode, a signed app bundle and a sandbox that could
// not reach the daemon's socket. Build: swiftc -O -o adzanwidget main.swift
import AppKit
import CoreLocation
import SwiftUI

// MARK: - daemon IPC (mirrors internal/ipc)

struct Status: Decodable {
    let location: String
    let coords: String
    let muted: Bool
    let playing: Bool
    let next_name: String
    let next_at: String
    let today: [String: String]?
}

struct Response: Decodable {
    let ok: Bool
    let error: String?
    let status: Status?
}

struct IPCError: Error, CustomStringConvertible { let description: String }

// Same rules as internal/ipc/addr_unix.go and config.Dir.
func socketPath() -> String {
    let env = ProcessInfo.processInfo.environment
    if let r = env["XDG_RUNTIME_DIR"], !r.isEmpty { return r + "/adzan.sock" }
    if let c = env["XDG_CONFIG_HOME"], !c.isEmpty { return c + "/adzan/adzan.sock" }
    return NSHomeDirectory() + "/.config/adzan/adzan.sock"
}

// send delivers one command and reads the one-line JSON reply.
func send(_ command: String) throws -> Response {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw IPCError(description: "socket failed") }
    defer { close(fd) }

    var tv = timeval(tv_sec: 5, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let path = Array(socketPath().utf8)
    let fits = withUnsafeMutableBytes(of: &addr.sun_path) { buf -> Bool in
        guard path.count < buf.count else { return false }
        buf.copyBytes(from: path)
        return true
    }
    guard fits else { throw IPCError(description: "socket path too long") }
    let connected = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { throw IPCError(description: "daemon not running") }

    let req = Array("{\"command\":\"\(command)\"}\n".utf8)
    guard write(fd, req, req.count) == req.count else { throw IPCError(description: "write failed") }

    var data = Data()
    var buf = [UInt8](repeating: 0, count: 4096)
    while true {
        let n = read(fd, &buf, buf.count)
        if n <= 0 { break }
        data.append(buf, count: n)
    }
    return try JSONDecoder().decode(Response.self, from: data)
}

func parseDate(_ s: String) -> Date? {
    let f = ISO8601DateFormatter()
    if let d = f.date(from: s) { return d }
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.date(from: s)
}

// MARK: - model

final class Model: ObservableObject {
    @Published var status: Status?
    @Published var problem: String?
    @Published var now = Date()
    @Published var place: String? // city name for a coordinates-only setup

    private var placeFor: String?

    private var nextAt: Date?
    private var inFlight = false
    private var ticks = 0

    func start() {
        poll()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            self.ticks += 1
            // Re-ask the daemon every 20s, and as soon as the countdown runs
            // out so it rolls straight over to the following prayer.
            if self.ticks % 20 == 0 || (self.nextAt.map { $0 <= self.now } ?? false) {
                self.poll()
            }
        }
    }

    var remaining: TimeInterval? { nextAt.map { max(0, $0.timeIntervalSince(now)) } }

    func poll() { run("status") }

    func stopAdhan() { run("stop") }

    // run sends command (if it isn't a plain status poll), then refreshes
    // the status. Only polls are deduplicated: a Stop click must never drop.
    // A setup by coordinates labels itself with the raw numbers. Ask macOS
    // (the lookup its Weather widget uses) for the city instead, once per
    // location; a label the user chose, like "City, Country", is kept as is.
    private func resolvePlace(_ st: Status) {
        guard st.location == st.coords else { place = nil; return }
        guard placeFor != st.coords else { return }
        let ll = st.coords.split(separator: ",").compactMap {
            Double($0.trimmingCharacters(in: .whitespaces))
        }
        guard ll.count == 2 else { return }
        placeFor = st.coords
        CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: ll[0], longitude: ll[1])) { marks, _ in
            guard let m = marks?.first else {
                self.placeFor = nil // offline or throttled: retry on a later poll
                return
            }
            self.place = m.locality ?? m.subAdministrativeArea ?? m.administrativeArea
        }
    }

    private func run(_ command: String) {
        if command == "status" {
            guard !inFlight else { return }
            inFlight = true
        }
        DispatchQueue.global().async {
            var problem: String?
            if command != "status" {
                do { problem = try send(command).error } catch { problem = "\(error)" }
            }
            let result = Result { try send("status") }
            DispatchQueue.main.async {
                if command == "status" { self.inFlight = false }
                switch result {
                case .success(let r):
                    self.status = r.status
                    self.problem = r.error
                case .failure(let e):
                    self.status = nil
                    self.problem = "\(e)"
                }
                self.nextAt = self.status.flatMap { parseDate($0.next_at) }
                if let st = self.status { self.resolvePlace(st) }
                if let problem { self.problem = problem }
            }
        }
    }
}

// MARK: - view

let prayers: [(name: String, icon: String)] = [
    ("Fajr", "sunrise.fill"),
    ("Dhuhr", "sun.max.fill"),
    ("Asr", "sun.min.fill"),
    ("Maghrib", "sunset.fill"),
    ("Isha", "moon.stars.fill"),
]

struct WidgetView: View {
    @ObservedObject var model: Model

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            left.frame(width: 190, alignment: .leading)
            right
        }
        .padding(18)
        .frame(width: 440)
        .foregroundColor(.white)
        .background(
            LinearGradient(colors: [Color(red: 0.25, green: 0.52, blue: 0.95),
                                    Color(red: 0.16, green: 0.40, blue: 0.86)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        // Drag to move. isMovableByWindowBackground can't see through SwiftUI's
        // own subviews, so move the window by hand, tracking the pointer in
        // screen space (the view's own coordinates shift as the window moves).
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { _ in
                guard let w = widgetWindow else { return }
                let m = NSEvent.mouseLocation
                let g = grab ?? NSPoint(x: m.x - w.frame.minX, y: m.y - w.frame.minY)
                grab = g
                w.setFrameOrigin(NSPoint(x: m.x - g.x, y: m.y - g.y))
            }
            .onEnded { _ in grab = nil })
        .contextMenu {
            Button("Refresh") { model.poll() }
            Button("Quit Widget") { NSApp.terminate(nil) }
        }
    }

    private var left: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "moon.stars.fill")
                Text("adzan").font(.system(size: 14, weight: .semibold))
                if model.status?.muted == true {
                    Image(systemName: "bell.slash.fill").opacity(0.8)
                }
                Spacer()
                if model.status?.playing == true {
                    Button(action: model.stopAdhan) {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.22)))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let st = model.status, let rem = model.remaining {
                let s = Int(rem)
                HStack(alignment: .top, spacing: 2) {
                    unit(s / 3600, "hours")
                    colon
                    unit(s / 60 % 60, "min")
                    colon
                    unit(s % 60, "sec")
                }
                Text("Until \(st.next_name)").font(.system(size: 15, weight: .semibold))
                Text("\(model.place ?? st.location) • \(dateLabel)")
                    .font(.system(size: 12)).opacity(0.7).lineLimit(1)
            } else {
                Text(model.problem ?? "loading…")
                    .font(.system(size: 13)).opacity(0.85)
                Text("start it with `adzan start`").font(.system(size: 11)).opacity(0.6)
            }
        }
    }

    private var right: some View {
        VStack(spacing: 2) {
            ForEach(prayers, id: \.name) { p in
                let isNext = model.status?.next_name == p.name
                HStack(spacing: 10) {
                    Image(systemName: p.icon)
                        .symbolRenderingMode(.multicolor)
                        .frame(width: 20)
                    Text(p.name).fontWeight(isNext ? .bold : .regular)
                    Spacer()
                    Text(model.status?.today?[p.name] ?? "--:--")
                        .fontWeight(isNext ? .bold : .regular)
                        .monospacedDigit()
                }
                .font(.system(size: 14))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(isNext ? 0.16 : 0))
                        .overlay(Capsule().stroke(Color.white.opacity(isNext ? 0.55 : 0), lineWidth: 1.5))
                )
            }
        }
    }

    private var colon: some View {
        Text(":").font(.system(size: 34, weight: .semibold)).opacity(0.8)
    }

    private func unit(_ v: Int, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(String(format: "%02d", v))
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(label).font(.system(size: 10)).opacity(0.75)
        }
    }

    private var dateLabel: String {
        let f = DateFormatter()
        f.dateFormat = "d MMM"
        return f.string(from: model.now)
    }
}

// MARK: - window

// Lets the card's buttons and drag answer the first click, even though this
// window never becomes key.
final class HostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

weak var widgetWindow: NSWindow?
// Pointer offset inside the window while dragging. A global rather than
// @State: @State is a macro, and the command line tools ship no SwiftUI
// macro plugin. Only touched on the main thread.
var grab: NSPoint?

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private let model = Model()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let host = HostingView(rootView: WidgetView(model: model))
        let size = host.fittingSize

        window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        // Just above the desktop icons, below every normal window.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        if !window.setFrameUsingName("adzanwidget"), let screen = NSScreen.main {
            let v = screen.visibleFrame
            // Top-left: Finder lays desktop icons out from the top-right.
            window.setFrameOrigin(NSPoint(x: v.minX + 24, y: v.maxY - size.height - 24))
        }
        window.setFrameAutosaveName("adzanwidget")
        window.orderFront(nil)
        widgetWindow = window

        model.start()
    }
}

// One widget at a time: a second launch (re-running `adzan widget install`,
// or login while one is already up) exits quietly. The lock is released by
// the kernel when the process dies, so a crash never leaves it stuck.
let lockFD = open((socketPath() as NSString).deletingLastPathComponent + "/widget.lock",
                  O_CREAT | O_RDWR, 0o644)
if lockFD >= 0 && flock(lockFD, LOCK_EX | LOCK_NB) != 0 { exit(0) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // no Dock icon
let delegate = AppDelegate()
app.delegate = delegate
app.run()
