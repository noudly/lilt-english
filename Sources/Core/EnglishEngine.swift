import Foundation

struct Preferences {
    var predictions = true
    var capitalize = true
    var corrections = true
    var doubleSpacePeriod = true
    var numbersSelect = true
}

struct TextContext {
    let sentenceStart: Bool
    let previous: String
    let pair: String
    let literal: Bool

    init(_ preceding: String) {
        let left = String(preceding.suffix(96))
        let fragment = left.split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? ""
        let boundary = left.last?.isWhitespace ?? true
        let trim = left.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"“”‘’()[]{}«»"))
        let lastWord = trim.lowercased().split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? ""
        let abbreviation = ["mr.","mrs.","ms.","dr.","prof.","e.g.","i.e.","vs.","etc.","st.","jr.","sr."].contains(lastWord)
        let end = trim.last.map { "!?。！？\n\r".contains($0) || ($0 == "." && !abbreviation && boundary) } ?? true
        sentenceStart = end
        let tokens = trim.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" })
        previous = end ? "" : (tokens.last.map(String.init) ?? "")
        pair = end ? "" : tokens.suffix(2).joined(separator: " ")
        // Avoid editing a suffix of a word, a URL, an address, a path or an identifier.
        literal = !boundary && (fragment.contains(where: { "@/#_\\=~`$".contains($0) }) ||
            fragment.last.map { $0.isNumber || $0.isLetter || ".-:+".contains($0) } == true)
    }
}

struct Suggestions {
    var typed: String
    var words: [String] = []
    var automatic: String?
}

final class EnglishEngine {
    let model: LanguageModel
    init(model: LanguageModel) { self.model = model }

    // Exact spelling/casing is kept separate from the frequency tables.
    private static let caseForms: [String:String] = {
        let words = "I I'm I'd I'll I've iPhone iPad iOS macOS Mac MacBook iMac AirPods AirDrop AirPlay iMessage iCloud Apple SwiftUI AppKit InputMethodKit Xcode GitHub GitLab JavaScript TypeScript Python Linux Windows Android OpenAI ChatGPT Google Microsoft Gmail YouTube Instagram WhatsApp WeChat Spotify Netflix Discord TikTok Reddit HTML CSS JSON SQL PDF CPU GPU USB API AI WiFi Bluetooth IELTS TOEFL MATLAB NumPy English Chinese French Spanish German Japanese Korean Italian China Japan Finland Norway Italy Australia Canada Beijing Shanghai Tianjin Helsinki Tokyo London Paris Europe England Scotland Wales Ireland Britain America Germany France Spain January February March April June July August September October November December Monday Tuesday Wednesday Thursday Friday Saturday Sunday"
        return Dictionary(uniqueKeysWithValues: words.split(separator:" ").map { ($0.lowercased(),String($0)) })
    }()

    private static let fixes = [
        "teh":"the","hte":"the","thhe":"the","adn":"and","nad":"and","taht":"that",
        "thta":"that","thsi":"this","tihs":"this","waht":"what","whta":"what",
        "tahnk":"thank","thnak":"thank","thnaks":"thanks","thansk":"thanks","pleaes":"please",
        "helo":"hello","helllo":"hello","hwo":"how","whcih":"which",
        "becuase":"because","beacuse":"because","becasue":"because","becouse":"because",
        "recieve":"receive","recieved":"received","recieving":"receiving","wierd":"weird",
        "definately":"definitely","definitly":"definitely","definetely":"definitely",
        "seperate":"separate","tommorow":"tomorrow","tommorrow":"tomorrow","tomorow":"tomorrow",
        "untill":"until","adress":"address","enviroment":"environment","alot":"a lot",
        "wierdly":"weirdly","succesful":"successful","sucessful":"successful","shoud":"should",
        "coudl":"could","woudl":"would","shoudl":"should","wrold":"world","wolrd":"world",
        "frmo":"from","freind":"friend","freinds":"friends","langauge":"language",
        "thier":"their","acheive":"achieve","beleive":"believe","goverment":"government",
        "accomodation":"accommodation","neccessary":"necessary","necesary":"necessary",
        "occured":"occurred","comming":"coming","writting":"writing","exmaple":"example",
        "convinient":"convenient","conveniant":"convenient","studnet":"student",
        "digtal":"digital","simolify":"simplify","serveral":"several","scheduel":"schedule",
        "liberary":"library","annoucement":"announcement","oerspective":"perspective",
        "im":"i'm","ive":"i've","dont":"don't","didnt":"didn't","isnt":"isn't",
        "arent":"aren't","youre":"you're","doesnt":"doesn't","havent":"haven't",
        "wasnt":"wasn't","werent":"weren't","couldnt":"couldn't","wouldnt":"wouldn't",
        "shouldnt":"shouldn't","theyre":"they're","youve":"you've","weve":"we've",
        "hasnt":"hasn't","youll":"you'll","theyll":"they'll","theres":"there's",
        "thats":"that's","whats":"what's","couldve":"could've","wouldve":"would've"
    ]

    private static let phrases: [String:[String]] = [
        "i":["am","have","was","can","would","think","will","need","want","hope"],
        "i'm":["going","not","a","sorry","sure","looking","really","happy","trying"],
        "i would":["like","love","be","appreciate","say"], "would like":["to","a","you","some"],
        "i look":["forward","at","like"], "look forward":["to"], "looking forward":["to"],
        "thank":["you","the","everyone"], "thank you":["for","so","very","again"],
        "thanks":["for","so","again","a"], "see you":["later","tomorrow","soon","there"],
        "good":["morning","afternoon","evening","night","luck","to","job","idea"],
        "hello":["world","there","everyone","again","all"], "how":["are","to","do","can","is"],
        "how are":["you","things","we"], "nice to":["meet","see","hear","know"],
        "let me":["know","see","check","think"], "please let":["me","us"],
        "dear":["professor","sir","dr","colleagues"], "best":["regards","wishes","way"],
        "i am":["a","writing","interested","looking","going","sorry","not"],
        "interested in":["the","your","learning","applying","this"],
        "electrical":["engineering","power","energy","systems","equipment"],
        "machine":["learning","translation","vision"], "power":["system","systems","supply","grid"],
        "artificial":["intelligence","neural"], "natural language":["processing","understanding"]
    ]

    private func leads(_ context: TextContext) -> [String] {
        Self.phrases[context.pair] ?? Self.phrases[context.previous] ?? []
    }

    private func title(_ word: String) -> String { word.prefix(1).uppercased() + word.dropFirst() }

    func suggest(_ raw: String, context: TextContext, settings: Preferences) -> Suggestions {
        let key = raw.lowercased()
        let caps = raw.count > 1 && raw == raw.uppercased()
        let mixed = raw.dropFirst().contains(where: { $0.isUppercase })
        guard !raw.isEmpty, !context.literal, !mixed, !caps, raw.utf8.count <= 32 else {
            return Suggestions(typed:raw)
        }
        let capital = (settings.capitalize && context.sentenceStart) || raw.first?.isUppercase == true
        func present(_ word: String) -> String {
            if let form = Self.caseForms[word], settings.capitalize || (word != key && !word.hasPrefix("i'") && word != "i") { return form }
            return capital ? title(word) : word
        }
        let verbatim = settings.capitalize && ["i","i'm","i've","i'd","i'll"].contains(key)
            ? present(key) : (capital ? title(raw) : raw)
        var result = Suggestions(typed:verbatim)
        guard !key.hasSuffix("'") else { return result }
        var scores = [String:Double]()
        var shortMatch: String?
        if settings.predictions {
            let starts = model.matching(key, limit: 52)
            for word in starts { scores[word] = model.score(word) }
            let contextWords = model.following(context.previous, prefix: key)
            // A clear pair can disambiguate a two-letter prefix, such as "talk ab".
            if key.count == 2, !model.contains(key), let top = contextWords.first,
               top.1 - (contextWords.dropFirst().first?.1 ?? 0) >= 1.55 {
                shortMatch = top.0
            }
            for (term, weight) in contextWords where term != key {
                scores[term] = max(scores[term] ?? 0, 5 + 0.25 * model.score(term) + 0.64 * weight)
            }
            for (i, word) in leads(context).enumerated() where word != key && word.hasPrefix(key) {
                scores[word] = 33 - 0.3 * Double(i)
            }
            if key == "hel" || key == "hell" { scores["hello"] = 32 }
        }
        if settings.corrections {
            if let replacement = Self.fixes[key], model.contains(replacement) || replacement == "a lot" {
                scores[replacement] = 50
                result.automatic = present(replacement)
            } else if !model.contains(key) && key.count >= 4 && key.count <= 24 {
                let hasCompletion = !scores.isEmpty
                let nearby = corrections(for:key, previous:context.previous)
                if let top = nearby.first {
                    let gap = top.value - (nearby.dropFirst().first?.value ?? 0)
                    // Prefer finishing a valid prefix over rewriting an unfinished word.
                    let confident = !hasCompletion && key.count >= 5 && top.value >= 15.4 &&
                        gap >= 1.55 && model.score(top.key) >= 14.2 && !key.contains("'") &&
                        top.key.first == key.first
                    if confident { result.automatic = present(top.key) }
                    for (j, item) in nearby.prefix(5).enumerated() {
                        let score = j == 0 && confident ? 45 : item.value - (hasCompletion ? 7 : 0)
                        scores[item.key] = max(scores[item.key] ?? 0, score)
                    }
                }
            }
        }
        let ranked = scores.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        result.words = ranked.prefix(36).map { present($0.key) }
        // A literal first item is unselected. Completing an ambiguous short
        // prefix requires a matching phrase, a correction, or an explicit choice.
        if result.automatic == nil, let best = result.words.first {
            let isComplete = model.contains(key) && (key.count >= 4 || model.score(key) >= 16.4)
            let ambiguousPair = key.count == 2 && best.lowercased() != shortMatch &&
                !leads(context).contains(where: { $0.hasPrefix(key) })
            let keepLiteral = key.count == 1 || ambiguousPair || ["ok","uk","us","ur","id","ai","tv","lol","thx","btw","omg"].contains(key)
            if isComplete || keepLiteral || !best.lowercased().hasPrefix(key) {
                result.words.insert(verbatim, at:0)
            }
        }
        return result
    }

    /// Single-edit candidates, including adjacent transpositions and keyboard slips.
    private func corrections(for key: String, previous: String) -> [(key: String, value: Double)] {
        let bytes = Array(key.utf8)
        let right = Dictionary(uniqueKeysWithValues: model.following(previous, limit:96))
        var matches: [String: Double] = [:]
        func consider(_ edited: [UInt8], _ bonus: Double) {
            let word = String(decoding:edited,as:UTF8.self)
            guard model.contains(word) else { return }
            let score = model.score(word) + bonus + (right[word] == nil ? 0 : 2.0)
            matches[word] = max(matches[word] ?? 0, score)
        }
        for i in 0...bytes.count {
            var test = bytes
            if i < bytes.count {
                if i+1 < bytes.count && bytes[i] != bytes[i+1] {
                    test.swapAt(i,i+1)
                    consider(test, 1.65)
                    test = bytes
                }
                test.remove(at:i)
                consider(test, (i > 0 && bytes[i-1] == bytes[i]) ? 1.1 : -0.3)
                test = bytes
                for c: UInt8 in 97...122 where c != bytes[i] {
                    test[i] = c
                    consider(test, Self.neighbors[bytes[i]]?.contains(c) == true ? 0.9 : -0.7)
                }
                test = bytes
            }
            test.insert(97,at:i)
            for c: UInt8 in 97...122 {
                test[i] = c
                consider(test, i > 0 && bytes[i-1] == c ? 0.65 : 0)
            }
        }
        return matches.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
    }

    private static let neighbors: [UInt8:Set<UInt8>] = {
        var positions = [UInt8:(Double,Double)]()
        for (y,row) in ["qwertyuiop","asdfghjkl","zxcvbnm"].enumerated() {
            for (x,c) in row.utf8.enumerated() {
                positions[c] = (Double(x) + [0.0,0.25,0.75][y], Double(y))
            }
        }
        return positions.mapValues { a in
            Set(positions.compactMap { key,b in hypot(a.0-b.0,a.1-b.1) < 1.4 ? key : nil })
        }
    }()
}
