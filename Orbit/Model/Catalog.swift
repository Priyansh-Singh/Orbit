import Foundation

struct CatalogItem: Identifiable, Hashable {
    let id: String
    let title: String
    let emoji: String
    let color: Int
    let minutes: Int
    let start: Int
    let tod: TimeOfDay
}

struct ListTemplate: Identifiable, Hashable {
    let id: String
    let name: String
    let emoji: String
}

enum Catalog {
    private static func item(_ id: String, _ title: String, _ emoji: String, _ color: Pastel, _ minutes: Int, _ h: Int, _ m: Int, _ tod: TimeOfDay) -> CatalogItem {
        CatalogItem(id: id, title: title, emoji: emoji, color: color.rawValue, minutes: minutes, start: h * 60 + m, tod: tod)
    }

    static let morning: [CatalogItem] = [
        item("m.wake", "Wake up", "🌅", .lavender, 5, 7, 0, .morning),
        item("m.prayer", "Morning prayer", "🧎", .periwinkle, 10, 7, 5, .morning),
        item("m.bed", "Make bed", "🛏️", .sky, 3, 7, 15, .morning),
        item("m.teeth", "Brush teeth", "🪥", .lime, 5, 7, 20, .morning),
        item("m.water", "Drink water", "💧", .sky, 2, 7, 25, .morning),
        item("m.meds", "Take meds", "💊", .cream, 2, 7, 30, .morning),
        item("m.shower", "Shower", "🛁", .lavender, 10, 7, 35, .morning),
        item("m.breakfast", "Breakfast", "🍳", .peach, 20, 7, 50, .morning),
        item("m.plan", "Plan your day", "📝", .sage, 10, 8, 10, .morning),
        item("m.tidy", "Quick tidy", "🧹", .cream, 10, 8, 20, .morning),
        item("m.commute", "Commute to work", "🚌", .sky, 30, 8, 30, .morning),
    ]

    static let afternoon: [CatalogItem] = [
        item("a.plan", "Plan your day", "📝", .sage, 10, 12, 0, .afternoon),
        item("a.study", "Study", "📚", .periwinkle, 60, 14, 0, .afternoon),
        item("a.work", "Start work", "🧑‍💻", .steel, 15, 12, 30, .afternoon),
        item("a.emails", "Check emails", "📪", .sky, 15, 12, 15, .afternoon),
        item("a.deep", "Deep work", "🎧", .lavender, 90, 14, 0, .afternoon),
        item("a.lunch", "Lunch", "🌯", .peach, 30, 13, 0, .afternoon),
        item("a.coffee", "Coffee break", "☕", .cream, 15, 15, 30, .afternoon),
        item("a.water", "Drink water", "💧", .sky, 2, 16, 0, .afternoon),
        item("a.workout", "Workout", "💪", .steel, 45, 17, 0, .afternoon),
        item("a.kids", "Pick up kids", "🧒", .peach, 20, 15, 0, .afternoon),
        item("a.grocery", "Grocery shopping", "🥫", .rose, 40, 16, 30, .afternoon),
        item("a.social", "Socialize", "💜", .periwinkle, 60, 16, 0, .afternoon),
        item("a.commute", "Commute home", "🚌", .sky, 30, 16, 45, .afternoon),
    ]

    static let evening: [CatalogItem] = [
        item("e.dinner", "Have dinner", "🥙", .steel, 30, 19, 30, .evening),
        item("e.workout", "Workout", "🏋️", .rose, 45, 18, 30, .evening),
        item("e.yoga", "Yoga", "🧘", .mint, 20, 18, 30, .evening),
        item("e.homework", "Homework", "📚", .periwinkle, 45, 19, 0, .evening),
        item("e.tidy", "Quick tidy", "🧹", .cream, 10, 20, 15, .evening),
        item("e.laundry", "Do laundry", "🧺", .mint, 45, 20, 30, .evening),
        item("e.shower", "Take a shower", "🛁", .lavender, 15, 21, 0, .evening),
        item("e.prayer", "Evening prayer", "🤲", .periwinkle, 10, 21, 30, .evening),
        item("e.journal", "Journal", "📝", .sage, 10, 21, 45, .evening),
        item("e.tv", "Watch tv", "📺", .rose, 45, 20, 0, .evening),
        item("e.read", "Read a book", "📖", .rose, 20, 22, 0, .evening),
        item("e.dog", "Walk the dog", "🐕", .peach, 20, 18, 0, .evening),
        item("e.tea", "Drink tea", "🍵", .cream, 10, 21, 15, .evening),
        item("e.teeth", "Brush teeth", "🪥", .lime, 5, 22, 30, .evening),
        item("e.bed", "Go to bed", "🥱", .lavender, 5, 23, 0, .evening),
    ]

    static func items(for tod: TimeOfDay) -> [CatalogItem] {
        switch tod {
        case .morning: return morning
        case .afternoon: return afternoon
        case .evening: return evening
        case .anytime: return []
        }
    }

    static func suggested(for tod: TimeOfDay) -> [String] {
        switch tod {
        case .morning: return ["m.wake", "m.teeth", "m.water", "m.meds", "m.shower", "m.breakfast", "m.plan"]
        case .afternoon: return ["a.lunch", "a.deep", "a.coffee", "a.water"]
        case .evening: return ["e.dinner", "e.tidy", "e.read", "e.teeth", "e.bed"]
        case .anytime: return []
        }
    }

    static func item(withId id: String) -> CatalogItem? {
        (morning + afternoon + evening).first { $0.id == id }
    }

    // MARK: Lists

    static let lists: [ListTemplate] = [
        ListTemplate(id: "groceries", name: "Groceries", emoji: "🛒"),
        ListTemplate(id: "home", name: "Home", emoji: "🏠"),
        ListTemplate(id: "cleaning", name: "Cleaning", emoji: "🧹"),
        ListTemplate(id: "work", name: "Work", emoji: "💼"),
        ListTemplate(id: "admin", name: "Admin", emoji: "📌"),
        ListTemplate(id: "money", name: "Money", emoji: "💸"),
        ListTemplate(id: "health", name: "Health", emoji: "💊"),
        ListTemplate(id: "school", name: "School", emoji: "🎒"),
        ListTemplate(id: "travel", name: "Travel", emoji: "🧳"),
        ListTemplate(id: "braindump", name: "Brain dump", emoji: "🧠"),
        ListTemplate(id: "watch", name: "Watch list", emoji: "🍿"),
        ListTemplate(id: "reading", name: "Reading list", emoji: "📚"),
        ListTemplate(id: "likes", name: "Things I like", emoji: "🌈"),
        ListTemplate(id: "holiday", name: "Holiday", emoji: "🎄"),
        ListTemplate(id: "newyear", name: "New Year", emoji: "✨"),
    ]

    static let suggestedLists = ["groceries", "home", "cleaning", "braindump"]

    static func template(withId id: String) -> ListTemplate? {
        lists.first { $0.id == id }
    }

    /// Ideas shown under "Suggested tasks" for a list.
    static func suggestions(forTemplate id: String?) -> [(String, String)] {
        switch id ?? "todo" {
        case "groceries":
            return [("Milk", "🥛"), ("Eggs", "🥚"), ("Bread", "🍞"), ("Bananas", "🍌"), ("Coffee", "☕"), ("Rice", "🍚"), ("Veggies", "🥦"), ("Cheese", "🧀"), ("Pasta", "🍝"), ("Yogurt", "🥣"), ("Apples", "🍎"), ("Snacks", "🍪"), ("Toilet paper", "🧻"), ("Chicken", "🍗")]
        case "cleaning":
            return [("Vacuum", "🧹"), ("Wipe counters", "🧽"), ("Take out trash", "🗑️"), ("Clean bathroom", "🚽"), ("Change bedsheets", "🛏️"), ("Do the dishes", "🍽️"), ("Mop floors", "🪣"), ("Dust shelves", "🪶"), ("Clean the fridge", "🧊")]
        case "home":
            return [("Water the plants", "🪴"), ("Change a lightbulb", "💡"), ("Fix that drip", "🔧"), ("Organize closet", "👕"), ("Declutter a drawer", "🗄️"), ("Replace filters", "🌬️")]
        case "work":
            return [("Reply to emails", "📧"), ("Prep for meeting", "🗂️"), ("Update the board", "📋"), ("Follow up with team", "🤝"), ("Write report", "📝"), ("Plan next week", "🗓️")]
        case "admin":
            return [("Pay bills", "💳"), ("Renew ID", "🪪"), ("File documents", "🗂️"), ("Cancel unused subscriptions", "✂️"), ("Book doctor", "🩺"), ("Tax paperwork", "🧾")]
        case "money":
            return [("Check budget", "📊"), ("Pay credit card", "💳"), ("Move money to savings", "🏦"), ("Review subscriptions", "🔁"), ("Log expenses", "🧾")]
        case "health":
            return [("Book a checkup", "🩺"), ("Refill meds", "💊"), ("Dentist appointment", "🦷"), ("Take vitamins", "🍊"), ("Stretch 10 min", "🧘"), ("Go for a walk", "🚶")]
        case "school":
            return [("Finish assignment", "📝"), ("Study for test", "📚"), ("Email teacher", "✉️"), ("Pack bag", "🎒"), ("Review notes", "🗒️")]
        case "travel":
            return [("Book tickets", "🎫"), ("Pack charger", "🔌"), ("Passport", "🛂"), ("Toiletries", "🧴"), ("Book hotel", "🏨"), ("Download maps", "🗺️")]
        case "braindump":
            return [("That idea from the shower", "💡"), ("Thing I keep forgetting", "🧠"), ("Someone to text back", "💬"), ("Something to look up", "🔎")]
        case "watch":
            return [("Documentary night", "🎬"), ("That show everyone talks about", "📺"), ("A comfort movie", "🍿"), ("An anime to try", "✨")]
        case "reading":
            return [("A cozy novel", "📖"), ("Non-fiction pick", "🧠"), ("Poetry collection", "✒️"), ("A graphic novel", "💥")]
        case "likes":
            return [("Sunny walks", "☀️"), ("Good coffee", "☕"), ("Favorite playlist", "🎧"), ("Baking", "🧁")]
        case "holiday":
            return [("Gift list", "🎁"), ("Decorations", "🎄"), ("Holiday cards", "💌"), ("Plan a get-together", "🥂")]
        case "newyear":
            return [("Pick a word for the year", "✨"), ("Reflect on this year", "📓"), ("One tiny habit", "🌱"), ("Clear the inbox", "📭")]
        default:
            return [("Reply to messages", "💬"), ("Book an appointment", "📅"), ("Pay a bill", "💳"), ("Refill prescription", "💊"), ("Call someone back", "📞"), ("Return a package", "📦"), ("Water the plants", "🪴"), ("Back up phone", "📱"), ("Schedule a haircut", "💇"), ("Update calendar", "🗓️")]
        }
    }

    static let emojiChoices: [String] = [
        "✨", "📝", "📚", "💼", "🧑‍💻", "📧", "📞", "💬", "📅", "🗓️",
        "🪥", "🛁", "🚿", "💊", "💧", "🍳", "🥪", "🌯", "🥙", "🍵",
        "☕", "🍎", "🥦", "🛒", "🧺", "🧹", "🧽", "🗑️", "🛏️", "🪴",
        "💪", "🏃", "🚶", "🧘", "🚲", "🏊", "⚽", "🎧", "🎸", "🎮",
        "📖", "🎬", "📺", "🎨", "✏️", "🧠", "💡", "🔎", "💳", "💰",
        "🚌", "🚗", "✈️", "🧳", "🐕", "🐈", "🧒", "👨‍👩‍👧", "🫂", "💜",
        "🙏", "🤲", "🌅", "🌙", "🥱", "🎁", "🎂", "🩺", "🦷", "🔧",
    ]
}

// MARK: - Emoji & duration guessing

enum EmojiGuesser {
    private static let rules: [([String], String)] = [
        (["dog", "puppy"], "🐕"),
        (["cat", "litter"], "🐈"),
        (["brush teeth", "teeth", "floss"], "🪥"),
        (["shower"], "🚿"),
        (["bath"], "🛁"),
        (["meds", "medication", "medicine", "pill", "pills", "vitamin", "vitamins", "prescription"], "💊"),
        (["water", "hydrate"], "💧"),
        (["breakfast"], "🍳"),
        (["lunch"], "🥪"),
        (["dinner", "cook", "cooking", "meal"], "🍲"),
        (["coffee"], "☕"),
        (["tea"], "🍵"),
        (["grocer", "groceries", "supermarket"], "🛒"),
        (["shop", "shopping", "buy", "order"], "🛍️"),
        (["laundry", "washing"], "🧺"),
        (["dishes"], "🍽️"),
        (["vacuum", "tidy", "clean", "cleaning", "declutter", "sweep", "mop"], "🧹"),
        (["trash", "garbage", "bins", "recycling"], "🗑️"),
        (["bed", "sleep", "nap"], "🛌"),
        (["gym", "workout", "exercise", "lift", "weights"], "💪"),
        (["run", "running", "jog"], "🏃"),
        (["walk", "stroll"], "🚶"),
        (["yoga", "stretch", "meditate", "meditation", "breathe"], "🧘"),
        (["bike", "cycle", "cycling"], "🚲"),
        (["swim", "swimming"], "🏊"),
        (["read", "reading", "novel"], "📖"),
        (["study", "homework", "revise", "revision", "exam", "class", "lecture", "course"], "📚"),
        (["write", "essay", "report", "draft", "journal", "notes"], "📝"),
        (["code", "coding", "program", "deploy", "bug", "pr"], "🧑‍💻"),
        (["email", "emails", "inbox", "mail"], "📧"),
        (["call", "phone", "ring"], "📞"),
        (["text", "message", "reply", "dm"], "💬"),
        (["meeting", "standup", "sync", "interview"], "🗓️"),
        (["appointment", "book", "schedule"], "📅"),
        (["doctor", "gp", "checkup", "therapy", "therapist"], "🩺"),
        (["dentist"], "🦷"),
        (["pay", "bill", "bills", "rent", "invoice", "tax", "taxes"], "💳"),
        (["bank", "budget", "money", "savings", "finance"], "💰"),
        (["plan", "planning", "organize", "organise", "prioritize"], "📋"),
        (["plant", "plants", "garden", "gardening"], "🪴"),
        (["car", "drive", "petrol", "gas", "fuel"], "🚗"),
        (["bus", "train", "commute"], "🚌"),
        (["flight", "airport", "travel", "trip", "pack", "packing"], "🧳"),
        (["kids", "kid", "school run", "pick up", "daycare"], "🧒"),
        (["mom", "mum", "dad", "family", "parents", "grandma", "grandpa"], "👨‍👩‍👧"),
        (["friend", "friends", "hang", "social", "party"], "🫂"),
        (["birthday", "cake"], "🎂"),
        (["gift", "present"], "🎁"),
        (["guitar", "piano", "practice", "music", "sing"], "🎸"),
        (["game", "gaming", "play"], "🎮"),
        (["movie", "film", "watch", "show", "series", "tv"], "🎬"),
        (["draw", "paint", "art", "sketch", "design"], "🎨"),
        (["haircut", "hair", "barber"], "💇"),
        (["fix", "repair", "assemble"], "🔧"),
        (["package", "parcel", "return", "post office", "post"], "📦"),
        (["idea", "ideas", "brainstorm"], "💡"),
        (["research", "look up", "google", "search"], "🔎"),
        (["pray", "prayer", "church", "mosque", "temple"], "🙏"),
        (["relax", "rest", "break", "chill"], "🌿"),
    ]

    static func emoji(for title: String, fallback: String = "✨") -> String {
        let lower = title.lowercased()
        let words = lower.split(whereSeparator: { !$0.isLetter }).map(String.init)
        for (keywords, emoji) in rules {
            for k in keywords {
                if k.contains(" ") {
                    if lower.contains(k) { return emoji }
                } else if words.contains(where: { $0 == k || (k.count >= 4 && $0.hasPrefix(k)) }) {
                    return emoji
                }
            }
        }
        return fallback
    }

    private static let durations: [([String], Int)] = [
        (["email", "emails", "reply", "text", "message", "call", "phone", "pay", "bill", "book", "order", "water", "meds", "pill"], 10),
        (["groceries", "grocery", "shopping", "laundry", "cook", "dinner", "clean", "cleaning"], 45),
        (["gym", "workout", "exercise", "run", "meeting", "study", "homework", "report", "essay", "deep"], 60),
        (["read", "walk", "yoga", "lunch", "tidy", "journal", "plan"], 20),
    ]

    static func minutes(for title: String) -> Int {
        let words = title.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        for (keywords, m) in durations {
            if words.contains(where: { w in keywords.contains(where: { w == $0 || ($0.count >= 4 && w.hasPrefix($0)) }) }) {
                return m
            }
        }
        return 15
    }
}
