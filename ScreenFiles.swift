import Foundation

@main enum ScreenFiles {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { exit(2) }
        let service = try FileToolService(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        func emit(_ message: [String: Any]) {
            guard let data = try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys]) else { return }
            FileHandle.standardOutput.write(data + Data([10]))
        }
        while let line = readLine() {
            guard line.utf8.count <= 1024 * 1024,
                  let data = line.data(using: .utf8),
                  let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let method = message["method"] as? String else { continue }
            guard let id = message["id"] else { continue }
            let params = message["params"] as? [String: Any] ?? [:]
            var result: [String: Any]
            switch method {
            case "initialize":
                result = ["protocolVersion": "2025-06-18", "capabilities": ["tools": ["listChanged": false]], "serverInfo": ["name": "screen-chat-files", "version": "1.0.0"]]
            case "ping": result = [:]
            case "tools/list": result = ["tools": FileToolService.tools]
            case "resources/list": result = ["resources": []]
            case "prompts/list": result = ["prompts": []]
            case "tools/call":
                do {
                    let value = try service.call(params["name"] as? String ?? "", args: params["arguments"] as? [String: Any] ?? [:])
                    let encoded = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
                    result = ["content": [["type": "text", "text": String(decoding: encoded, as: UTF8.self)]], "isError": false]
                } catch {
                    result = ["content": [["type": "text", "text": error.localizedDescription]], "isError": true]
                }
            default:
                emit(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found"]]); continue
            }
            emit(["jsonrpc": "2.0", "id": id, "result": result])
        }
    }
}
