import Foundation

/// Built-in programs as earlier versions shipped them, by name. On launch a program that still
/// matches one of these exactly (same day names and exercises) is brought up to the current
/// version in place (Seeder.updateUnchangedBuiltIns), keeping its days and so the rotation. One
/// the lifter has edited matches none and is left alone. Add the old definition here whenever a
/// built-in's days change; never edit an entry once it has shipped.
nonisolated enum PreviousBuiltInPrograms {
    /// Before 10–20 weekly sets for every major muscle: December 2026.
    enum December2026 {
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
    }

    static let all: [BuiltInProgram] = [
        December2026.upperLower, December2026.pushPullLegs, December2026.fullBody,
        December2026.fullBodyTwoDay, December2026.upperLowerFull,
        December2026.upperLowerStrengthSize, December2026.torsoLimbs,
        December2026.pushPullLegsUpperLower,
    ]
}
