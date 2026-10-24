import Foundation

// MARK: - Helpers

// Pitch type code → human-readable name
func pitchTypeName(from code: String?) -> String? {
    guard let c = code else { return nil }
    switch c {
    case "FF": return "4-Seam Fastball"
    case "FT": return "2-Seam Fastball"
    case "SI": return "Sinker"
    case "FC": return "Cutter"
    case "SL": return "Slider"
    case "ST": return "Sweeper"
    case "SV": return "Slurve"
    case "CU": return "Curveball"
    case "KC": return "Knuckle Curve"
    case "CS": return "Slow Curve"
    case "CH": return "Changeup"
    case "FS": return "Splitter"
    case "FO": return "Forkball"
    case "SC": return "Screwball"
    case "EP": return "Eephus"
    case "KN": return "Knuckleball"
    default: return c
    }
}

// Last name only — saves screen real estate. Skips suffixes so "Vladimir Guerrero Jr." → "Guerrero"
func lastName(from fullName: String?) -> String? {
    guard let name = fullName else { return nil }
    let suffixes: Set<String> = ["Jr.", "Jr", "Sr.", "Sr", "II", "III", "IV"]
    let parts = name.split(separator: " ").map(String.init)
    return parts.last(where: { !suffixes.contains($0) }) ?? parts.last
}

// Fraction of the strike zone view's width/height left as margin outside the zone on each side.
// Shared by the pitch-location mapping and StrikeZoneView so dots line up with the drawn zone.
let strikeZoneInset = 0.20

// Half the plate width (8.5") plus a baseball's radius (~1.45"), in feet — a pitch touching
// the edge of the plate is a strike
let plateHalfWidthFeet = 0.83

// MARK: - Schedule Models

struct MLBGame: Identifiable, Codable {
    let gamePk: Int
    let gameDate: String
    let status: GameStatus
    let teams: GameTeams

    var id: Int { gamePk }
    var awayTeam: String { teams.away.team.shortName }
    var homeTeam: String { teams.home.team.shortName }
    var awayScore: Int { teams.away.score ?? 0 }
    var homeScore: Int { teams.home.score ?? 0 }
    var statusCode: String { status.statusCode }
    // abstractGameState covers every live variant (in progress, manager challenge, review, delay…)
    var isLive: Bool { status.abstractGameState.map { $0 == "Live" } ?? ["I", "IR", "IO"].contains(statusCode) }
    var isFinal: Bool { status.abstractGameState.map { $0 == "Final" } ?? ["F", "O"].contains(statusCode) }

    // Local first-pitch time, e.g. "5:08 PM"
    var startTime: String? {
        ISO8601DateFormatter().date(from: gameDate)?.formatted(date: .omitted, time: .shortened)
    }
}

struct GameStatus: Codable {
    let abstractGameState: String?  // "Preview", "Live", "Final"
    let statusCode: String
    let detailedState: String
}

struct GameTeams: Codable {
    let away: GameTeamSide
    let home: GameTeamSide
}

struct GameTeamSide: Codable {
    let score: Int?
    let team: TeamInfo
}

struct TeamInfo: Codable {
    let name: String
    let abbreviation: String?
    let teamCode: String?
    let fileCode: String?

    // Best available short identifier — falls back through several fields
    var shortName: String {
        if let abbr = abbreviation, !abbr.isEmpty { return abbr.uppercased() }
        if let code = fileCode, !code.isEmpty { return code.uppercased() }
        if let tc = teamCode, !tc.isEmpty { return tc.uppercased() }
        // Last resort: take last word of full name (e.g., "Rockies", "Mets")
        return name.split(separator: " ").last.map { String($0).uppercased() } ?? name
    }
}

struct ScheduleResponse: Codable {
    let dates: [ScheduleDate]
}

struct ScheduleDate: Codable {
    let games: [MLBGame]
}

// MARK: - Live Game Models

struct LiveGameResponse: Codable {
    let gameData: LiveGameData?
    let liveData: LiveData
}

struct LiveGameData: Codable {
    let status: GameStatus?
}

struct LiveData: Codable {
    let linescore: Linescore
    let plays: Plays
    let boxscore: Boxscore?
}

// Only used for the current pitcher's game pitch count
struct Boxscore: Codable {
    let teams: BoxscoreTeams?
}

struct BoxscoreTeams: Codable {
    let home: BoxscoreTeam?
    let away: BoxscoreTeam?
}

struct BoxscoreTeam: Codable {
    let players: [String: BoxscorePlayer]?  // keyed "ID<playerId>"
}

struct BoxscorePlayer: Codable {
    let stats: BoxscorePlayerStats?
}

struct BoxscorePlayerStats: Codable {
    let pitching: PitchingStats?
}

struct PitchingStats: Codable {
    let numberOfPitches: Int?
}

struct Linescore: Codable {
    let currentInning: Int?
    let isTopInning: Bool?
    let balls: Int?
    let strikes: Int?
    let outs: Int?
    let teams: LinescoreTeams?
    let offense: Offense?
}

// Runners currently on base; a key is absent when the base is empty
struct Offense: Codable {
    let first: PlayerInfo?
    let second: PlayerInfo?
    let third: PlayerInfo?
}

struct LinescoreTeams: Codable {
    let home: LinescoreTeam
    let away: LinescoreTeam
}

struct LinescoreTeam: Codable {
    let runs: Int?
}

struct Plays: Codable {
    let currentPlay: CurrentPlay?
}

struct CurrentPlay: Codable {
    let count: PlayCount?
    let playEvents: [PlayEvent]?
    let about: AboutPlay?
    let matchup: Matchup?
}

struct AboutPlay: Codable {
    let atBatIndex: Int?
}

struct Matchup: Codable {
    let batter: PlayerInfo?
    let pitcher: PlayerInfo?
    let batSide: HandedInfo?
    let pitchHand: HandedInfo?
}

struct PlayerInfo: Codable {
    let id: Int?
    let fullName: String?
}

struct HandedInfo: Codable {
    let code: String?  // "L" or "R"
}

struct PlayCount: Codable {
    let balls: Int?
    let strikes: Int?
    let outs: Int?
}

struct PlayEvent: Codable {
    let isPitch: Bool?
    let details: PlayEventDetails?
    let pitchData: PitchData?
    let count: PlayCount?
}

struct PlayEventDetails: Codable {
    let description: String?
    let code: String?
    let call: PlayEventCall?
    let isInPlay: Bool?
    let isStrike: Bool?
    let isBall: Bool?
    let type: PitchType?
}

struct PitchType: Codable {
    let code: String?
    let description: String?
}

struct PlayEventCall: Codable {
    let code: String?
    let description: String?
}

struct PitchData: Codable {
    let coordinates: PitchCoordinates?
    let strikeZoneTop: Double?
    let strikeZoneBottom: Double?
    let startSpeed: Double?
    let endSpeed: Double?
}

struct PitchCoordinates: Codable {
    let pX: Double?
    let pZ: Double?
}

// MARK: - Snapshot

struct LiveSnapshot {
    let balls: Int
    let strikes: Int
    let outs: Int
    let inning: Int
    let isTopInning: Bool
    let homeScore: Int
    let awayScore: Int
    let pitches: [LivePitch]
    let atBatIndex: Int
    let batterName: String?
    let pitcherName: String?
    let batSide: String?       // "L" or "R"
    let pitchHand: String?     // "L" or "R"
    let onFirst: Bool
    let onSecond: Bool
    let onThird: Bool
    let isFinal: Bool
    let pitcherPitchCount: Int?  // current pitcher's total this game
}

struct LivePitch: Identifiable {
    let id = UUID()
    let number: Int
    let result: LivePitchResult
    let zoneX: Double?  // 0.0 to 1.0, nil when Statcast has no location yet
    let zoneY: Double?  // 0.0 to 1.0
    let speedMph: Double?
    let pitchType: String?  // human-readable
}

enum LivePitchResult {
    case calledStrike, swingingStrike, ball, foul, inPlay, other

    static func from(code: String?) -> LivePitchResult {
        guard let c = code else { return .other }
        switch c {
        case "C": return .calledStrike
        case "S", "W", "M", "T": return .swingingStrike
        case "B", "*B", "I", "P", "V": return .ball
        case "F", "R": return .foul
        case "X", "D", "E": return .inPlay
        default: return .other
        }
    }
}

// MARK: - Service

struct MLBHTTPError: Error {
    let statusCode: Int
}

class MLBService {

    // Fails on non-2xx so a server error page shows as an HTTP error, not a confusing decode error
    private static func get(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw MLBHTTPError(statusCode: http.statusCode)
        }
        return data
    }

    static func fetchTodaysGames() async throws -> [MLBGame] {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let today = dateFormatter.string(from: Date())

        // hydrate=team is needed for team abbreviations — without it the API only returns id/name
        let urlString = "https://statsapi.mlb.com/api/v1/schedule?sportId=1&date=\(today)&hydrate=team"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }

        let data = try await get(url)
        let decoded = try JSONDecoder().decode(ScheduleResponse.self, from: data)
        return decoded.dates.first?.games ?? []
    }

    // Only the fields the models decode. The full feed is ~900 KB late in a game; this is ~3 KB,
    // which matters when polling every few seconds from a watch.
    private static let liveFields = [
        "gameData", "status", "abstractGameState", "statusCode", "detailedState",
        "liveData", "linescore", "currentInning", "isTopInning", "balls", "strikes", "outs",
        "teams", "home", "away", "runs", "offense", "first", "second", "third", "plays", "currentPlay", "count", "playEvents", "about",
        "atBatIndex", "matchup", "batter", "pitcher", "id", "fullName", "batSide", "pitchHand",
        "code", "isPitch", "details", "call", "description", "type", "isInPlay", "isStrike", "isBall",
        "boxscore", "players", "stats", "pitching", "numberOfPitches",
        "pitchData", "coordinates", "pX", "pZ", "strikeZoneTop", "strikeZoneBottom", "startSpeed", "endSpeed",
    ].joined(separator: ",")

    static func fetchLiveGame(gamePk: Int) async throws -> LiveSnapshot {
        let urlString = "https://statsapi.mlb.com/api/v1.1/game/\(gamePk)/feed/live?fields=\(liveFields)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }

        let data = try await get(url)
        let decoded = try JSONDecoder().decode(LiveGameResponse.self, from: data)

        let line = decoded.liveData.linescore
        let currentPlay = decoded.liveData.plays.currentPlay
        let count = currentPlay?.count
        let matchup = currentPlay?.matchup

        let pitches = extractPitches(from: currentPlay?.playEvents ?? [])

        return LiveSnapshot(
            balls: count?.balls ?? line.balls ?? 0,
            strikes: count?.strikes ?? line.strikes ?? 0,
            outs: count?.outs ?? line.outs ?? 0,
            inning: line.currentInning ?? 1,
            isTopInning: line.isTopInning ?? true,
            homeScore: line.teams?.home.runs ?? 0,
            awayScore: line.teams?.away.runs ?? 0,
            pitches: pitches,
            atBatIndex: currentPlay?.about?.atBatIndex ?? 0,
            batterName: lastName(from: matchup?.batter?.fullName),
            pitcherName: lastName(from: matchup?.pitcher?.fullName),
            batSide: matchup?.batSide?.code,
            pitchHand: matchup?.pitchHand?.code,
            onFirst: line.offense?.first != nil,
            onSecond: line.offense?.second != nil,
            onThird: line.offense?.third != nil,
            isFinal: decoded.gameData?.status?.abstractGameState == "Final",
            pitcherPitchCount: pitchCount(for: matchup?.pitcher?.id, in: decoded.liveData.boxscore)
        )
    }

    private static func pitchCount(for pitcherId: Int?, in boxscore: Boxscore?) -> Int? {
        guard let id = pitcherId, let teams = boxscore?.teams else { return nil }
        let key = "ID\(id)"
        let player = teams.home?.players?[key] ?? teams.away?.players?[key]
        return player?.stats?.pitching?.numberOfPitches
    }

    private static func extractPitches(from events: [PlayEvent]) -> [LivePitch] {
        var pitches: [LivePitch] = []
        var pitchNum = 0

        for event in events {
            guard event.isPitch == true else { continue }
            pitchNum += 1

            let result = LivePitchResult.from(code: event.details?.call?.code ?? event.details?.code)

            // pX: horizontal feet from center of plate (catcher's view)
            // pZ: vertical feet from ground
            // Pitches without a location yet are left off the zone instead of drawn dead center.
            var zoneX: Double?
            var zoneY: Double?
            if let pX = event.pitchData?.coordinates?.pX, let pZ = event.pitchData?.coordinates?.pZ {
                let szTop = event.pitchData?.strikeZoneTop ?? 3.5
                var szBot = event.pitchData?.strikeZoneBottom ?? 1.5
                if szTop - szBot < 0.5 { szBot = szTop - 2.0 }  // guard against bad zone data

                // Map so the zone edges land exactly on the drawn zone (inset..1-inset)
                let inner = 1 - 2 * strikeZoneInset
                let x = 0.5 + (pX / plateHalfWidthFeet) * (inner / 2)
                let y = strikeZoneInset + (szTop - pZ) / (szTop - szBot) * inner
                zoneX = max(0.0, min(1.0, x))
                zoneY = max(0.0, min(1.0, y))
            }

            pitches.append(LivePitch(
                number: pitchNum,
                result: result,
                zoneX: zoneX,
                zoneY: zoneY,
                speedMph: event.pitchData?.startSpeed,
                pitchType: pitchTypeName(from: event.details?.type?.code)
            ))
        }

        return pitches
    }
}
