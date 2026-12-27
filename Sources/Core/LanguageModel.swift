import Foundation

/// Read-only on-device dictionary. Columns contain log counts scaled by 1000.
final class LanguageModel {
    let vocabulary: [String]
    private let ids: [String: Int]
    private let frequency: [UInt32]
    private let start: [UInt32]
    private let target: [UInt32]
    private let weight: [UInt32]
    var pairCount: Int { target.count }
    enum ModelError: Error { case invalidData }

    init(directory: URL) throws {
        let text = try String(contentsOf: directory.appendingPathComponent("vocabulary.txt"), encoding: .utf8)
        let terms = text.split(separator: "\n").map(String.init)
        let data = try Data(contentsOf: directory.appendingPathComponent("English.bin"), options: .mappedIfSafe)
        guard data.count >= 16, data.prefix(8).elementsEqual("LILT0001".utf8), data.count % 4 == 0
        else { throw ModelError.invalidData }
        let values = data.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
        let n = Int(values[2]), m = Int(values[3])
        guard n == terms.count, n > 0, values.count == 5 + 2*n + 2*m
        else { throw ModelError.invalidData }
        var cursor = 4
        func take(_ length: Int) -> [UInt32] {
            defer { cursor += length }
            return Array(values[cursor..<(cursor+length)])
        }
        let frequencies = take(n), offsets = take(n+1), targets = take(m), weights = take(m)
        guard offsets.first == 0, offsets.last == UInt32(m), zip(offsets, offsets.dropFirst()).allSatisfy({ $0 <= $1 }),
              targets.allSatisfy({ Int($0) < n }),
              zip(terms, terms.dropFirst()).allSatisfy({ $0 < $1 }) else { throw ModelError.invalidData }
        vocabulary = terms
        ids = Dictionary(uniqueKeysWithValues: terms.enumerated().map { ($1, $0) })
        frequency = frequencies
        start = offsets
        target = targets
        weight = weights
    }

    func contains(_ word: String) -> Bool { ids[word] != nil }

    func score(_ word: String) -> Double {
        guard let i = ids[word] else { return 0 }
        return Double(frequency[i]) / 1000
    }

    /// Binary search avoids scanning the vocabulary while typing.
    func matching(_ prefix: String, limit: Int) -> [String] {
        guard !prefix.isEmpty else { return [] }
        var lo = 0, hi = vocabulary.count
        while lo < hi {
            let mid = (lo+hi)/2
            if vocabulary[mid] < prefix { lo = mid+1 } else { hi = mid }
        }
        var matches = [Int]()
        while lo < vocabulary.count, vocabulary[lo].hasPrefix(prefix) {
            if vocabulary[lo] != prefix { matches.append(lo) }
            lo += 1
        }
        return matches.sorted { frequency[$0] > frequency[$1] }.prefix(limit).map { vocabulary[$0] }
    }

    func following(_ word: String, prefix: String = "", limit: Int = 30) -> [(String, Double)] {
        guard let i = ids[word] else { return [] }
        var matches = [(String, Double)]()
        for k in Int(start[i])..<Int(start[i+1]) {
            let term = vocabulary[Int(target[k])]
            guard prefix.isEmpty || term.hasPrefix(prefix) else { continue }
            matches.append((term, Double(weight[k])/1000))
            if matches.count == limit { break }
        }
        return matches
    }
}
