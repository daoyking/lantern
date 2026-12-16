// EmojiService.swift — Sapphire "Emoji" subset (local picker + real typing)
//
// A local emoji picker: search / browse by category, skin tone, recents, and
// type the selected emoji into the FRONTMOST app via CGEvent Unicode injection
// — the clipboard is never touched (matching Sapphire's promise). Accessibility
// permission is required to post synthetic key events; without it the service
// honestly degrades to "copy to clipboard" and says so in the status text.
//
// HONEST SCOPE:
//   • Global Slack-style ":shortcode:" live suggestions while typing are NOT
//     included — they need a mutable global key tap + password-field detection
//     + inline replacement, which is intrusive and risky. The picker + manual
//     shortcode search below cover the useful part without watching keystrokes.
//   • Data is a curated built-in set (no network, no private system bundles).

import AppKit
import Combine
import Foundation

final class EmojiService: BaseFeatureService {

    static let shared = EmojiService(feature: .emoji)

    // MARK: - Model
    struct Emoji: Identifiable, Hashable {
        let char: String
        let shortcode: String      // :smile:
        let name: String           // Chinese display name
        let keywords: String       // English search terms
        let category: Category
        var id: String { shortcode }
    }

    enum Category: String, CaseIterable, Identifiable {
        case smileys, people, gestures, animals, food, symbols
        var id: String { rawValue }
    }

    // MARK: - Skin tone
    /// U+1F3FB..U+1F3FF applied only to emoji that support a tone modifier.
    private static let toneModifiers = ["", "\u{1F3FB}", "\u{1F3FC}", "\u{1F3FD}", "\u{1F3FE}", "\u{1F3FF}"]
    /// Shortcodes whose base glyph accepts a Fitzpatrick modifier.
    private static let toneCapable: Set<String> = [
        "wave", "ok_hand", "thumbsup", "thumbsdown", "point_up", "point_down",
        "point_left", "point_right", "clap", "handshake", "pray", "muscle",
        "person", "man", "woman", "boy", "girl", "older_man", "older_woman",
        "baby", "man_technologist", "woman_technologist", "runner", "walking",
        "dancer", "couple", "family", "judge", "doctor", "police", "chef"
    ]

    // MARK: - Published state
    @Published private(set) var recentCodes: [String] = []
    @Published var searchText = ""
    @Published var selectedCategory: Category? = nil
    @Published var toneIndex = 0
    @Published private(set) var panelOpen = false
    @Published private(set) var statusText = ""

    /// Frontmost app captured just before the picker opens; emoji are typed here.
    private var targetApp: NSRunningApplication?

    // MARK: - Settings
    private static let kRecents = "recents"
    private static let kTone = "tone"
    private func key(_ k: String) -> String {
        DefaultsKey.featureSettingKey(AppFeature.emoji.rawValue, key: k)
    }

    override init(feature: AppFeature) {
        super.init(feature: feature)
        let defaults = UserDefaults.standard
        self.recentCodes = defaults.stringArray(forKey: key(Self.kRecents)) ?? []
        self.toneIndex = defaults.integer(forKey: key(Self.kTone))
    }

    override public func start() throws {}
    override public func stop() throws { closePanel() }

    // MARK: - Data (curated, offline)
    static let allEmoji: [Emoji] = [
        // Smileys & emotion
        Emoji(char: "😀", shortcode: "grinning", name: "笑脸", keywords: "grin smile happy face", category: .smileys),
        Emoji(char: "😃", shortcode: "smiley", name: "开心", keywords: "smile happy joy", category: .smileys),
        Emoji(char: "😄", shortcode: "smile", name: "微笑", keywords: "smile happy laugh", category: .smileys),
        Emoji(char: "😁", shortcode: "grin", name: "露齿笑", keywords: "grin teeth happy", category: .smileys),
        Emoji(char: "😆", shortcode: "laughing", name: "大笑", keywords: "laugh satisfied", category: .smileys),
        Emoji(char: "😂", shortcode: "joy", name: "笑哭", keywords: "tears laugh cry funny", category: .smileys),
        Emoji(char: "🤣", shortcode: "rofl", name: "笑翻", keywords: "roll laugh funny", category: .smileys),
        Emoji(char: "😊", shortcode: "blush", name: "害羞", keywords: "blush smile shy", category: .smileys),
        Emoji(char: "😍", shortcode: "heart_eyes", name: "花痴", keywords: "love heart eyes", category: .smileys),
        Emoji(char: "🥰", shortcode: "smiling_face_with_hearts", name: "爱你", keywords: "love hearts smile", category: .smileys),
        Emoji(char: "😘", shortcode: "kissing_heart", name: "飞吻", keywords: "kiss love", category: .smileys),
        Emoji(char: "😎", shortcode: "sunglasses", name: "墨镜", keywords: "cool sunglasses", category: .smileys),
        Emoji(char: "🤩", shortcode: "star_struck", name: "星星眼", keywords: "star struck amazed", category: .smileys),
        Emoji(char: "🥳", shortcode: "partying_face", name: "庆祝", keywords: "party celebrate", category: .smileys),
        Emoji(char: "😏", shortcode: "smirk", name: "坏笑", keywords: "smirk cheeky", category: .smileys),
        Emoji(char: "😴", shortcode: "sleeping", name: "睡觉", keywords: "sleep tired zzz", category: .smileys),
        Emoji(char: "🤔", shortcode: "thinking", name: "思考", keywords: "think hmm", category: .smileys),
        Emoji(char: "🤨", shortcode: "raised_eyebrow", name: "挑眉", keywords: "eyebrow skeptical", category: .smileys),
        Emoji(char: "😐", shortcode: "neutral_face", name: "面无表情", keywords: "neutral meh", category: .smileys),
        Emoji(char: "😑", shortcode: "expressionless", name: "无语", keywords: "expressionless blank", category: .smileys),
        Emoji(char: "😬", shortcode: "grimacing", name: "尴尬", keywords: "grimace awkward", category: .smileys),
        Emoji(char: "🙄", shortcode: "roll_eyes", name: "翻白眼", keywords: "roll eyes annoyed", category: .smileys),
        Emoji(char: "😳", shortcode: "flushed", name: "脸红", keywords: "flushed embarrassed", category: .smileys),
        Emoji(char: "🥺", shortcode: "pleading_face", name: "可怜", keywords: "please plead puppy", category: .smileys),
        Emoji(char: "😢", shortcode: "cry", name: "哭", keywords: "cry sad tear", category: .smileys),
        Emoji(char: "😭", shortcode: "sob", name: "大哭", keywords: "sob cry sad", category: .smileys),
        Emoji(char: "😤", shortcode: "triumph", name: "生气", keywords: "triumph angry", category: .smileys),
        Emoji(char: "😡", shortcode: "rage", name: "愤怒", keywords: "rage angry mad", category: .smileys),
        Emoji(char: "🤯", shortcode: "exploding_head", name: "震惊", keywords: "mind blown shock", category: .smileys),
        Emoji(char: "😱", shortcode: "scream", name: "尖叫", keywords: "scream fear shock", category: .smileys),
        Emoji(char: "🤗", shortcode: "hugging", name: "拥抱", keywords: "hug thanks", category: .smileys),
        Emoji(char: "🤭", shortcode: "hand_over_mouth", name: "捂嘴", keywords: "giggle secret", category: .smileys),
        Emoji(char: "😇", shortcode: "innocent", name: "天使", keywords: "innocent angel halo", category: .smileys),
        Emoji(char: "🤡", shortcode: "clown_face", name: "小丑", keywords: "clown silly", category: .smileys),
        Emoji(char: "👻", shortcode: "ghost", name: "幽灵", keywords: "ghost boo", category: .smileys),
        Emoji(char: "🤖", shortcode: "robot", name: "机器人", keywords: "robot bot", category: .smileys),
        Emoji(char: "💀", shortcode: "skull", name: "骷髅", keywords: "skull dead", category: .smileys),
        Emoji(char: "😈", shortcode: "smiling_imp", name: "恶魔", keywords: "devil imp evil", category: .smileys),

        // People
        Emoji(char: "👋", shortcode: "wave", name: "挥手", keywords: "wave hello bye hand", category: .people),
        Emoji(char: "👍", shortcode: "thumbsup", name: "点赞", keywords: "thumbs up like yes", category: .people),
        Emoji(char: "👎", shortcode: "thumbsdown", name: "踩", keywords: "thumbs down dislike no", category: .people),
        Emoji(char: "👌", shortcode: "ok_hand", name: "OK", keywords: "ok perfect hand", category: .people),
        Emoji(char: "✌️", shortcode: "v", name: "胜利", keywords: "victory peace", category: .people),
        Emoji(char: "🤞", shortcode: "crossed_fingers", name: "祈祷", keywords: "fingers crossed luck", category: .people),
        Emoji(char: "🤟", shortcode: "love_you_gesture", name: "爱你手势", keywords: "love you gesture", category: .people),
        Emoji(char: "🤘", shortcode: "metal", name: "摇滚", keywords: "metal rock horns", category: .people),
        Emoji(char: "👏", shortcode: "clap", name: "鼓掌", keywords: "clap applause", category: .people),
        Emoji(char: "🙌", shortcode: "raised_hands", name: "举手", keywords: "raised hands celebrate", category: .people),
        Emoji(char: "🤝", shortcode: "handshake", name: "握手", keywords: "handshake deal", category: .people),
        Emoji(char: "🙏", shortcode: "pray", name: "合十", keywords: "pray thanks please", category: .people),
        Emoji(char: "💪", shortcode: "muscle", name: "加油", keywords: "muscle strong flex", category: .people),
        Emoji(char: "🧠", shortcode: "brain", name: "大脑", keywords: "brain smart think", category: .people),
        Emoji(char: "👀", shortcode: "eyes", name: "围观", keywords: "eyes look watch", category: .people),
        Emoji(char: "👶", shortcode: "baby", name: "婴儿", keywords: "baby newborn", category: .people),
        Emoji(char: "👨", shortcode: "man", name: "男人", keywords: "man male", category: .people),
        Emoji(char: "👩", shortcode: "woman", name: "女人", keywords: "woman female", category: .people),
        Emoji(char: "🧑‍💻", shortcode: "technologist", name: "程序员", keywords: "technologist coder developer", category: .people),
        Emoji(char: "👨‍🍳", shortcode: "chef", name: "厨师", keywords: "chef cook", category: .people),
        Emoji(char: "👮", shortcode: "police", name: "警察", keywords: "police officer", category: .people),
        Emoji(char: "👩‍⚕️", shortcode: "doctor", name: "医生", keywords: "doctor nurse medical", category: .people),
        Emoji(char: "🧑‍⚖️", shortcode: "judge", name: "法官", keywords: "judge law", category: .people),
        Emoji(char: "🏃", shortcode: "runner", name: "跑步", keywords: "run runner", category: .people),
        Emoji(char: "🚶", shortcode: "walking", name: "走路", keywords: "walk walking", category: .people),
        Emoji(char: "💃", shortcode: "dancer", name: "跳舞", keywords: "dance dancer", category: .people),
        Emoji(char: "👨‍👩‍👧", shortcode: "family", name: "家庭", keywords: "family parents child", category: .people),
        Emoji(char: "💑", shortcode: "couple", name: "情侣", keywords: "couple love heart", category: .people),

        // Gestures / body
        Emoji(char: "☝️", shortcode: "point_up", name: "向上", keywords: "point up", category: .gestures),
        Emoji(char: "👇", shortcode: "point_down", name: "向下", keywords: "point down", category: .gestures),
        Emoji(char: "👈", shortcode: "point_left", name: "向左", keywords: "point left", category: .gestures),
        Emoji(char: "👉", shortcode: "point_right", name: "向右", keywords: "point right", category: .gestures),
        Emoji(char: "👊", shortcode: "fist", name: "拳头", keywords: "fist punch", category: .gestures),
        Emoji(char: "✍️", shortcode: "writing_hand", name: "写字", keywords: "write hand pen", category: .gestures),
        Emoji(char: "🤙", shortcode: "call_me", name: "打电话", keywords: "call me hand", category: .gestures),
        Emoji(char: "🫰", shortcode: "finger_heart", name: "手指心", keywords: "finger heart love", category: .gestures),
        Emoji(char: "🫶", shortcode: "heart_hands", name: "手比心", keywords: "heart hands love", category: .gestures),
        Emoji(char: "🖐️", shortcode: "hand", name: "手掌", keywords: "hand palm", category: .gestures),
        Emoji(char: "🤚", shortcode: "raised_back_of_hand", name: "手背", keywords: "hand back", category: .gestures),
        Emoji(char: "🫡", shortcode: "saluting_face", name: "敬礼", keywords: "salute respect", category: .gestures),
        Emoji(char: "🫠", shortcode: "melting_face", name: "融化", keywords: "melt hot tired", category: .gestures),
        Emoji(char: "🫨", shortcode: "shaking_face", name: "震惊", keywords: "shake shock", category: .gestures),
        Emoji(char: "👁️", shortcode: "eye", name: "眼睛", keywords: "eye look", category: .gestures),
        Emoji(char: "👂", shortcode: "ear", name: "耳朵", keywords: "ear listen", category: .gestures),
        Emoji(char: "👃", shortcode: "nose", name: "鼻子", keywords: "nose", category: .gestures),
        Emoji(char: "🦵", shortcode: "leg", name: "腿", keywords: "leg", category: .gestures),
        Emoji(char: "🦶", shortcode: "foot", name: "脚", keywords: "foot", category: .gestures),

        // Animals & nature
        Emoji(char: "🐶", shortcode: "dog", name: "狗", keywords: "dog puppy", category: .animals),
        Emoji(char: "🐱", shortcode: "cat", name: "猫", keywords: "cat kitten", category: .animals),
        Emoji(char: "🐭", shortcode: "mouse", name: "老鼠", keywords: "mouse", category: .animals),
        Emoji(char: "🐹", shortcode: "hamster", name: "仓鼠", keywords: "hamster", category: .animals),
        Emoji(char: "🐰", shortcode: "rabbit", name: "兔子", keywords: "rabbit bunny", category: .animals),
        Emoji(char: "🦊", shortcode: "fox", name: "狐狸", keywords: "fox", category: .animals),
        Emoji(char: "🐻", shortcode: "bear", name: "熊", keywords: "bear", category: .animals),
        Emoji(char: "🐼", shortcode: "panda", name: "熊猫", keywords: "panda", category: .animals),
        Emoji(char: "🐨", shortcode: "koala", name: "考拉", keywords: "koala", category: .animals),
        Emoji(char: "🐯", shortcode: "tiger", name: "老虎", keywords: "tiger", category: .animals),
        Emoji(char: "🦁", shortcode: "lion", name: "狮子", keywords: "lion", category: .animals),
        Emoji(char: "🐮", shortcode: "cow", name: "牛", keywords: "cow", category: .animals),
        Emoji(char: "🐷", shortcode: "pig", name: "猪", keywords: "pig", category: .animals),
        Emoji(char: "🐸", shortcode: "frog", name: "青蛙", keywords: "frog", category: .animals),
        Emoji(char: "🐵", shortcode: "monkey", name: "猴子", keywords: "monkey", category: .animals),
        Emoji(char: "🐔", shortcode: "chicken", name: "鸡", keywords: "chicken", category: .animals),
        Emoji(char: "🐧", shortcode: "penguin", name: "企鹅", keywords: "penguin", category: .animals),
        Emoji(char: "🦄", shortcode: "unicorn", name: "独角兽", keywords: "unicorn magic", category: .animals),
        Emoji(char: "🐝", shortcode: "bee", name: "蜜蜂", keywords: "bee honey", category: .animals),
        Emoji(char: "🦋", shortcode: "butterfly", name: "蝴蝶", keywords: "butterfly", category: .animals),
        Emoji(char: "🌸", shortcode: "cherry_blossom", name: "樱花", keywords: "flower blossom", category: .animals),
        Emoji(char: "🌻", shortcode: "sunflower", name: "向日葵", keywords: "sunflower flower", category: .animals),
        Emoji(char: "🌈", shortcode: "rainbow", name: "彩虹", keywords: "rainbow pride", category: .animals),
        Emoji(char: "🔥", shortcode: "fire", name: "火", keywords: "fire hot lit", category: .animals),
        Emoji(char: "⭐", shortcode: "star", name: "星星", keywords: "star", category: .animals),
        Emoji(char: "🌙", shortcode: "crescent_moon", name: "月亮", keywords: "moon night", category: .animals),
        Emoji(char: "☀️", shortcode: "sunny", name: "太阳", keywords: "sun sunny", category: .animals),

        // Food & drink
        Emoji(char: "🍎", shortcode: "apple", name: "苹果", keywords: "apple fruit", category: .food),
        Emoji(char: "🍊", shortcode: "orange", name: "橙子", keywords: "orange fruit", category: .food),
        Emoji(char: "🍋", shortcode: "lemon", name: "柠檬", keywords: "lemon fruit", category: .food),
        Emoji(char: "🍉", shortcode: "watermelon", name: "西瓜", keywords: "watermelon fruit", category: .food),
        Emoji(char: "🍇", shortcode: "grapes", name: "葡萄", keywords: "grapes fruit", category: .food),
        Emoji(char: "🍓", shortcode: "strawberry", name: "草莓", keywords: "strawberry fruit", category: .food),
        Emoji(char: "🍑", shortcode: "peach", name: "桃子", keywords: "peach fruit", category: .food),
        Emoji(char: "🥑", shortcode: "avocado", name: "牛油果", keywords: "avocado", category: .food),
        Emoji(char: "🍔", shortcode: "hamburger", name: "汉堡", keywords: "burger hamburger", category: .food),
        Emoji(char: "🍕", shortcode: "pizza", name: "披萨", keywords: "pizza", category: .food),
        Emoji(char: "🌮", shortcode: "taco", name: "塔可", keywords: "taco mexican", category: .food),
        Emoji(char: "🍜", shortcode: "ramen", name: "拉面", keywords: "ramen noodles", category: .food),
        Emoji(char: "🍣", shortcode: "sushi", name: "寿司", keywords: "sushi japanese", category: .food),
        Emoji(char: "🍰", shortcode: "cake", name: "蛋糕", keywords: "cake dessert", category: .food),
        Emoji(char: "🍩", shortcode: "doughnut", name: "甜甜圈", keywords: "donut doughnut", category: .food),
        Emoji(char: "🍪", shortcode: "cookie", name: "饼干", keywords: "cookie", category: .food),
        Emoji(char: "☕", shortcode: "coffee", name: "咖啡", keywords: "coffee tea hot", category: .food),
        Emoji(char: "🍵", shortcode: "tea", name: "茶", keywords: "tea green", category: .food),
        Emoji(char: "🍺", shortcode: "beer", name: "啤酒", keywords: "beer drink", category: .food),
        Emoji(char: "🍷", shortcode: "wine", name: "红酒", keywords: "wine drink", category: .food),

        // Symbols
        Emoji(char: "❤️", shortcode: "heart", name: "红心", keywords: "heart love red", category: .symbols),
        Emoji(char: "🧡", shortcode: "orange_heart", name: "橙心", keywords: "heart orange", category: .symbols),
        Emoji(char: "💛", shortcode: "yellow_heart", name: "黄心", keywords: "heart yellow", category: .symbols),
        Emoji(char: "💚", shortcode: "green_heart", name: "绿心", keywords: "heart green", category: .symbols),
        Emoji(char: "💙", shortcode: "blue_heart", name: "蓝心", keywords: "heart blue", category: .symbols),
        Emoji(char: "💜", shortcode: "purple_heart", name: "紫心", keywords: "heart purple", category: .symbols),
        Emoji(char: "🖤", shortcode: "black_heart", name: "黑心", keywords: "heart black", category: .symbols),
        Emoji(char: "💔", shortcode: "broken_heart", name: "心碎", keywords: "broken heart sad", category: .symbols),
        Emoji(char: "💯", shortcode: "100", name: "满分", keywords: "hundred 100 perfect", category: .symbols),
        Emoji(char: "✅", shortcode: "white_check_mark", name: "完成", keywords: "check done yes", category: .symbols),
        Emoji(char: "❌", shortcode: "x", name: "错误", keywords: "x cross no wrong", category: .symbols),
        Emoji(char: "⚠️", shortcode: "warning", name: "警告", keywords: "warning alert", category: .symbols),
        Emoji(char: "🎉", shortcode: "tada", name: "庆祝", keywords: "party celebrate tada", category: .symbols),
        Emoji(char: "🎊", shortcode: "confetti_ball", name: "彩带", keywords: "confetti party", category: .symbols),
        Emoji(char: "🚀", shortcode: "rocket", name: "火箭", keywords: "rocket launch fast", category: .symbols),
        Emoji(char: "💡", shortcode: "bulb", name: "灯泡", keywords: "idea bulb light", category: .symbols),
        Emoji(char: "🔒", shortcode: "lock", name: "锁", keywords: "lock secure", category: .symbols),
        Emoji(char: "🔑", shortcode: "key", name: "钥匙", keywords: "key password", category: .symbols),
        Emoji(char: "⏰", shortcode: "alarm_clock", name: "闹钟", keywords: "alarm clock time", category: .symbols),
        Emoji(char: "📌", shortcode: "pushpin", name: "图钉", keywords: "pin pushpin", category: .symbols),
        Emoji(char: "🎯", shortcode: "dart", name: "目标", keywords: "target goal dart", category: .symbols),
        Emoji(char: "🏆", shortcode: "trophy", name: "奖杯", keywords: "trophy win", category: .symbols),
        Emoji(char: "💰", shortcode: "moneybag", name: "钱袋", keywords: "money bag rich", category: .symbols),
        Emoji(char: "📈", shortcode: "chart_increasing", name: "上涨", keywords: "chart up growth stock", category: .symbols),
        Emoji(char: "🌍", shortcode: "earth_africa", name: "地球", keywords: "earth world globe", category: .symbols),
    ]

    // MARK: - Search / browse
    /// Applies the selected tone modifier to an emoji glyph if supported.
    func glyph(for emoji: Emoji) -> String {
        guard Self.toneCapable.contains(emoji.shortcode), toneIndex > 0 else { return emoji.char }
        var scalars = Array(emoji.char.unicodeScalars)
        let mod = Self.toneModifiers[toneIndex].unicodeScalars.first!
        scalars.insert(mod, at: 1)
        return String(String.UnicodeScalarView(scalars))
    }

    var filteredEmoji: [Emoji] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ":", with: "")
            .lowercased()
        if !q.isEmpty {
            return Self.allEmoji.filter { e in
                e.shortcode.contains(q) || e.name.contains(q) || e.keywords.contains(q)
            }
        }
        if let cat = selectedCategory {
            return Self.allEmoji.filter { $0.category == cat }
        }
        // No query / no category → recents first, then everything.
        var result: [Emoji] = []
        for code in recentCodes {
            if let e = Self.allEmoji.first(where: { $0.shortcode == code }) { result.append(e) }
        }
        let seen = Set(result.map { $0.shortcode })
        result.append(contentsOf: Self.allEmoji.filter { !seen.contains($0.shortcode) })
        return result
    }

    var recentEmoji: [Emoji] {
        recentCodes.compactMap { code in Self.allEmoji.first { $0.shortcode == code } }
    }

    // MARK: - Panel lifecycle
    func openPanel() {
        targetApp = NSWorkspace.shared.frontmostApplication
        panelOpen = true
    }

    func closePanel() {
        panelOpen = false
        targetApp = nil
    }

    // MARK: - Insert (real typing, clipboard untouched)
    /// Types the emoji into the app that was frontmost before the picker opened.
    /// Requires Accessibility; without it, degrades to clipboard copy + notice.
    func insert(_ emoji: Emoji) {
        let text = glyph(for: emoji)
        recordRecent(emoji.shortcode)

        guard AXIsProcessTrusted() else {
            ClipboardService.shared?.copy(text)
            statusText = L("emoji.fallbackCopy", "No Accessibility permission — copied to clipboard instead")
            return
        }

        let app = targetApp
        closePanel()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            app?.activate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                Self.typeUnicode(text)
                self.statusText = L("emoji.typed", "Typed into the previous app")
            }
        }
    }

    /// Posts a Unicode string as synthetic key events (public CGEvent API).
    private static func typeUnicode(_ text: String) {
        var buf = Array(text.utf16)
        guard !buf.isEmpty else { return }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) else { return }
        down.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: &buf)
        up.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: &buf)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func recordRecent(_ code: String) {
        var list = recentCodes.filter { $0 != code }
        list.insert(code, at: 0)
        recentCodes = Array(list.prefix(20))
        UserDefaults.standard.set(recentCodes, forKey: key(Self.kRecents))
    }

    func setTone(_ index: Int) {
        toneIndex = max(0, min(Self.toneModifiers.count - 1, index))
        UserDefaults.standard.set(toneIndex, forKey: key(Self.kTone))
    }

    /// Exposed for the recorder UI: type an arbitrary string (e.g. manual shortcode test).
    func typeText(_ text: String) {
        guard AXIsProcessTrusted() else {
            ClipboardService.shared?.copy(text)
            statusText = L("emoji.fallbackCopy", "No Accessibility permission — copied to clipboard instead")
            return
        }
        closePanel()
        let app = targetApp
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            app?.activate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                Self.typeUnicode(text)
                self.statusText = L("emoji.typed", "Typed into the previous app")
            }
        }
    }
}
