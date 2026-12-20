import Foundation

struct GeneratorOptions {
    var length: Int = 4
    var charset: String = CharsetOption.lower.chars
    var prefix: String = ""
    var suffix: String = ""
    var limit: Int = 400_000
    var skip: Set<String> = []
}

enum UsernameGenerator {

    /// يولّد كل التوليفات الممكنة (بدون تكرار) مع تطبيق قواعد إنستقرام
    static func generate(_ opts: GeneratorOptions) -> [String] {
        let chars = Array(opts.charset)
        guard !chars.isEmpty, opts.length > 0 else { return [] }

        let head = opts.prefix.lowercased()
        let tail = opts.suffix.lowercased()
        let base = chars.count

        // كم توليفة ممكنة؟
        var totalCombos = 1
        for _ in 0..<opts.length {
            if totalCombos > opts.limit { break }
            totalCombos *= base
            if totalCombos > Int.max / max(base, 1) { totalCombos = Int.max }
        }

        var out: [String] = []
        out.reserveCapacity(min(opts.limit, 200_000))

        let useSkip = !opts.skip.isEmpty
        var indices = [Int](repeating: 0, count: opts.length)
        var exhausted = false

        while !exhausted {
            var body = ""
            body.reserveCapacity(opts.length)
            for i in indices { body.append(chars[i]) }
            let name = head + body + tail

            if isValid(name), !(useSkip && opts.skip.contains(name)) {
                out.append(name)
                if out.count >= opts.limit { break }
            }

            // زوّد العداد
            var pos = opts.length - 1
            var carry = true
            while pos >= 0 && carry {
                indices[pos] += 1
                if indices[pos] >= base {
                    indices[pos] = 0
                    pos -= 1
                } else {
                    carry = false
                }
            }
            if carry && pos < 0 { exhausted = true }
        }

        return out
    }

    /// قواعد إنستقرام الرسمية لليوزرنيم
    static func isValid(_ name: String) -> Bool {
        guard name.count >= 1, name.count <= 30 else { return false }
        if name.hasPrefix(".") || name.hasSuffix(".") { return false }
        if name.contains("..") { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789._")
        let lower = name.lowercased()
        if lower.unicodeScalars.contains(where: { !allowed.contains($0) }) { return false }
        return true
    }

    /// التوليد + التقسيم لدفعات (عشان ما نستهلك الذاكرة كلها مرة وحدة)
    static func batches(_ opts: GeneratorOptions, batchSize: Int = 5_000) -> [[String]] {
        let all = generate(opts)
        guard all.count > batchSize else { return all.isEmpty ? [] : [all] }
        var result: [[String]] = []
        var i = 0
        while i < all.count {
            let end = min(i + batchSize, all.count)
            result.append(Array(all[i..<end]))
            i = end
        }
        return result
    }
}
