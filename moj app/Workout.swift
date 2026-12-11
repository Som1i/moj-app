import Foundation
import ImageIO
import SwiftData
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// MARK: - Logged training

/// One gym session.
@Model
final class Workout {
    var title: String
    var date: Date
    var notes: String
    /// Set by "Končaj trening"; with `date` it gives the session length.
    var finishedAt: Date?
    /// The routine this session was started from, if any.
    var routine: Routine?
    @Relationship(deleteRule: .cascade, inverse: \WorkoutEntry.workout)
    var entries: [WorkoutEntry]

    init(title: String = "", date: Date = .now) {
        self.title = title
        self.date = date
        self.notes = ""
        self.entries = []
    }

    var sortedEntries: [WorkoutEntry] { entries.sorted { $0.order < $1.order } }
    var totalSets: Int { entries.reduce(0) { $0 + $1.sets.count } }
    var doneSets: Int { entries.reduce(0) { $0 + $1.sets.filter(\.done).count } }

    /// Started in the last 12 hours and not finished yet.
    var isActive: Bool { finishedAt == nil && date > .now.addingTimeInterval(-12 * 3600) }
    /// Weight × reps over every set, the usual "volume" number.
    var volume: Double { entries.reduce(0) { $0 + $1.volume } }

    var duration: TimeInterval? { finishedAt.map { $0.timeIntervalSince(date) } }

    /// A fresh session with the same exercises and last time's numbers, ready to tick off.
    func repeated() -> Workout {
        let copy = Workout(title: title)
        copy.routine = routine
        copy.entries = sortedEntries.map { entry in
            let new = WorkoutEntry(id: entry.exerciseID, name: entry.exerciseName, order: entry.order,
                                   sets: entry.sets.map { SetLog(reps: $0.reps, weight: $0.weight) })
            return new
        }
        return copy
    }
}

/// One exercise inside a workout, with its sets and notes.
@Model
final class WorkoutEntry {
    var exerciseID: String
    /// Kept so the log still reads right if the library ever changes.
    var exerciseName: String
    var order: Int
    var notes: String
    var sets: [SetLog]
    /// Whether ticking a set starts the rest timer.
    var restOn: Bool = true
    var workout: Workout?

    convenience init(exercise: ExerciseInfo, order: Int, sets: [SetLog] = [SetLog()]) {
        self.init(id: exercise.id, name: exercise.name, order: order, sets: sets)
    }

    init(id: String, name: String, order: Int, sets: [SetLog]) {
        self.exerciseID = id
        self.exerciseName = name
        self.order = order
        self.notes = ""
        self.sets = sets
    }

    var volume: Double { sets.reduce(0) { $0 + Double($1.reps) * $1.weight } }

    /// "3 × 10 · 40 kg", for history lines.
    var summary: String {
        guard !sets.isEmpty else { return "–" }
        let reps = Set(sets.map(\.reps))
        let repsText = reps.count == 1 ? "\(sets.count) × \(sets[0].reps)" : sets.map { "\($0.reps)" }.joined(separator: "/")
        let best = sets.map(\.weight).max() ?? 0
        return best > 0 ? "\(repsText) · \(best.formatted()) kg" : repsText
    }
}

struct SetLog: Codable, Hashable, Identifiable {
    var id = UUID()
    var reps: Int = 10
    var weight: Double = 0
    var done = false

    init(reps: Int = 10, weight: Double = 0) {
        self.reps = reps
        self.weight = weight
    }

    // Sets saved before `done` existed decode as not done.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        reps = try c.decode(Int.self, forKey: .reps)
        weight = try c.decode(Double.self, forKey: .weight)
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
    }
}

// MARK: - Routines

/// A saved workout plan ("Push", "Noge") that starts a session with one tap.
@Model
final class Routine {
    var name: String
    var createdAt: Date
    var items: [RoutineItem]
    @Relationship(deleteRule: .nullify, inverse: \Workout.routine)
    var workouts: [Workout] = []

    init(name: String, items: [RoutineItem] = []) {
        self.name = name
        self.createdAt = .now
        self.items = items
    }

    var lastDone: Date? { workouts.filter { $0.finishedAt != nil }.map(\.date).max() }

    var groups: [MuscleGroup] {
        var seen: [MuscleGroup] = []
        for item in items {
            if let group = ExerciseLibrary.byID[item.exerciseID].flatMap({ MuscleGroup(category: $0.category) }),
               !seen.contains(group) { seen.append(group) }
        }
        return seen
    }

    func makeWorkout() -> Workout {
        let workout = Workout(title: name)
        workout.routine = self
        workout.entries = items.enumerated().map { index, item in
            let entry = WorkoutEntry(id: item.exerciseID, name: item.name, order: index,
                                     sets: item.sets.map { SetLog(reps: $0.reps, weight: $0.weight) })
            entry.notes = item.notes
            entry.restOn = item.restOn
            return entry
        }
        return workout
    }

    /// Saves what was actually lifted back into the plan, Bevel's "Update routine".
    func update(from workout: Workout) {
        items = workout.sortedEntries.map { RoutineItem(entry: $0) }
    }
}

struct RoutineItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var exerciseID: String
    var name: String
    var sets: [SetLog]
    var notes = ""
    var restOn = true

    init(exercise: ExerciseInfo, sets: [SetLog] = [SetLog(), SetLog(), SetLog()]) {
        exerciseID = exercise.id
        name = exercise.name
        self.sets = sets
    }

    init(entry: WorkoutEntry) {
        exerciseID = entry.exerciseID
        name = entry.exerciseName
        sets = entry.sets.map { SetLog(reps: $0.reps, weight: $0.weight) }
        notes = entry.notes
        restOn = entry.restOn
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        exerciseID = try c.decode(String.self, forKey: .exerciseID)
        name = try c.decode(String.self, forKey: .name)
        sets = try c.decodeIfPresent([SetLog].self, forKey: .sets) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        restOn = try c.decodeIfPresent(Bool.self, forKey: .restOn) ?? true
    }
}

// MARK: - Muscle freshness

enum MuscleGroup: String, CaseIterable, Identifiable {
    case chest, back, shoulders, arms, legs, core
    var id: String { rawValue }

    init?(category: String) {
        switch category {
        case "chest": self = .chest
        case "back": self = .back
        case "shoulders": self = .shoulders
        case "upper arms", "lower arms": self = .arms
        case "upper legs", "lower legs": self = .legs
        case "waist": self = .core
        default: return nil
        }
    }

    /// Secondary muscles in the dataset are free text; these catch the common ones.
    init?(muscle: String) {
        let m = muscle.lowercased()
        if m.contains("chest") || m.contains("pector") { self = .chest }
        else if m.contains("lat") || m.contains("back") || m.contains("trap") || m.contains("rhomb") { self = .back }
        else if m.contains("delt") || m.contains("shoulder") { self = .shoulders }
        else if m.contains("bicep") || m.contains("tricep") || m.contains("forearm") || m.contains("brachi") { self = .arms }
        else if m.contains("quad") || m.contains("hamstring") || m.contains("glute") || m.contains("calv") || m.contains("adduct") || m.contains("abduct") { self = .legs }
        else if m.contains("abs") || m.contains("oblique") || m.contains("core") { self = .core }
        else { return nil }
    }

    var title: String {
        switch self {
        case .chest: L("Prsa", "Chest")
        case .back: L("Hrbet", "Back")
        case .shoulders: L("Ramena", "Shoulders")
        case .arms: L("Roke", "Arms")
        case .legs: L("Noge", "Legs")
        case .core: L("Trebuh", "Core")
        }
    }
}

/// An estimate of how rested each muscle group is: every set tires its group, and that wears off over three days.
enum MuscleFreshness {
    static let recoveryHours = 72.0
    /// Fresh sets that count as "fully worked".
    static let threshold = 14.0

    static func freshness(_ workouts: [Workout], now: Date = .now) -> [MuscleGroup: Double] {
        var fatigue: [MuscleGroup: Double] = [:]
        for workout in workouts {
            let hours = now.timeIntervalSince(workout.date) / 3600
            guard hours >= 0, hours < recoveryHours else { continue }
            let decay = 1 - hours / recoveryHours
            for entry in workout.entries {
                guard let info = ExerciseLibrary.byID[entry.exerciseID] else { continue }
                let done = entry.sets.filter(\.done).count
                let sets = Double(done > 0 || workout.isActive ? done : entry.sets.count)
                if let group = MuscleGroup(category: info.category) { fatigue[group, default: 0] += sets * decay }
                for group in Set(info.secondary.compactMap { MuscleGroup(muscle: $0) }) {
                    fatigue[group, default: 0] += sets * decay * 0.5
                }
            }
        }
        return Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map { ($0, 1 - min(1, (fatigue[$0] ?? 0) / threshold)) })
    }

    static func weeklySets(_ workouts: [Workout]) -> [MuscleGroup: Int] {
        var sets: [MuscleGroup: Int] = [:]
        for workout in workouts {
            for entry in workout.entries {
                guard let group = ExerciseLibrary.byID[entry.exerciseID].flatMap({ MuscleGroup(category: $0.category) }) else { continue }
                sets[group, default: 0] += entry.sets.count
            }
        }
        return sets
    }
}

enum TrainingSettings {
    static let restKey = "training.restSeconds"
    static let restOptions = [30, 60, 90, 120, 180, 240]
    static func restLabel(_ seconds: Int) -> String { "\(seconds / 60):\(String(format: "%02d", seconds % 60))" }
}

// MARK: - Exercise library

/// One exercise from the bundled library (exercises-dataset, media © Gym visual).
struct ExerciseInfo: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let category: String
    let equipment: String
    let target: String
    let secondary: [String]
    let steps: [String]
    let image: String
    let gif: String

    static let attribution = "© Gym visual — gymvisual.com"

    func matches(_ query: String) -> Bool {
        let words = query.lowercased().split(separator: " ")
        let haystack = "\(name) \(target) \(equipment) \(category) \(ExerciseLibrary.title(for: category))".lowercased()
        return words.allSatisfy { haystack.contains($0) }
    }
}

enum ExerciseLibrary {
    static let all: [ExerciseInfo] = {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([ExerciseInfo].self, from: data)
        else { return [] }
        return list
    }()

    static let byID: [String: ExerciseInfo] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Body parts in the order a lifter thinks of them.
    static let categories = ["chest", "back", "shoulders", "upper arms", "lower arms", "upper legs", "lower legs", "waist", "cardio", "neck"]

    static func title(for category: String) -> String {
        switch category {
        case "chest": L("Prsa", "Chest")
        case "back": L("Hrbet", "Back")
        case "shoulders": L("Ramena", "Shoulders")
        case "upper arms": L("Roke", "Arms")
        case "lower arms": L("Podlakti", "Forearms")
        case "upper legs": L("Noge", "Legs")
        case "lower legs": L("Meča", "Calves")
        case "waist": L("Trebuh", "Core")
        case "cardio": L("Kardio", "Cardio")
        case "neck": L("Vrat", "Neck")
        default: category.capitalized
        }
    }
}

// MARK: - Media

/// Thumbnails and GIFs come from the dataset's GitHub repo and are kept on disk after the first view.
// shortcut: needs internet the first time each exercise is opened; bundle the 125 MB of GIFs if offline-first matters.
enum ExerciseMedia {
    private static let base = URL(string: "https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/main/")!
    private static let folder: URL = {
        let dir = URL.cachesDirectory.appending(path: "exercise-media", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func data(for path: String) async -> Data? {
        let file = folder.appending(path: path.replacingOccurrences(of: "/", with: "_"))
        if let cached = try? Data(contentsOf: file) { return cached }
        guard let (data, response) = try? await URLSession.shared.data(from: base.appending(path: path)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        try? data.write(to: file, options: .atomic)
        return data
    }
}

/// Shows an exercise's thumbnail, or its looping animation when `animated` is set.
struct ExerciseMediaView: View {
    let exercise: ExerciseInfo
    var animated = false
    @State private var image: PlatformImage?

    var body: some View {
        ZStack {
            Color.white
            if let image {
                AnimatedImage(image: image)
            } else {
                ProgressView().tint(Theme.textMuted)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .task(id: "\(exercise.id)-\(animated)") {
            guard let data = await ExerciseMedia.data(for: animated ? exercise.gif : exercise.image) else { return }
            // Decoding every GIF frame is heavy: do it off the main thread.
            image = await Task.detached(priority: .userInitiated) { Self.decode(data, animated: animated) }.value
        }
        .accessibilityLabel(exercise.name)
    }

    nonisolated private static func decode(_ data: Data, animated: Bool) -> PlatformImage? {
        #if canImport(UIKit)
        guard animated, let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)
        }
        var frames: [UIImage] = []
        var duration = 0.0
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: frame))
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            duration += (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        }
        return UIImage.animatedImage(with: frames, duration: duration)
        #else
        return nil
        #endif
    }
}

#if canImport(UIKit)
typealias PlatformImage = UIImage

/// SwiftUI's Image shows only the first frame of an animated UIImage; UIImageView plays it.
private struct AnimatedImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.image = image
    }
}
#else
typealias PlatformImage = NSImage

private struct AnimatedImage: View {
    let image: NSImage
    var body: some View { Image(nsImage: image).resizable().scaledToFit() }
}
#endif
