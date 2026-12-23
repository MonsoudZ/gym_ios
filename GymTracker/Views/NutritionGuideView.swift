import SwiftUI

/// "How nutrition works": the whole nutrition side in plain words, from where the calorie target
/// comes from to what a food's numbers mean. DESIGN.md §3 has the evidence behind each rule.
struct NutritionGuideView: View {
    var body: some View {
        List {
            topic("The calorie target", "flame", """
                For the first two weeks the target is an estimate from your height, weight, age and \
                activity (the Mifflin–St Jeor formula). It's marked provisional, because formulas \
                like this are often off by a few hundred calories for any one person.

                After about 14 days of logged food and weigh-ins, the app measures what you actually \
                burn instead: if you ate 2,500 a day and your trend weight held still, you burn about \
                2,500. Your goal's rate is added or taken off that, and the weekly check switches \
                your target over in one step.
                """)
            topic("Trend weight", "chart.line.uptrend.xyaxis", """
                Scale weight swings with water, salt and food in your gut. The app smooths it into a \
                trend (each weigh-in moves it a tenth of the way) and only ever reads the trend. One \
                heavy morning changes nothing; a week of them does.
                """)
            topic("The weekly check", "calendar", """
                Your target stays the same all week. Once a week the app re-measures what you burn \
                and moves the target to that number plus your goal's offset: by no more than 150 \
                kcal in one week, and not at all when it's within 50. Because the measurement \
                already reflects whether you're losing or gaining on pace, nothing else is added on \
                top. Nothing changes until you tap Apply, and you can undo it for the rest of that day.
                """)
            topic("Protein, fat and carbs", "chart.pie", """
                Protein: 1.8 g per kg of bodyweight, 2.2 g when cutting. That's where muscle gains \
                plateau in the research, with a margin. Above a BMI of 27 for your height, it's \
                counted per kg of that weight instead, because protein needs follow lean mass.
                Fat: 25% of calories, never under 0.7 g per kg.
                Carbs: whatever is left, so they change first when calories do.
                Fibre: a soft target of 14 g per 1,000 kcal.
                """)
            topic("Logging honestly", "checkmark.seal", """
                The measured target is only as good as what you log. Missing a day is fine: days \
                with nothing logged are left out rather than counted as zero. A half-logged day would \
                make you look like you burn less than you do, so a day far under your usual intake is \
                left out on its own, and "Fully logged" under any day's food lets you leave one out \
                or count it back in.
                """)
            topic("Cardio and exercise calories", "figure.run", """
                Don't eat back the calories a run or a bike ride burned. The measured target is \
                worked out from what you eat and how your weight moves, so the cardio you usually do \
                is already in it. Adding it again would count it twice. If you start doing much more \
                cardio than before, the weekly check will pick that up within two or three weeks.
                """)
            topic("Where foods come from", "fork.knife", """
                Search shows your own foods first, then about 430 everyday foods bundled in the app, \
                then branded products from Open Food Facts. Scanning a barcode looks the product up \
                in Open Food Facts. Its listings are entered by volunteers, so when a product's \
                calories don't match its protein, carbs and fat, the log screen says so.

                The bundled foods come from USDA FoodData Central, each matched by hand to one USDA \
                record. They're typical values: when a package's label differs, scan it or create the \
                food from the label.
                """)
            topic("Portions", "scalemass", """
                Every food is stored per 100 g. A cup, tablespoon, piece or serving is turned into \
                grams with that food's own weight: a cup of oats is 81 g, a cup of milk 244 g. A \
                kitchen scale is the most accurate option, and cups are fine for most things.
                """)
            topic("The detail nutrients", "list.bullet.rectangle", """
                Beyond the macros, foods can carry sugar, saturated fat, sodium, cholesterol and \
                potassium. Bundled foods have all five, and most scanned products have some.

                A value a food doesn't give is unknown, never zero. "Full nutrition" under the day's \
                food adds up each nutrient over the foods that gave it, and says "from 3 of 5 foods" \
                when some didn't. So that total is a minimum, not the whole day.

                The reference lines come from public guidelines: sodium under 2,300 mg (US Dietary \
                Guidelines), saturated fat under 10% of calories, and potassium of 3,400 mg for men \
                or 2,600 mg for women (National Academies). Total sugar and cholesterol have no daily \
                number in current guidelines, so none is shown.
                """)
            Section {
                Text("This is general information for healthy adults, not medical advice. If you have a medical condition, follow your clinician's targets.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("How nutrition works")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func topic(_ title: String, _ icon: String, _ text: String) -> some View {
        Section {
            Text(text).font(.subheadline)
        } header: {
            Label(title, systemImage: icon).foregroundStyle(Color.primary).font(.headline).textCase(nil)
        }
    }
}
