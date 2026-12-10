import Foundation

struct SourceSegment: Equatable {
    let text: String
    let url: URL?
}

enum WebSources {
    static func safeURL(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    // Render source labels without Markdown delimiters, and make bare web URLs clickable too.
    // Balance parentheses so URLs such as Wikipedia titles remain intact.
    static func segments(_ text: String) -> [SourceSegment] {
        let source = text as NSString
        let opener = try! NSRegularExpression(pattern: #"\[([^\[\]\n]+)\]\("#)
        var result: [SourceSegment] = []
        var consumed = 0
        for match in opener.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            guard match.range.location >= consumed else { continue }
            let start = NSMaxRange(match.range)
            var end = start, depth = 1
            while end < source.length {
                let char = source.character(at: end)
                if char == 10 || char == 13 || char == 32 || char == 9 { break }
                if char == 40 { depth += 1 }
                if char == 41 { depth -= 1 }
                if depth == 0 { break }
                end += 1
            }
            guard depth == 0, let url = safeURL(source.substring(with: NSRange(location: start, length: end - start))) else { continue }
            result += bareSegments(source.substring(with: NSRange(location: consumed, length: match.range.location - consumed)))
            result.append(SourceSegment(text: source.substring(with: match.range(at: 1)), url: url))
            consumed = end + 1
        }
        result += bareSegments(source.substring(from: consumed))
        return result
    }

    private static func bareSegments(_ text: String) -> [SourceSegment] {
        let source = text as NSString
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return [SourceSegment(text: text, url: nil)]
        }
        var result: [SourceSegment] = [], consumed = 0
        for match in detector.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            guard let value = match.url?.absoluteString, let url = safeURL(value) else { continue }
            if match.range.location > consumed {
                result.append(SourceSegment(text: source.substring(with: NSRange(location: consumed, length: match.range.location - consumed)), url: nil))
            }
            result.append(SourceSegment(text: source.substring(with: match.range), url: url))
            consumed = NSMaxRange(match.range)
        }
        if consumed < source.length { result.append(SourceSegment(text: source.substring(from: consumed), url: nil)) }
        return result
    }
}

enum SearchEvents {
    static func completedFileToolCount(_ data: Data) -> Int {
        var ids = Set<String>()
        for line in data.split(separator: 10) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  object["type"] as? String == "item.completed",
                  let item = object["item"] as? [String: Any],
                  item["type"] as? String == "mcp_tool_call", item["server"] as? String == "local_files",
                  item["status"] as? String == "completed",
                  (item["result"] as? [String: Any])?["isError"] as? Bool != true,
                  let id = item["id"] as? String else { continue }
            ids.insert(id)
        }
        return ids.count
    }
    static func completedSearchCount(_ data: Data) -> Int {
        var ids = Set<String>()
        for line in data.split(separator: 10) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  object["type"] as? String == "item.completed",
                  let item = object["item"] as? [String: Any],
                  ["web_search", "web_search_call"].contains(item["type"] as? String ?? ""),
                  !["failed", "error", "incomplete"].contains(item["status"] as? String ?? ""),
                  item["error"] == nil,
                  let id = item["id"] as? String else { continue }
            ids.insert(id)
        }
        return ids.count
    }
}
