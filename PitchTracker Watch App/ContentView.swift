import SwiftUI
import WatchKit

// MARK: - Pitch result extensions (color + label for UI)

extension LivePitchResult {
    var color: Color {
        switch self {
        case .calledStrike, .swingingStrike: return .red
        case .ball: return .green
        case .foul: return Color(red: 0.78, green: 0.55, blue: 0.13)
        case .inPlay: return .blue
        case .other: return .gray
        }
    }

    // Distinct feel per outcome so you can tell what happened without looking
    var haptic: WKHapticType {
        switch self {
        case .calledStrike, .swingingStrike: return .directionUp
        case .ball: return .directionDown
        case .foul: return .click
        case .inPlay: return .success
        case .other: return .click
        }
    }

    var label: String {
        switch self {
        case .calledStrike: return "Called Strike"
        case .swingingStrike: return "Swinging Strike"
        case .ball: return "Ball"
        case .foul: return "Foul"
        case .inPlay: return "In Play"
        case .other: return "Pitch"
        }
    }
}

// MARK: - Root

struct ContentView: View {
    @State private var selectedGame: MLBGame?

    var body: some View {
        if let game = selectedGame {
            PitchTrackerView(game: game, onBack: { selectedGame = nil })
        } else {
            GameListView(onSelect: { selectedGame = $0 })
        }
    }
}

// MARK: - Game List

struct GameListView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var games: [MLBGame] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    let onSelect: (MLBGame) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("TODAY'S GAMES")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.78, green: 0.72, blue: 0.44))
                    .padding(.bottom, 4)

                if isLoading {
                    ProgressView().padding()
                } else if let err = errorMessage {
                    Text(err)
                        .font(.system(size: 10))
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                    Button("Retry") { Task { await loadGames() } }
                        .font(.system(size: 11, weight: .semibold))
                } else if games.isEmpty {
                    Text("No games today")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                } else {
                    ForEach(games) { game in
                        Button(action: { onSelect(game) }) {
                            GameRowView(game: game)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .task { await loadGames() }
        // Retry on wrist raise after a failure, e.g. once the watch is back near the phone
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && errorMessage != nil { Task { await loadGames() } }
        }
    }

    func loadGames() async {
        isLoading = true
        errorMessage = nil
        do {
            games = try await MLBService.fetchTodaysGames()
        } catch {
            errorMessage = Self.describe(error)
        }
        isLoading = false
    }

    // Say what actually failed so the problem can be fixed from the watch
    static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return "No internet connection.\nCheck Wi-Fi, cellular, or that your iPhone is nearby."
            case .timedOut:
                return "MLB didn't respond in time."
            case .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost:
                return "Couldn't reach MLB (\(urlError.code.rawValue))."
            default:
                return "Network error (\(urlError.code.rawValue))."
            }
        }
        if let httpError = error as? MLBHTTPError {
            return "MLB server error (HTTP \(httpError.statusCode))."
        }
        if error is DecodingError {
            return "Unexpected data from MLB."
        }
        return "Couldn't load games: \(error.localizedDescription)"
    }
}

struct GameRowView: View {
    let game: MLBGame

    var statusBadge: String {
        if game.isLive { return "LIVE" }
        if game.isFinal { return "FINAL" }
        // Postponed, Delayed Start, etc. matter more than the scheduled time
        if !["S", "P"].contains(game.statusCode) { return game.status.detailedState.uppercased() }
        return game.startTime ?? "—"
    }

    var statusColor: Color {
        if game.isLive { return .green }
        if game.isFinal { return .gray }
        return Color(red: 0.78, green: 0.72, blue: 0.44)
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(game.awayTeam) @ \(game.homeTeam)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                if game.isLive || game.isFinal {
                    Text("\(game.awayScore)–\(game.homeScore)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.gray)
                }
            }
            Spacer()
            Text(statusBadge)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(statusColor)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.05))
        .cornerRadius(6)
    }
}

// MARK: - Pitch Tracker

struct PitchTrackerView: View {
    let game: MLBGame
    let onBack: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var snapshot: LiveSnapshot?
    @State private var isLoading = true
    // Bumped when the app becomes active so polling restarts with an immediate fetch on wrist raise
    @State private var pollGeneration = 0
    // Persisted across launches; muting also ends the background session, which only exists for haptics
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true

    var body: some View {
        ScrollView {
            VStack(spacing: 3) {
                // Top bar — back + score line
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left").font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("\(game.awayTeam) \(snapshot?.awayScore ?? 0)–\(snapshot?.homeScore ?? 0) \(game.homeTeam)")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundColor(.gray)
                    Spacer()
                    Button(action: { hapticsEnabled.toggle() }) {
                        Image(systemName: hapticsEnabled ? "bell.fill" : "bell.slash")
                            .font(.system(size: 11))
                            .foregroundColor(hapticsEnabled ? Color(red: 0.78, green: 0.72, blue: 0.44) : .gray)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(hapticsEnabled ? "Mute pitch haptics" : "Unmute pitch haptics")
                }

                if let s = snapshot {
                    // Pitcher line
                    HStack(spacing: 4) {
                        Text(s.pitcherName ?? "—")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if let hand = s.pitchHand {
                            Text("\(hand)HP")
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(.gray)
                        }
                        Spacer()
                        Text("\(s.isTopInning ? "▲" : "▼")\(s.inning)")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundColor(.gray)
                        HStack(spacing: 2) {
                            ForEach(0..<3) { i in
                                Circle()
                                    .fill(i < s.outs ? Color(red: 0.78, green: 0.72, blue: 0.44) : Color.clear)
                                    .overlay(Circle().stroke(Color.gray, lineWidth: 0.8))
                                    .frame(width: 4, height: 4)
                            }
                        }
                    }

                    // Batter line
                    HStack(spacing: 4) {
                        Text(s.batterName ?? "—")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(red: 0.78, green: 0.72, blue: 0.44))
                            .lineLimit(1)
                        if let side = s.batSide {
                            Text("\(side)HB")
                                .font(.system(size: 7, weight: .medium, design: .monospaced))
                                .foregroundColor(.gray)
                        }
                        Spacer()
                        // Count sits on the batter line to leave room for a bigger zone
                        Text("\(s.balls)-\(s.strikes)")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }

                    // Strike zone, centered, with the bases diamond in the spare space to its right
                    HStack(alignment: .top, spacing: 0) {
                        Color.clear.frame(width: 34, height: 1)
                        StrikeZoneView(pitches: s.pitches)
                            .frame(width: 120, height: 98)
                        BasesView(first: s.onFirst, second: s.onSecond, third: s.onThird)
                            .frame(width: 34, height: 26)
                            .padding(.top, 12)
                    }

                    // Latest pitch — result + speed + type
                    if let last = s.pitches.last {
                        VStack(spacing: 1) {
                            Text(last.result.label.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(last.result.color)
                            HStack(spacing: 4) {
                                if let mph = last.speedMph {
                                    Text(String(format: "%.1f", mph) + " mph")
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundColor(.white)
                                }
                                if let type = last.pitchType {
                                    Text(type)
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundColor(.gray)
                                        .lineLimit(1)
                                }
                            }
                        }
                    } else {
                        Text("WAITING FOR PITCH")
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundColor(.gray)
                    }

                    Text("\(s.pitches.count) pitch\(s.pitches.count == 1 ? "" : "es") this AB")
                        .font(.system(size: 7, design: .monospaced))
                        .foregroundColor(Color(red: 0.29, green: 0.38, blue: 0.25))

                    Spacer(minLength: 0)
                } else if isLoading {
                    ProgressView().padding()
                } else {
                    Text("No live data")
                        .font(.system(size: 10))
                        .foregroundColor(.gray)
                }
            }
            .padding(.horizontal, 4)
        }
        // .task cancels automatically when the view goes away
        .task(id: pollGeneration) { await poll() }
        // Keep running with the wrist down for the length of the game
        .task { if !game.isFinal && hapticsEnabled { await BackgroundSession.shared.start() } }
        .onChange(of: hapticsEnabled) { _, enabled in
            if enabled && !game.isFinal && snapshot?.isFinal != true {
                Task { await BackgroundSession.shared.start() }
            } else {
                BackgroundSession.shared.stop()
            }
        }
        .onDisappear { BackgroundSession.shared.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { pollGeneration += 1 }
        }
    }

    func poll() async {
        while !Task.isCancelled {
            do {
                let snap = try await MLBService.fetchLiveGame(gamePk: game.gamePk)
                if hapticsEnabled, let prev = snapshot, let pitch = newPitch(in: snap, since: prev) {
                    WKInterfaceDevice.current().play(pitch.result.haptic)
                }
                snapshot = snap
                if snap.isFinal { BackgroundSession.shared.stop() }
            } catch {
                // Keep showing the last good snapshot; next poll will retry
            }
            isLoading = false
            try? await Task.sleep(for: .seconds(5))
        }
    }

    // The most recent pitch that wasn't in the previous snapshot, if any.
    // Handles new at-bats too, so the first pitch to each batter buzzes.
    private func newPitch(in snap: LiveSnapshot, since prev: LiveSnapshot) -> LivePitch? {
        if snap.atBatIndex == prev.atBatIndex {
            return snap.pitches.count > prev.pitches.count ? snap.pitches.last : nil
        }
        return snap.atBatIndex > prev.atBatIndex ? snap.pitches.last : nil
    }
}

// MARK: - Strike Zone

struct StrikeZoneView: View {
    let pitches: [LivePitch]

    var body: some View {
        GeometryReader { geo in
            // Inner strike zone is the middle 60%; outside that is "out of zone" space
            let innerInset = CGFloat(strikeZoneInset)
            let innerX = geo.size.width * innerInset
            let innerY = geo.size.height * innerInset
            let innerW = geo.size.width * (1 - 2 * innerInset)
            let innerH = geo.size.height * (1 - 2 * innerInset)

            ZStack {
                // 3x3 strike zone grid
                Path { path in
                    path.addRect(CGRect(x: innerX, y: innerY, width: innerW, height: innerH))
                    // Verticals
                    path.move(to: CGPoint(x: innerX + innerW/3, y: innerY))
                    path.addLine(to: CGPoint(x: innerX + innerW/3, y: innerY + innerH))
                    path.move(to: CGPoint(x: innerX + 2*innerW/3, y: innerY))
                    path.addLine(to: CGPoint(x: innerX + 2*innerW/3, y: innerY + innerH))
                    // Horizontals
                    path.move(to: CGPoint(x: innerX, y: innerY + innerH/3))
                    path.addLine(to: CGPoint(x: innerX + innerW, y: innerY + innerH/3))
                    path.move(to: CGPoint(x: innerX, y: innerY + 2*innerH/3))
                    path.addLine(to: CGPoint(x: innerX + innerW, y: innerY + 2*innerH/3))
                }
                .stroke(Color(red: 0.30, green: 0.40, blue: 0.25), lineWidth: 1)

                // Pitch dots
                ForEach(pitches) { pitch in
                    if let x = pitch.zoneX, let y = pitch.zoneY {
                        // Keep the whole dot inside the frame so wild pitches don't spill onto neighbors
                        let r = PitchDotView.size / 2
                        PitchDotView(pitch: pitch)
                            .position(
                                x: min(max(x * geo.size.width, r), geo.size.width - r),
                                y: min(max(y * geo.size.height, r), geo.size.height - r)
                            )
                    }
                }
            }
        }
    }
}

// MARK: - Bases

struct BasesView: View {
    let first: Bool
    let second: Bool
    let third: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                // Shifted right of center to keep clear of dots pinned to the zone's right edge
                let cx = w / 2 + 3
                BaseMarker(occupied: second).position(x: cx, y: h * 0.28)
                BaseMarker(occupied: third).position(x: cx - 10, y: h * 0.72)
                BaseMarker(occupied: first).position(x: cx + 10, y: h * 0.72)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let bases = [(first, "first"), (second, "second"), (third, "third")]
            .filter(\.0).map(\.1)
        return bases.isEmpty ? "Bases empty" : "Runners on " + bases.joined(separator: " and ")
    }
}

struct BaseMarker: View {
    let occupied: Bool

    var body: some View {
        Rectangle()
            .fill(occupied ? Color(red: 0.78, green: 0.72, blue: 0.44) : Color.clear)
            .overlay(Rectangle().stroke(occupied ? Color.clear : Color.gray, lineWidth: 1))
            .frame(width: 9, height: 9)
            .rotationEffect(.degrees(45))
    }
}

struct PitchDotView: View {
    static let size: CGFloat = 14
    let pitch: LivePitch

    var body: some View {
        ZStack {
            Circle()
                .fill(pitch.result.color)
                .frame(width: Self.size, height: Self.size)
            Text("\(pitch.number)")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
        }
    }
}

#Preview {
    ContentView()
}
