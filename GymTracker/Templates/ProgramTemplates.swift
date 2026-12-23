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

    var specs: [ExerciseSpec] { exerciseNames.compactMap(ExerciseLibrary.spec) }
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
/// machines and cables at 8–15. Each new program puts the big muscles at 10–20 weighted weekly
/// sets (DESIGN.md §2.5) where the day count allows; the summaries say where one sits under.
/// Names here are matched against the store on launch (Seeder.ensurePrograms): renaming one
/// makes it a new built-in, offered again to every install.
nonisolated enum BuiltInPrograms {
    static let upperLower = BuiltInProgram(
        name: "Upper / Lower",
        summary: "Four days a week, alternating upper and lower body: Upper A, Lower A, Upper B, Lower B (for example Monday, Tuesday, Thursday, Friday). "
            + "Every major muscle is trained twice a week with the barbell basics plus dumbbell, machine and cable work. "
            + "Legs and back get 10–16 weekly sets; chest and side delts sit nearer 6–7, so add a set to the presses or lateral raises if they lag.",
        days: [
            BuiltInDay(name: "Upper A", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Barbell Curl", "Triceps Pushdown"]),
            BuiltInDay(name: "Lower A", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise"]),
            BuiltInDay(name: "Upper B", exerciseNames: ["Incline Dumbbell Press", "Seated Cable Row", "Dumbbell Shoulder Press", "Lat Pulldown", "Lateral Raise", "Face Pull", "Barbell Curl"]),
            BuiltInDay(name: "Lower B", exerciseNames: ["Deadlift", "Leg Press", "Hip Thrust", "Leg Extension", "Leg Curl", "Standing Calf Raise"]),
        ])

    static let pushPullLegs = BuiltInProgram(
        name: "Push / Pull / Legs",
        summary: "Push, pull and legs in rotation, five or six exercises a day. "
            + "Three days a week trains each muscle once, at about 5–8 weekly sets: a light routine, under the 10-set floor for most muscles. "
            + "Run it twice through for six days a week and most muscles are trained twice at roughly 10–16 sets; set the weekly target in Settings to 6 if you do.",
        days: [
            BuiltInDay(name: "Push", exerciseNames: ["Barbell Bench Press", "Overhead Press", "Incline Dumbbell Press", "Lateral Raise", "Triceps Pushdown"]),
            BuiltInDay(name: "Pull", exerciseNames: ["Barbell Row", "Lat Pulldown", "Seated Cable Row", "Face Pull", "Barbell Curl"]),
            BuiltInDay(name: "Legs", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Cable Crunch"]),
        ])

    static let fullBody = BuiltInProgram(
        name: "Full Body",
        summary: "Three short full-body sessions, A, B and C, on non-consecutive days (Monday, Wednesday, Friday), five exercises each. "
            + "Each day has a squat or hinge, a press and a pull, so the basics come round often. "
            + "A good start for newer lifters or a tight schedule: most muscles get 6–10 weekly sets, so add sets as you get used to it.",
        days: [
            BuiltInDay(name: "Full Body A", exerciseNames: ["Back Squat", "Barbell Bench Press", "Barbell Row", "Lateral Raise", "Barbell Curl"]),
            BuiltInDay(name: "Full Body B", exerciseNames: ["Deadlift", "Overhead Press", "Lat Pulldown", "Leg Press", "Triceps Pushdown"]),
            BuiltInDay(name: "Full Body C", exerciseNames: ["Hip Thrust", "Incline Dumbbell Press", "Seated Cable Row", "Leg Curl", "Face Pull"]),
        ])

    // MARK: 2 days a week

    static let fullBodyTwoDay = BuiltInProgram(
        name: "Full Body · 2 days",
        summary: "For a busy week: two full-body sessions, A and B, two or three days apart (Monday and Thursday, say). "
            + "Each is seven exercises, about an hour, alternating lower- and upper-body lifts on barbells, machines and cables. "
            + "Chest, back, quads, hamstrings and glutes land at about 8–11 weekly sets; delts and arms sit around 5–7 and calves and abs get little, so expect slower progress there than on three or more days.",
        days: [
            BuiltInDay(name: "Full Body A", exerciseNames: ["Back Squat", "Barbell Bench Press", "Barbell Row", "Romanian Deadlift", "Overhead Press", "Lat Pulldown", "Lateral Raise"]),
            BuiltInDay(name: "Full Body B", exerciseNames: ["Leg Press", "Incline Dumbbell Press", "Close-Grip Lat Pulldown", "Bulgarian Split Squat", "Machine Chest Press", "Leg Curl", "Face Pull"]),
        ])

    // MARK: 3 days a week

    static let upperLowerFull = BuiltInProgram(
        name: "Upper / Lower / Full · 3 days",
        summary: "Three days a week on non-consecutive days (Monday, Wednesday, Friday): an upper day, a lower day, then a full-body day that trains everything a second time with different lifts. "
            + "Chest, back, quads and glutes get 10–14 weekly sets and hamstrings just under 10; shoulders, arms and calves sit around 6–9, nearer the floor. "
            + "A step up from the three-day full-body plan in volume and variety.",
        days: [
            BuiltInDay(name: "Upper", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Cable Fly", "Lateral Raise", "Barbell Curl"]),
            BuiltInDay(name: "Lower", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Hanging Leg Raise"]),
            BuiltInDay(name: "Full Body", exerciseNames: ["Bulgarian Split Squat", "Incline Dumbbell Press", "Dumbbell Row", "Hip Thrust", "Dip", "Cable Lateral Raise", "Face Pull"]),
        ])

    // MARK: 4 days a week

    static let upperLowerStrengthSize = BuiltInProgram(
        name: "Upper / Lower Strength & Size · 4 days",
        summary: "Four days a week (Monday, Tuesday, Thursday, Friday): a heavy upper and lower day built on barbell lifts in low rep ranges, then a size day for each with dumbbells, machines and cables at 8–15 reps. "
            + "Chest, back, quads, hamstrings and glutes get 12–16 weekly sets; front and rear delts sit under 10 (about 8 and 7), and a lateral raise finishes the lower size day so side delts get a third session. "
            + "For lifters past the beginner stage who want strength and muscle together.",
        days: [
            BuiltInDay(name: "Upper (strength)", exerciseNames: ["Barbell Bench Press", "Pendlay Row", "Overhead Press", "Pull-Up", "Dip", "Lateral Raise", "EZ-Bar Curl"]),
            BuiltInDay(name: "Lower (strength)", exerciseNames: ["Back Squat", "Romanian Deadlift", "Leg Press", "Leg Curl", "Standing Calf Raise", "Hanging Leg Raise"]),
            BuiltInDay(name: "Upper (size)", exerciseNames: ["Incline Dumbbell Press", "Chest-Supported Row", "Lat Pulldown", "Cable Fly", "Cable Lateral Raise", "Face Pull", "Rope Pushdown"]),
            BuiltInDay(name: "Lower (size)", exerciseNames: ["Hack Squat", "Hip Thrust", "Leg Extension", "Seated Leg Curl", "Seated Calf Raise", "Cable Crunch", "Machine Lateral Raise"]),
        ])

    static let torsoLimbs = BuiltInProgram(
        name: "Torso / Limbs · 4 days",
        summary: "Four days a week (Monday, Tuesday, Thursday, Friday) alternating torso (chest, back and shoulders) with limbs (legs plus arms). "
            + "Arms are trained on leg days, so the torso days are not cut short by curls and pushdowns, and every delt head gets direct work. "
            + "The curl and triceps lift on each limbs day are a superset, which saves about ten minutes. "
            + "Most muscles land at 10–17 weekly sets, rear delts just under; a good pick if you want more arm and shoulder work than a standard upper/lower split.",
        days: [
            BuiltInDay(name: "Torso A", exerciseNames: ["Barbell Bench Press", "Barbell Row", "Overhead Press", "Lat Pulldown", "Cable Fly", "Lateral Raise", "Face Pull"]),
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
            BuiltInDay(name: "Pull", exerciseNames: ["Pull-Up", "Barbell Row", "Straight-Arm Pulldown", "Face Pull", "Barbell Curl", "Hammer Curl"]),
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
