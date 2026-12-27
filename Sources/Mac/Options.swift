import Foundation

enum Option: Int, CaseIterable {
    case predictions, capitalize, corrections, doubleSpacePeriod, numbersSelect
    var property: WritableKeyPath<Preferences,Bool> {
        switch self {
        case .predictions: return \.predictions
        case .capitalize: return \.capitalize
        case .corrections: return \.corrections
        case .doubleSpacePeriod: return \.doubleSpacePeriod
        case .numbersSelect: return \.numbersSelect
        }
    }
    var title:String {
        let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
        let labels = chinese ?
            ["单词补全","自动大写","智能纠错","双空格句号","数字键选词"] :
            ["Completions","Auto-capitalization","Smart correction","Double-space period","Number keys"]
        return labels[rawValue]
    }
    var storageKey: String { "lilt." + String(describing:self) }
    static func load() -> Preferences {
        var result = Preferences()
        for option in allCases {
            if let flag = UserDefaults.standard.object(forKey: option.storageKey) as? Bool {
                result[keyPath:option.property] = flag
            }
        }
        return result
    }
}
