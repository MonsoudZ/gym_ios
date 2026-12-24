import Foundation

nonisolated struct ExerciseSpec: Hashable, Sendable {
    var name: String
    var muscles: [MuscleWeight]
    var repRangeLow: Int
    var repRangeHigh: Int
    var setCount: Int
    var increment: Double
}

/// One day of a built-in split, by library exercise name. Only the seeding path reads these;
/// once seeded, a `Program` refers to its exercises by id.
nonisolated struct BuiltInDay: Hashable, Sendable {
    var name: String
    var exerciseNames: [String]
    /// Exercises done as a superset with the one after them (DESIGN.md §2.7).
    var supersetWithNext: [String] = []
    /// Sets on this day where they differ from the exercise's own count, by exercise name.
    var sets: [String: Int] = [:]

    /// The day's exercises from the library, with this day's set counts.
    var specs: [ExerciseSpec] {
        exerciseNames.compactMap(ExerciseLibrary.spec).map { spec in
            var spec = spec
            if let count = sets[spec.name] { spec.setCount = count }
            return spec
        }
    }
}

nonisolated struct BuiltInProgram: Hashable, Sendable {
    var name: String
    /// Who it is for, how the days rotate and what the weekly volume looks like. Shown wherever a
    /// program is chosen, and copied onto the seeded `Program`.
    var summary: String = ""
    var days: [BuiltInDay]
}

nonisolated enum ExerciseLibrary {
    private static func m(_ muscle: Muscle, _ weight: Double = 1) -> MuscleWeight { MuscleWeight(muscle: muscle, weight: weight) }
    private static func ex(_ name: String, _ muscles: [MuscleWeight], _ low: Int, _ high: Int, sets: Int = 3, inc: Double) -> ExerciseSpec {
        ExerciseSpec(name: name, muscles: muscles, repRangeLow: low, repRangeHigh: high, setCount: sets, increment: inc)
    }

    /// Grouped by the muscle each exercise mainly trains. Rep ranges follow DESIGN.md §2.1:
    /// 3–6 for heavy barbell strength work, 6–12 for compound hypertrophy work, 12–20 for
    /// isolation. Increments are in kg: 2.5 for upper-body barbells, 5 for lower-body barbells,
    /// 2 for dumbbells (1 for the small ones), 2.5 for cable stacks and most machines, 5 or 10
    /// for the big leg machines. Bodyweight lifts (pull-ups, dips) use the added-weight step.
    /// Muscles are graded (MuscleInvolvement): 1 for a primary mover, 0.5 for a secondary, 0.25
    /// for a stabiliser or lightly involved muscle; the detail screen's muscle map is coloured by
    /// these tiers. The first 21 are the originals the built-in splits are made from; keep their
    /// names, primary and secondary muscles, rep ranges and increments unchanged.
    static let all: [ExerciseSpec] = [
        ex("Barbell Bench Press", [m(.chest), m(.triceps, 0.5), m(.frontDelt, 0.5), m(.upperBack, 0.25)], 6, 8, inc: 2.5),
        ex("Incline Dumbbell Press", [m(.chest), m(.frontDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 8, 12, inc: 2),
        ex("Overhead Press", [m(.frontDelt), m(.sideDelt, 0.5), m(.triceps, 0.5), m(.abs, 0.25), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Dumbbell Shoulder Press", [m(.frontDelt), m(.sideDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 8, 12, inc: 2),
        ex("Lateral Raise", [m(.sideDelt), m(.upperBack, 0.25)], 12, 20, inc: 1),
        ex("Triceps Pushdown", [m(.triceps), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Barbell Row", [m(.upperBack), m(.lats), m(.biceps, 0.5), m(.rearDelt, 0.5), m(.lowerBack, 0.25), m(.forearms, 0.25)], 6, 10, inc: 2.5),
        ex("Lat Pulldown", [m(.lats), m(.upperBack, 0.5), m(.biceps, 0.5), m(.rearDelt, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2.5),
        ex("Seated Cable Row", [m(.upperBack), m(.lats, 0.5), m(.biceps, 0.5), m(.rearDelt, 0.25), m(.lowerBack, 0.25), m(.forearms, 0.25)], 10, 12, inc: 2.5),
        ex("Dumbbell Row", [m(.lats), m(.upperBack), m(.biceps, 0.5), m(.rearDelt, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2),
        ex("Face Pull", [m(.rearDelt), m(.upperBack, 0.5), m(.sideDelt, 0.25)], 12, 20, inc: 1),
        ex("Barbell Curl", [m(.biceps), m(.forearms, 0.25), m(.frontDelt, 0.25)], 8, 12, inc: 1.25),
        ex("Back Squat", [m(.quads), m(.glutes), m(.lowerBack, 0.5), m(.abs, 0.25), m(.hamstrings, 0.25), m(.calves, 0.25)], 5, 8, inc: 5),
        ex("Romanian Deadlift", [m(.hamstrings), m(.glutes), m(.lowerBack, 0.5), m(.upperBack, 0.25), m(.forearms, 0.25)], 6, 10, inc: 5),
        ex("Deadlift", [m(.hamstrings), m(.glutes), m(.lowerBack), m(.upperBack, 0.5), m(.quads, 0.25), m(.forearms, 0.25), m(.abs, 0.25)], 3, 5, sets: 2, inc: 5),
        ex("Leg Press", [m(.quads), m(.glutes, 0.5), m(.hamstrings, 0.25), m(.calves, 0.25)], 10, 15, inc: 10),
        ex("Leg Curl", [m(.hamstrings), m(.calves, 0.25)], 10, 15, inc: 2.5),
        ex("Leg Extension", [m(.quads)], 12, 15, inc: 2.5),
        ex("Hip Thrust", [m(.glutes), m(.hamstrings, 0.5), m(.quads, 0.25), m(.lowerBack, 0.25)], 8, 12, inc: 5),
        ex("Standing Calf Raise", [m(.calves)], 10, 15, sets: 4, inc: 5),
        ex("Cable Crunch", [m(.abs), m(.lats, 0.25)], 10, 15, inc: 2.5),

        // Chest
        ex("Incline Barbell Bench Press", [m(.chest), m(.frontDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Close-Grip Bench Press", [m(.triceps), m(.chest, 0.5), m(.frontDelt, 0.5), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Flat Dumbbell Press", [m(.chest), m(.triceps, 0.5), m(.frontDelt, 0.5), m(.upperBack, 0.25)], 8, 12, inc: 2),
        ex("Machine Chest Press", [m(.chest), m(.triceps, 0.5), m(.frontDelt, 0.5)], 8, 12, inc: 5),
        ex("Smith Machine Bench Press", [m(.chest), m(.triceps, 0.5), m(.frontDelt, 0.5), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Dip", [m(.chest), m(.triceps), m(.frontDelt, 0.5), m(.lats, 0.25), m(.abs, 0.25)], 6, 12, inc: 2.5),
        ex("Push-Up", [m(.chest), m(.triceps, 0.5), m(.frontDelt, 0.5), m(.abs, 0.25)], 10, 20, inc: 2.5),
        ex("Cable Fly", [m(.chest), m(.frontDelt, 0.25)], 12, 20, inc: 2.5),
        ex("Pec Deck", [m(.chest), m(.frontDelt, 0.25)], 12, 20, inc: 2.5),
        ex("Dumbbell Fly", [m(.chest), m(.frontDelt, 0.25), m(.biceps, 0.25)], 12, 15, inc: 2),
        ex("Decline Barbell Bench Press", [m(.chest), m(.triceps, 0.5), m(.frontDelt, 0.25), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Smith Machine Incline Press", [m(.chest), m(.frontDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Incline Machine Press", [m(.chest), m(.frontDelt, 0.5), m(.triceps, 0.5)], 8, 12, inc: 5),
        ex("Barbell Floor Press", [m(.chest), m(.triceps), m(.frontDelt, 0.5), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Landmine Press", [m(.chest), m(.frontDelt, 0.5), m(.triceps, 0.5), m(.abs, 0.25), m(.upperBack, 0.25)], 8, 12, inc: 2.5),
        ex("Low-to-High Cable Fly", [m(.chest), m(.frontDelt, 0.25)], 12, 20, inc: 2.5),

        // Back
        ex("Pull-Up", [m(.lats), m(.upperBack, 0.5), m(.biceps, 0.5), m(.forearms, 0.25), m(.abs, 0.25)], 5, 10, inc: 2.5),
        ex("Chin-Up", [m(.lats), m(.biceps), m(.upperBack, 0.5), m(.forearms, 0.25), m(.abs, 0.25)], 5, 10, inc: 2.5),
        ex("Pendlay Row", [m(.upperBack), m(.lats), m(.rearDelt, 0.5), m(.biceps, 0.5), m(.lowerBack, 0.25), m(.forearms, 0.25)], 5, 8, inc: 2.5),
        ex("T-Bar Row", [m(.upperBack), m(.lats), m(.biceps, 0.5), m(.lowerBack, 0.25), m(.forearms, 0.25)], 8, 12, inc: 5),
        ex("Chest-Supported Row", [m(.upperBack), m(.lats, 0.5), m(.rearDelt, 0.5), m(.biceps, 0.5), m(.forearms, 0.25)], 8, 12, inc: 2),
        ex("Machine Row", [m(.upperBack), m(.lats, 0.5), m(.biceps, 0.5), m(.rearDelt, 0.25), m(.forearms, 0.25)], 10, 12, inc: 5),
        ex("Close-Grip Lat Pulldown", [m(.lats), m(.biceps, 0.5), m(.upperBack, 0.5), m(.rearDelt, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2.5),
        ex("Straight-Arm Pulldown", [m(.lats), m(.triceps, 0.25), m(.abs, 0.25)], 12, 15, inc: 2.5),
        ex("Rack Pull", [m(.upperBack), m(.lowerBack), m(.glutes, 0.5), m(.hamstrings, 0.5), m(.forearms, 0.25)], 3, 6, sets: 2, inc: 5),
        ex("Back Extension", [m(.lowerBack), m(.glutes, 0.5), m(.hamstrings, 0.5), m(.abs, 0.25)], 10, 15, inc: 2.5),
        ex("Barbell Shrug", [m(.upperBack), m(.forearms, 0.25)], 10, 15, inc: 5),
        ex("Dumbbell Shrug", [m(.upperBack), m(.forearms, 0.25)], 12, 15, inc: 2),
        ex("Neutral-Grip Pull-Up", [m(.lats), m(.biceps, 0.5), m(.upperBack, 0.5), m(.forearms, 0.25), m(.abs, 0.25)], 5, 10, inc: 2.5),
        ex("Single-Arm Lat Pulldown", [m(.lats), m(.upperBack, 0.5), m(.biceps, 0.5), m(.rearDelt, 0.25), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Inverted Row", [m(.upperBack), m(.lats, 0.5), m(.biceps, 0.5), m(.rearDelt, 0.5), m(.abs, 0.25), m(.forearms, 0.25)], 8, 15, inc: 2.5),
        ex("Seal Row", [m(.upperBack), m(.lats, 0.5), m(.rearDelt, 0.5), m(.biceps, 0.5), m(.forearms, 0.25)], 8, 12, inc: 2.5),
        ex("Meadows Row", [m(.lats), m(.upperBack), m(.biceps, 0.5), m(.rearDelt, 0.5), m(.lowerBack, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2.5),
        ex("Single-Arm Cable Row", [m(.lats), m(.upperBack, 0.5), m(.biceps, 0.5), m(.rearDelt, 0.25), m(.abs, 0.25), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Dumbbell Pullover", [m(.lats), m(.chest, 0.5), m(.triceps, 0.25), m(.abs, 0.25)], 10, 15, inc: 2),
        ex("Machine Pullover", [m(.lats), m(.triceps, 0.25), m(.abs, 0.25)], 10, 15, inc: 2.5),

        // Shoulders
        ex("Seated Barbell Press", [m(.frontDelt), m(.sideDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 6, 10, inc: 2.5),
        ex("Arnold Press", [m(.frontDelt), m(.sideDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 8, 12, inc: 2),
        ex("Machine Shoulder Press", [m(.frontDelt), m(.sideDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 8, 12, inc: 5),
        ex("Cable Lateral Raise", [m(.sideDelt), m(.upperBack, 0.25)], 12, 20, inc: 1),
        ex("Machine Lateral Raise", [m(.sideDelt), m(.upperBack, 0.25)], 12, 20, inc: 2.5),
        ex("Upright Row", [m(.sideDelt), m(.upperBack, 0.5), m(.biceps, 0.5), m(.frontDelt, 0.25), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Reverse Pec Deck", [m(.rearDelt), m(.upperBack, 0.5), m(.sideDelt, 0.25)], 12, 20, inc: 2.5),
        ex("Rear Delt Fly", [m(.rearDelt), m(.upperBack, 0.5), m(.sideDelt, 0.25), m(.lowerBack, 0.25)], 12, 20, inc: 1),
        ex("Front Raise", [m(.frontDelt), m(.sideDelt, 0.25), m(.chest, 0.25)], 12, 15, inc: 1),
        ex("Push Press", [m(.frontDelt), m(.triceps, 0.5), m(.sideDelt, 0.5), m(.quads, 0.25), m(.glutes, 0.25), m(.abs, 0.25), m(.upperBack, 0.25)], 3, 6, inc: 2.5),
        ex("Smith Machine Shoulder Press", [m(.frontDelt), m(.sideDelt, 0.5), m(.triceps, 0.5), m(.upperBack, 0.25)], 8, 12, inc: 2.5),
        ex("Seated Dumbbell Lateral Raise", [m(.sideDelt), m(.upperBack, 0.25)], 12, 20, inc: 1),
        ex("Cable Y-Raise", [m(.sideDelt), m(.upperBack, 0.5), m(.frontDelt, 0.25)], 12, 20, inc: 1),
        ex("Cable Upright Row", [m(.sideDelt), m(.upperBack, 0.5), m(.biceps, 0.5), m(.frontDelt, 0.25), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Cable Rear Delt Fly", [m(.rearDelt), m(.upperBack, 0.5), m(.sideDelt, 0.25)], 12, 20, inc: 1),

        // Arms
        ex("Dumbbell Curl", [m(.biceps), m(.forearms, 0.25)], 8, 12, inc: 1),
        ex("Incline Dumbbell Curl", [m(.biceps), m(.forearms, 0.25)], 10, 15, inc: 1),
        ex("Hammer Curl", [m(.biceps), m(.forearms, 0.5)], 8, 12, inc: 1),
        ex("Preacher Curl", [m(.biceps), m(.forearms, 0.25)], 8, 12, inc: 1.25),
        ex("Cable Curl", [m(.biceps), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("EZ-Bar Curl", [m(.biceps), m(.forearms, 0.25)], 8, 12, inc: 1.25),
        ex("Machine Curl", [m(.biceps), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Skull Crusher", [m(.triceps), m(.forearms, 0.25)], 8, 12, inc: 1.25),
        ex("Overhead Triceps Extension", [m(.triceps), m(.abs, 0.25), m(.forearms, 0.25)], 10, 15, inc: 2.5),
        ex("Rope Pushdown", [m(.triceps), m(.forearms, 0.25)], 12, 15, inc: 2.5),
        ex("Dumbbell Kickback", [m(.triceps), m(.rearDelt, 0.25)], 12, 20, inc: 1),
        ex("Wrist Curl", [m(.forearms)], 12, 20, inc: 1.25),
        ex("Reverse Curl", [m(.forearms), m(.biceps, 0.5)], 10, 15, inc: 1.25),
        ex("Spider Curl", [m(.biceps), m(.forearms, 0.25)], 10, 15, inc: 1),
        ex("Concentration Curl", [m(.biceps), m(.forearms, 0.25)], 10, 15, inc: 1),
        ex("Bayesian Cable Curl", [m(.biceps), m(.forearms, 0.25), m(.frontDelt, 0.25)], 10, 15, inc: 2.5),
        ex("Rope Hammer Curl", [m(.biceps), m(.forearms, 0.5)], 10, 15, inc: 2.5),
        ex("JM Press", [m(.triceps), m(.chest, 0.25), m(.frontDelt, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2.5),
        ex("Reverse-Grip Pushdown", [m(.triceps), m(.forearms, 0.5)], 12, 15, inc: 2.5),
        ex("Single-Arm Cable Pushdown", [m(.triceps), m(.forearms, 0.25)], 12, 20, inc: 2.5),
        ex("Cable Triceps Kickback", [m(.triceps), m(.rearDelt, 0.25)], 12, 20, inc: 2.5),
        ex("Bench Dip", [m(.triceps), m(.frontDelt, 0.5), m(.chest, 0.25)], 10, 15, inc: 2.5),

        // Quads
        ex("Front Squat", [m(.quads), m(.glutes, 0.5), m(.upperBack, 0.5), m(.abs, 0.25)], 4, 6, inc: 5),
        ex("Hack Squat", [m(.quads), m(.glutes, 0.5), m(.calves, 0.25)], 8, 12, inc: 5),
        ex("Smith Machine Squat", [m(.quads), m(.glutes), m(.lowerBack, 0.5), m(.abs, 0.25), m(.hamstrings, 0.25)], 6, 10, inc: 5),
        ex("Goblet Squat", [m(.quads), m(.glutes, 0.5), m(.abs, 0.25), m(.upperBack, 0.25)], 10, 15, inc: 2),
        ex("Bulgarian Split Squat", [m(.quads), m(.glutes), m(.hamstrings, 0.25), m(.calves, 0.25), m(.abs, 0.25)], 8, 12, inc: 2),
        ex("Walking Lunge", [m(.quads), m(.glutes), m(.hamstrings, 0.25), m(.calves, 0.25), m(.abs, 0.25)], 10, 15, inc: 2),
        ex("Step-Up", [m(.quads), m(.glutes), m(.hamstrings, 0.25), m(.calves, 0.25)], 10, 15, inc: 2),
        ex("Sissy Squat", [m(.quads), m(.abs, 0.25), m(.calves, 0.25)], 10, 15, inc: 2.5),
        ex("Pause Squat", [m(.quads), m(.glutes), m(.lowerBack, 0.5), m(.abs, 0.25), m(.hamstrings, 0.25), m(.calves, 0.25)], 3, 6, inc: 5),
        ex("Box Squat", [m(.quads), m(.glutes), m(.hamstrings, 0.5), m(.lowerBack, 0.5), m(.abs, 0.25)], 3, 6, inc: 5),
        ex("Belt Squat", [m(.quads), m(.glutes), m(.hamstrings, 0.25), m(.calves, 0.25)], 8, 12, inc: 5),
        ex("Pendulum Squat", [m(.quads), m(.glutes, 0.5), m(.calves, 0.25)], 8, 12, inc: 5),
        ex("Single-Leg Leg Press", [m(.quads), m(.glutes, 0.5), m(.hamstrings, 0.25), m(.calves, 0.25)], 10, 15, inc: 5),
        ex("Reverse Lunge", [m(.quads), m(.glutes), m(.hamstrings, 0.25), m(.calves, 0.25), m(.abs, 0.25)], 8, 12, inc: 2),
        ex("Smith Machine Split Squat", [m(.quads), m(.glutes), m(.hamstrings, 0.25), m(.calves, 0.25)], 8, 12, inc: 2.5),

        // Hamstrings and glutes
        ex("Sumo Deadlift", [m(.glutes), m(.hamstrings), m(.quads, 0.5), m(.lowerBack, 0.5), m(.upperBack, 0.5), m(.forearms, 0.25), m(.abs, 0.25)], 3, 5, sets: 2, inc: 5),
        ex("Trap Bar Deadlift", [m(.quads), m(.glutes), m(.hamstrings), m(.lowerBack, 0.5), m(.upperBack, 0.5), m(.forearms, 0.25), m(.abs, 0.25)], 4, 6, sets: 2, inc: 5),
        ex("Stiff-Leg Deadlift", [m(.hamstrings), m(.glutes), m(.lowerBack, 0.5), m(.upperBack, 0.25), m(.forearms, 0.25)], 6, 10, inc: 5),
        ex("Dumbbell Romanian Deadlift", [m(.hamstrings), m(.glutes), m(.lowerBack, 0.5), m(.upperBack, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2),
        ex("Good Morning", [m(.hamstrings), m(.lowerBack), m(.glutes, 0.5), m(.abs, 0.25)], 8, 12, inc: 2.5),
        ex("Seated Leg Curl", [m(.hamstrings), m(.calves, 0.25)], 10, 15, inc: 2.5),
        ex("Nordic Curl", [m(.hamstrings), m(.calves, 0.25), m(.glutes, 0.25), m(.lowerBack, 0.25)], 5, 10, inc: 2.5),
        ex("Glute-Ham Raise", [m(.hamstrings), m(.glutes, 0.5), m(.calves, 0.25), m(.lowerBack, 0.25)], 6, 12, inc: 2.5),
        ex("Cable Pull-Through", [m(.glutes), m(.hamstrings, 0.5), m(.lowerBack, 0.25)], 12, 15, inc: 2.5),
        ex("Glute Bridge", [m(.glutes), m(.hamstrings, 0.5), m(.quads, 0.25), m(.abs, 0.25)], 10, 15, inc: 5),
        ex("Machine Hip Thrust", [m(.glutes), m(.hamstrings, 0.5), m(.quads, 0.25)], 8, 12, inc: 5),
        ex("Hip Abduction", [m(.glutes), m(.abs, 0.25)], 12, 20, inc: 2.5),
        ex("Kettlebell Swing", [m(.glutes), m(.hamstrings), m(.lowerBack, 0.5), m(.forearms, 0.25), m(.abs, 0.25), m(.quads, 0.25)], 10, 20, inc: 2),
        ex("Deficit Deadlift", [m(.hamstrings), m(.glutes), m(.lowerBack), m(.quads, 0.5), m(.upperBack, 0.5), m(.forearms, 0.25), m(.abs, 0.25)], 3, 5, sets: 2, inc: 5),
        ex("Single-Leg Romanian Deadlift", [m(.hamstrings), m(.glutes), m(.lowerBack, 0.25), m(.abs, 0.25), m(.forearms, 0.25)], 8, 12, inc: 2),
        ex("Single-Leg Hip Thrust", [m(.glutes), m(.hamstrings, 0.5), m(.quads, 0.25), m(.abs, 0.25)], 10, 15, inc: 2),
        ex("Smith Machine Hip Thrust", [m(.glutes), m(.hamstrings, 0.5), m(.quads, 0.25), m(.lowerBack, 0.25)], 8, 12, inc: 5),

        // Calves
        ex("Seated Calf Raise", [m(.calves)], 12, 20, sets: 4, inc: 2.5),
        ex("Leg Press Calf Raise", [m(.calves)], 10, 15, sets: 4, inc: 10),
        ex("Donkey Calf Raise", [m(.calves)], 10, 15, sets: 4, inc: 5),
        ex("Single-Leg Calf Raise", [m(.calves)], 10, 15, inc: 2),
        ex("Smith Machine Calf Raise", [m(.calves)], 10, 15, sets: 4, inc: 5),

        // Abs
        ex("Hanging Leg Raise", [m(.abs), m(.quads, 0.25), m(.forearms, 0.25), m(.lats, 0.25)], 8, 15, inc: 2.5),
        ex("Hanging Knee Raise", [m(.abs), m(.quads, 0.25), m(.forearms, 0.25)], 10, 20, inc: 2.5),
        ex("Ab Wheel Rollout", [m(.abs), m(.lats, 0.25), m(.triceps, 0.25)], 8, 15, inc: 2.5),
        ex("Machine Crunch", [m(.abs)], 10, 15, inc: 2.5),
        ex("Decline Sit-Up", [m(.abs), m(.quads, 0.25)], 10, 20, inc: 2.5),
        ex("Pallof Press", [m(.abs), m(.frontDelt, 0.25), m(.glutes, 0.25)], 10, 15, inc: 2.5),
        ex("Reverse Crunch", [m(.abs), m(.quads, 0.25)], 10, 20, inc: 2.5),
        ex("Lying Leg Raise", [m(.abs), m(.quads, 0.25)], 10, 20, inc: 2.5),
        ex("Weighted Crunch", [m(.abs)], 10, 20, inc: 2.5),
    ]

    static func spec(_ name: String) -> ExerciseSpec? {
        all.first { $0.name == name }
    }

    /// Library increments are written in kg. In pounds the equivalent plate step is used instead,
    /// stored as its exact kg value so prescriptions round to whole pounds.
    static func increment(forKg kg: Double, metric: Bool) -> Double {
        guard !metric else { return kg }
        let lb: Double
        switch kg {
        case ..<1.5: lb = 2.5      // 1 or 1.25 kg: small dumbbells, cable stacks
        case ..<3: lb = 5          // 2 or 2.5 kg: upper-body barbell, dumbbells
        case ..<7.5: lb = 10       // 5 kg: lower-body barbell
        default: lb = 20           // 10 kg: leg press
        }
        return Units.kg(fromLb: lb)
    }
}

/// The splits seeded as editable programs. A program's day count is its sessions per week: the
/// days run in order and repeat, and the weekly session target defaults to one per day.
///
/// The exercises carry their own set counts and rep ranges (ExerciseLibrary), so a day's
/// character comes from what is on it: heavy barbell lifts in low rep ranges, or dumbbells,
/// machines and cables at 8–15. A day can give a lift more sets than its own count
/// (`BuiltInDay.sets`). Every program puts each major muscle at 10–20 weighted weekly sets
/// (DESIGN.md §2.5), as ProgramAnalysis counts them; ProgramTests checks it. When a program's
/// days change, add its old definition to PreviousBuiltInPrograms so unedited copies follow.
/// Names here are matched against the store on launch (Seeder.ensurePrograms): renaming one
/// makes it a new built-in, offered again to every install.
nonisolated enum BuiltInPrograms {
    static let upperLower = BuiltInProgram(
        name: "Upper / Lower",
        summary: "Four days a week, alternating upper and lower body: Upper A, Lower A, Upper B, Lower B (for example Monday, Tuesday, Thursday, Friday). "
            + "Every major muscle is trained twice a week at 10–15 weekly sets (upper back more, since every row and pulldown trains it), with the barbell basics plus dumbbell, machine and cable work. "
            + "The side-delt raise is a superset with a rear-delt lift on each upper day; the upper days run 65–75 minutes, the lower days about 55.",
        days: [
            BuiltInDay(name: "Upper A", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Lateral Raise", "Face Pull", "Triceps Pushdown"],
                       supersetWithNext: ["Lateral Raise"],
                       sets: ["Barbell Bench Press": 4, "Barbell Row": 4, "Lateral Raise": 4]),
            BuiltInDay(name: "Lower A", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise"]),
            BuiltInDay(name: "Upper B", exerciseNames: ["Incline Dumbbell Press", "Chest-Supported Row", "Pull-Up", "Dip", "Cable Lateral Raise", "Reverse Pec Deck", "Barbell Curl"],
                       supersetWithNext: ["Cable Lateral Raise"],
                       sets: ["Incline Dumbbell Press": 4, "Barbell Curl": 4]),
            BuiltInDay(name: "Lower B", exerciseNames: ["Deadlift", "Leg Press", "Hip Thrust", "Leg Extension", "Leg Curl", "Standing Calf Raise"]),
        ])

    static let pushPullLegs = BuiltInProgram(
        name: "Push / Pull / Legs",
        summary: "Push, pull and legs in rotation, six or seven exercises a day with a few lifts at four sets. "
            + "Three days a week puts every major muscle at 10–12 weekly sets (upper back 17), all of it in one session, so each day is long (65–75 minutes) and you will feel it for a couple of days. "
            + "Run twice through for six days a week, every number doubles to past 20: drop a set from each lift, and set the weekly target in Settings to 6, if you do.",
        days: [
            BuiltInDay(name: "Push", exerciseNames: ["Barbell Bench Press", "Overhead Press", "Incline Dumbbell Press", "Dip", "Lateral Raise", "Cable Lateral Raise", "Triceps Pushdown"],
                       supersetWithNext: ["Lateral Raise"],
                       sets: ["Barbell Bench Press": 4, "Lateral Raise": 4]),
            BuiltInDay(name: "Pull", exerciseNames: ["Barbell Row", "Chin-Up", "Lat Pulldown", "Face Pull", "Reverse Pec Deck", "Barbell Curl"],
                       supersetWithNext: ["Face Pull"],
                       sets: ["Barbell Row": 4, "Chin-Up": 4, "Face Pull": 4, "Reverse Pec Deck": 4]),
            BuiltInDay(name: "Legs", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Extension", "Leg Curl", "Standing Calf Raise", "Seated Calf Raise"],
                       supersetWithNext: ["Leg Extension", "Standing Calf Raise"],
                       sets: ["Back Squat": 4, "Romanian Deadlift": 4, "Leg Press": 4, "Leg Curl": 4]),
        ])

    static let fullBody = BuiltInProgram(
        name: "Full Body",
        summary: "Three full-body sessions, A, B and C, on non-consecutive days (Monday, Wednesday, Friday), seven exercises each. "
            + "Each day has a squat or hinge, a press and a pull, then delt, arm and calf work, two pairs of it as supersets. "
            + "Every major muscle gets 10–12 weekly sets (upper back 18) in 60–75 minutes a session: a good default for three days a week. Newer lifters can start with a set less on each lift and add them back over the first month.",
        days: [
            BuiltInDay(name: "Full Body A", exerciseNames: ["Back Squat", "Barbell Bench Press", "Barbell Row", "Leg Curl", "Lateral Raise", "Barbell Curl", "Triceps Pushdown"],
                       supersetWithNext: ["Leg Curl", "Barbell Curl"],
                       sets: ["Back Squat": 4, "Barbell Bench Press": 4, "Leg Curl": 4, "Lateral Raise": 4]),
            BuiltInDay(name: "Full Body B", exerciseNames: ["Deadlift", "Overhead Press", "Chin-Up", "Leg Press", "Dip", "Face Pull", "Standing Calf Raise"],
                       supersetWithNext: ["Face Pull"],
                       sets: ["Deadlift": 3, "Chin-Up": 4, "Face Pull": 4]),
            BuiltInDay(name: "Full Body C", exerciseNames: ["Hip Thrust", "Incline Dumbbell Press", "Dumbbell Row", "Leg Extension", "Cable Lateral Raise", "Reverse Pec Deck", "Standing Calf Raise"],
                       supersetWithNext: ["Cable Lateral Raise"],
                       sets: ["Reverse Pec Deck": 4]),
        ])

    // MARK: 2 days a week

    static let fullBodyTwoDay = BuiltInProgram(
        name: "Full Body · 2 days",
        summary: "For a busy week: two full-body sessions, A and B, two or three days apart (Monday and Thursday, say). "
            + "Fitting 10 weekly sets for every major muscle into two days takes eight exercises and 80–90 minutes a session, with most lifts at four or five sets; lifts for different muscles are paired as supersets (a press with a pull, a side-delt raise with a rear-delt one) to keep that down. "
            + "If that is too long, drop a set from each lift: progress slows but still comes.",
        days: [
            BuiltInDay(name: "Full Body A", exerciseNames: ["Back Squat", "Barbell Bench Press", "Chin-Up", "Romanian Deadlift", "Lateral Raise", "Face Pull", "Triceps Pushdown", "Standing Calf Raise"],
                       supersetWithNext: ["Barbell Bench Press", "Lateral Raise", "Triceps Pushdown"],
                       sets: ["Back Squat": 5, "Barbell Bench Press": 5, "Chin-Up": 5, "Romanian Deadlift": 4, "Lateral Raise": 4, "Face Pull": 4, "Triceps Pushdown": 5]),
            BuiltInDay(name: "Full Body B", exerciseNames: ["Leg Press", "Incline Dumbbell Press", "Barbell Row", "Leg Curl", "Seated Calf Raise", "Cable Lateral Raise", "Reverse Pec Deck", "Barbell Curl"],
                       supersetWithNext: ["Incline Dumbbell Press", "Leg Curl", "Cable Lateral Raise"],
                       sets: ["Leg Press": 5, "Incline Dumbbell Press": 5, "Barbell Row": 5, "Leg Curl": 4, "Seated Calf Raise": 4, "Cable Lateral Raise": 4, "Reverse Pec Deck": 4]),
        ])

    // MARK: 3 days a week

    static let upperLowerFull = BuiltInProgram(
        name: "Upper / Lower / Full · 3 days",
        summary: "Three days a week on non-consecutive days (Monday, Wednesday, Friday): an upper day, a lower day, then a full-body day that trains everything a second time with different lifts. "
            + "Every major muscle gets 10–14 weekly sets (upper back 16); calves are trained on the lower day only, with a standing and a seated raise. "
            + "Delt raises and the arm lifts are supersets, so the days run 65–75 minutes. A step up from the three-day full-body plan in variety.",
        days: [
            BuiltInDay(name: "Upper", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Lateral Raise", "Face Pull", "Barbell Curl", "Triceps Pushdown"],
                       supersetWithNext: ["Lateral Raise", "Barbell Curl"],
                       sets: ["Barbell Bench Press": 4, "Lat Pulldown": 4, "Lateral Raise": 4]),
            BuiltInDay(name: "Lower", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Seated Calf Raise"],
                       supersetWithNext: ["Leg Curl"],
                       sets: ["Leg Press": 4, "Leg Curl": 4]),
            BuiltInDay(name: "Full Body", exerciseNames: ["Bulgarian Split Squat", "Incline Dumbbell Press", "Dumbbell Row", "Hip Thrust", "Dip", "Cable Lateral Raise", "Reverse Pec Deck", "Hammer Curl"],
                       supersetWithNext: ["Cable Lateral Raise"],
                       sets: ["Reverse Pec Deck": 4]),
        ])

    // MARK: 4 days a week

    static let upperLowerStrengthSize = BuiltInProgram(
        name: "Upper / Lower Strength & Size · 4 days",
        summary: "Four days a week (Monday, Tuesday, Thursday, Friday): a heavy upper and lower day built on barbell lifts in low rep ranges, then a size day for each with dumbbells, machines and cables at 8–15 reps. "
            + "Every major muscle gets 10–14 weekly sets (upper back 17); the rear delts get a third session from a reverse pec deck that finishes the lower size day. "
            + "The heavy upper day is the long one, about 80 minutes with its long rests. For lifters past the beginner stage who want strength and muscle together.",
        days: [
            BuiltInDay(name: "Upper (strength)", exerciseNames: ["Barbell Bench Press", "Pendlay Row", "Overhead Press", "Pull-Up", "Dip", "Lateral Raise", "EZ-Bar Curl"],
                       sets: ["EZ-Bar Curl": 4]),
            BuiltInDay(name: "Lower (strength)", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Hanging Leg Raise"]),
            BuiltInDay(name: "Upper (size)", exerciseNames: ["Incline Dumbbell Press", "Chest-Supported Row", "Lat Pulldown", "Cable Fly", "Cable Lateral Raise", "Face Pull", "Rope Pushdown"],
                       supersetWithNext: ["Cable Lateral Raise"],
                       sets: ["Cable Lateral Raise": 4, "Face Pull": 4]),
            BuiltInDay(name: "Lower (size)", exerciseNames: ["Hack Squat", "Hip Thrust", "Leg Extension", "Seated Leg Curl", "Seated Calf Raise", "Cable Crunch", "Reverse Pec Deck"]),
        ])

    static let torsoLimbs = BuiltInProgram(
        name: "Torso / Limbs · 4 days",
        summary: "Four days a week (Monday, Tuesday, Thursday, Friday) alternating torso (chest, back and shoulders) with limbs (legs plus arms). "
            + "Arms are trained on leg days, so the torso days are not cut short by curls and pushdowns, and every delt head gets direct work. "
            + "The curl and triceps lift on each limbs day are a superset, which saves about ten minutes. "
            + "Every major muscle lands at 10–14 weekly sets (upper back 18); a good pick if you want more arm and shoulder work than a standard upper/lower split.",
        days: [
            BuiltInDay(name: "Torso A", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Cable Fly", "Lateral Raise", "Face Pull"],
                       sets: ["Face Pull": 4]),
            BuiltInDay(name: "Limbs A", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Curl", "Standing Calf Raise", "EZ-Bar Curl", "Skull Crusher", "Hanging Leg Raise"],
                       supersetWithNext: ["EZ-Bar Curl"]),
            BuiltInDay(name: "Torso B", exerciseNames: ["Incline Dumbbell Press", "Pull-Up", "Seated Cable Row", "Machine Chest Press", "Dumbbell Shoulder Press", "Cable Lateral Raise", "Reverse Pec Deck"]),
            BuiltInDay(name: "Limbs B", exerciseNames: ["Leg Press", "Hip Thrust", "Leg Extension", "Seated Leg Curl", "Seated Calf Raise", "Incline Dumbbell Curl", "Overhead Triceps Extension"],
                       supersetWithNext: ["Incline Dumbbell Curl"]),
        ])

    // MARK: 5 days a week

    static let pushPullLegsUpperLower = BuiltInProgram(
        name: "Push / Pull / Legs + Upper / Lower · 5 days",
        summary: "Five days a week (Monday to Friday, or three on, one off, two on): push, pull and legs, then an upper and a lower day that train everything a second time with different lifts. "
            + "Every major muscle lands at about 10–18 weekly sets. The heavy barbell leg day comes first and the machine-based lower day ends the week, two days later. "
            + "For experienced lifters with the time and sleep to recover from five sessions.",
        days: [
            BuiltInDay(name: "Push", exerciseNames: ["Barbell Bench Press", "Overhead Press", "Incline Dumbbell Press", "Cable Fly", "Lateral Raise", "Rope Pushdown"]),
            BuiltInDay(name: "Pull", exerciseNames: ["Pull-Up", "Barbell Row", "Straight-Arm Pulldown", "Face Pull", "Barbell Curl", "Hammer Curl"],
                       sets: ["Face Pull": 4]),
            BuiltInDay(name: "Legs", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Hanging Leg Raise"]),
            BuiltInDay(name: "Upper", exerciseNames: ["Incline Barbell Bench Press", "Chest-Supported Row", "Lat Pulldown", "Dumbbell Shoulder Press", "Cable Lateral Raise", "Reverse Pec Deck", "Overhead Triceps Extension"]),
            BuiltInDay(name: "Lower", exerciseNames: ["Hack Squat", "Hip Thrust", "Leg Extension", "Seated Leg Curl", "Seated Calf Raise", "Cable Crunch"]),
        ])

    static let upperLowerArmsShoulders = BuiltInProgram(
        name: "Upper / Lower + Arms & Shoulders · 5 days",
        summary: "Four upper/lower days (Monday, Tuesday, Thursday, Friday) plus a fifth day for arms and shoulders (Saturday). "
            + "The upper days stay at six exercises because the extra day carries most of the delt and arm isolation; on that day the lateral and rear-delt raises and each curl and triceps pair are supersets, so seven exercises take about 45 minutes. "
            + "Every major muscle lands at 10–18 weekly sets, with arms and delts on the high side: for lifters whose arms or shoulders lag.",
        days: [
            BuiltInDay(name: "Upper A", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Cable Fly", "Face Pull"]),
            BuiltInDay(name: "Lower A", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Hanging Leg Raise"]),
            BuiltInDay(name: "Upper B", exerciseNames: ["Incline Dumbbell Press", "Pull-Up", "Chest-Supported Row", "Machine Chest Press", "Lateral Raise", "Reverse Pec Deck"]),
            BuiltInDay(name: "Lower B", exerciseNames: ["Hack Squat", "Hip Thrust", "Leg Extension", "Seated Leg Curl", "Seated Calf Raise", "Cable Crunch"]),
            BuiltInDay(name: "Arms & Shoulders", exerciseNames: ["Dumbbell Shoulder Press", "Cable Lateral Raise", "Rear Delt Fly", "EZ-Bar Curl", "Skull Crusher", "Incline Dumbbell Curl", "Rope Pushdown"],
                       supersetWithNext: ["Cable Lateral Raise", "EZ-Bar Curl", "Incline Dumbbell Curl"]),
        ])

    /// The three shipped before programs had summaries. An install from then was offered these
    /// and no others (Seeder.ensurePrograms).
    static let originals: [BuiltInProgram] = [upperLower, pushPullLegs, fullBody]

    /// Upper / Lower first: on a fresh install the first one is the default active program. The
    /// rest by days a week, the one to suggest first within each; first launch groups them by days.
    static let all: [BuiltInProgram] = [
        upperLower,
        fullBodyTwoDay,
        upperLowerFull, fullBody, pushPullLegs,
        upperLowerStrengthSize, torsoLimbs,
        pushPullLegsUpperLower, upperLowerArmsShoulders,
    ]

    static func named(_ name: String) -> BuiltInProgram? {
        all.first { $0.name == name }
    }
}
