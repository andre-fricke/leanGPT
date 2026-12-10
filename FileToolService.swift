import Foundation
import PDFKit
import Darwin

enum FileToolError: LocalizedError {
    case denied(String)
    var errorDescription: String? { if case .denied(let text) = self { return text }; return nil }
}

final class FileToolService {
    let root: URL
    let fm = FileManager.default
    init(root: URL) throws {
        self.root = root.standardizedFileURL.resolvingSymlinksInPath()
        var directory: ObjCBool = false
        guard fm.fileExists(atPath: self.root.path, isDirectory: &directory), directory.boolValue else {
            throw FileToolError.denied("Der freigegebene Ordner ist nicht verfügbar.")
        }
    }
    func checked(_ path: String) throws -> URL {
        let candidate = (path.hasPrefix("/") ? URL(fileURLWithPath: path) : root.appendingPathComponent(path))
            .standardizedFileURL.resolvingSymlinksInPath()
        guard candidate.path == root.path || candidate.path.hasPrefix(root.path == "/" ? "/" : root.path + "/") else {
            throw FileToolError.denied("Dieser Pfad liegt außerhalb des freigegebenen Ordners.")
        }
        return candidate
    }
    func relative(_ url: URL) -> String {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        if path == root.path { return "." }
        return String(path.dropFirst(root.path == "/" ? 1 : root.path.count + 1))
    }
    func integer(_ args: [String: Any], _ key: String, _ fallback: Int, _ bounds: ClosedRange<Int>) -> Int {
        min(bounds.upperBound, max(bounds.lowerBound, (args[key] as? NSNumber)?.intValue ?? fallback))
    }
    // Validate the opened descriptor too: never read special files or a symlink-swapped target.
    func bytes(_ url: URL, max: Int) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw FileToolError.denied("Datei nicht lesbar oder nicht mehr verfügbar.") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            throw FileToolError.denied("Nur normale Dateien können gelesen werden.")
        }
        var actual = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(fd, F_GETPATH, &actual) != -1 else { throw FileToolError.denied("Dateipfad nicht überprüfbar.") }
        _ = try checked(String(cString: actual))
        guard info.st_size <= max else { throw FileToolError.denied("Datei ist für dieses Werkzeug zu groß.") }
        let data = try handle.read(upToCount: max + 1) ?? Data()
        guard data.count <= max else { throw FileToolError.denied("Datei ist für dieses Werkzeug zu groß.") }
        return data
    }
    func call(_ name: String, args: [String: Any]) throws -> [String: Any] {
        let path = args["path"] as? String ?? "."
        let url = try checked(path)
        switch name {
        case "list_files":
            let offset = integer(args, "offset", 0, 0...100000)
            let limit = integer(args, "limit", 100, 1...200)
            let all = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            var entries: [[String: Any]] = []
            for entry in all.dropFirst(offset).prefix(limit) {
                guard let resolved = try? checked(entry.path) else { continue }
                let values = try? resolved.resourceValues(forKeys: [.isDirectoryKey])
                entries.append(["path": relative(entry), "kind": values?.isDirectory == true ? "directory" : "file"])
            }
            return ["path": relative(url), "entries": entries, "next_offset": offset + limit < all.count ? offset + limit : NSNull()]
        case "read_file":
            let pdf = url.pathExtension.lowercased() == "pdf"
            let data = try bytes(url, max: pdf ? 10 * 1024 * 1024 : 1024 * 1024)
            var text: String
            var metadata: [String: Any] = ["path": relative(url)]
            if pdf {
                guard let document = PDFDocument(data: data), !document.isLocked else {
                    throw FileToolError.denied("PDF ist ungültig oder passwortgeschützt.")
                }
                let page = integer(args, "page", 1, 1...100000)
                guard page <= document.pageCount else { throw FileToolError.denied("PDF-Seite existiert nicht.") }
                let last = min(document.pageCount, page + 19)
                text = (page...last).map { "Seite \($0):\n" + (document.page(at: $0 - 1)?.string ?? "") }.joined(separator: "\n\n")
                metadata["total_pages"] = document.pageCount
                metadata["next_page"] = last < document.pageCount ? last + 1 : NSNull()
                metadata["note"] = "Extrahierter PDF-Text; gescannte Bildseiten ohne Textebene werden nicht per OCR gelesen."
            } else {
                guard !data.contains(0), let decoded = String(data: data, encoding: .utf8) else {
                    throw FileToolError.denied("Unterstützt werden UTF-8-Textdateien und PDFs mit Textebene; dieses Dateiformat ist nicht lesbar.")
                }
                text = decoded
            }
            let offset = integer(args, "offset", 0, 0...Int.max)
            let limit = integer(args, "limit", 12000, 1...24000)
            let count = text.count
            let start = text.index(text.startIndex, offsetBy: min(offset, count))
            let end = text.index(start, offsetBy: min(limit, count - min(offset, count)))
            metadata["text"] = String(text[start..<end])
            metadata["next_offset"] = offset + limit < count ? offset + limit : NSNull()
            metadata["total_characters"] = count
            return metadata
        case "search_files":
            guard let query = args["query"] as? String, !query.isEmpty, query.count <= 200 else {
                throw FileToolError.denied("Suchbegriff muss 1 bis 200 Zeichen lang sein.")
            }
            let mode = args["mode"] as? String ?? "name"
            guard ["name", "content"].contains(mode) else { throw FileToolError.denied("Suchmodus muss name oder content sein.") }
            let limit = integer(args, "limit", 30, 1...100)
            guard let iterator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
                throw FileToolError.denied("Ordner nicht lesbar.")
            }
            var matches: [[String: Any]] = [], inspected = 0, scannedBytes = 0, limited = false
            for case let entry as URL in iterator {
                inspected += 1
                if inspected > 1000 || scannedBytes > 4 * 1024 * 1024 { limited = true; break }
                guard let resolved = try? checked(entry.path) else { iterator.skipDescendants(); continue }
                let values = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
                if mode == "name" {
                    if entry.lastPathComponent.localizedCaseInsensitiveContains(query) { matches.append(["path": relative(entry)]) }
                } else if values?.isRegularFile == true, resolved.pathExtension.lowercased() != "pdf",
                          let data = try? bytes(resolved, max: 1024 * 1024) {
                    scannedBytes += data.count
                    if !data.contains(0), let text = String(data: data, encoding: .utf8),
                       let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
                        let start = text.index(range.lowerBound, offsetBy: -80, limitedBy: text.startIndex) ?? text.startIndex
                        let end = text.index(range.upperBound, offsetBy: 120, limitedBy: text.endIndex) ?? text.endIndex
                        matches.append(["path": relative(entry), "snippet": String(text[start..<end])])
                    }
                }
                if matches.count >= limit { limited = true; break }
            }
            return ["matches": matches, "limited": limited, "inspected": inspected]
        default: throw FileToolError.denied("Unbekanntes Dateiverfahren.")
        }
    }
    static var tools: [[String: Any]] {
        let path: [String: Any] = ["type": "string", "description": "Relativer Pfad im freigegebenen Ordner; '.' für dessen Wurzel."]
        let number: [String: Any] = ["type": "integer", "minimum": 0]
        func tool(_ name: String, _ description: String, _ properties: [String: Any], _ required: [String]) -> [String: Any] {
            ["name": name, "description": description, "inputSchema": ["type": "object", "properties": properties, "required": required, "additionalProperties": false], "annotations": ["readOnlyHint": true, "destructiveHint": false, "openWorldHint": false]]
        }
        return [
            tool("list_files", "List files/directories in the user-approved folder only. Paginate with offset. Hidden entries are omitted.", ["path": path, "offset": number, "limit": number], []),
            tool("read_file", "Read UTF-8 text (up to 1 MiB) or PDF text (file up to 10 MiB). Text is paginated by Unicode character offset/limit. PDFs also support 1-based page, at most 20 pages per call. Follow next_offset/next_page when needed. No OCR, no writes.", ["path": path, "offset": number, "limit": number, "page": number], ["path"]),
            tool("search_files", "Search the approved folder recursively by name or UTF-8 text content. PDF content is not searched; find its name and use read_file. At most 1000 entries and 4 MiB scanned. No writes.", ["path": path, "query": ["type": "string"], "mode": ["type": "string", "enum": ["name", "content"]], "limit": number], ["query"])
        ]
    }
}
