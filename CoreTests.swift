import Foundation

@main enum CoreTests {
    static func main() throws {
        let sourceText = "Grüße 🐉: [Quelle](https://example.com/a_(b)) und [Zwei](https://example.org/)\nhttps://example.net/info"
        let segments = WebSources.segments(sourceText)
        assert(segments.filter { $0.url != nil }.count == 3)
        assert(segments.first(where: { $0.text == "Quelle" })?.url?.absoluteString == "https://example.com/a_(b)")
        assert(segments.map(\.text).joined() == "Grüße 🐉: Quelle und Zwei\nhttps://example.net/info")
        for unsafe in ["javascript:alert(1)", "file:///etc/passwd", "mailto:person@example.com", "https://user:password@example.com/", "https:///", ""] {
            assert(WebSources.safeURL(unsafe) == nil)
        }
        assert(WebSources.segments("[Unsicher](javascript:alert(1))").allSatisfy { $0.url == nil })
        assert(WebSources.segments("[Unfertig](https://example.com").map(\.text).joined() == "[Unfertig](https://example.com")
        let events = """
        {"type":"item.started","item":{"id":"a","type":"web_search"}}
        {"type":"item.completed","item":{"id":"a","type":"web_search"}}
        {"type":"item.completed","item":{"id":"a","type":"web_search"}}
        {"type":"item.completed","item":{"id":"b","type":"web_search_call"}}
        {"type":"item.completed","item":{"id":"c","type":"agent_message"}}
        {"type":"item.completed","item":{"id":"d","type":"web_search","status":"failed"}}
        malformed JSON
        """
        assert(SearchEvents.completedSearchCount(Data(events.utf8)) == 2)
        assert(SearchEvents.completedSearchCount(Data()) == 0)
        assert(CapturePolicy.selectDisplay(preferred: 2, available: [1, 2], fallback: 1) == 2)
        assert(CapturePolicy.selectDisplay(preferred: 9, available: [1, 2], fallback: 1) == 1)
        assert(CapturePolicy.selectDisplay(preferred: nil, available: [2], fallback: 1) == 2)
        assert(CapturePolicy.selectDisplay(preferred: nil, available: [], fallback: 1) == nil)
        let wide = CapturePolicy.outputSize(width: 5120, height: 2880)
        assert(wide.width == 2560 && wide.height == 1440)
        let tall = CapturePolicy.outputSize(width: 1440, height: 2560)
        assert(tall.width == 1440 && tall.height == 2560)
        let small = CapturePolicy.outputSize(width: 1280, height: 720)
        assert(small.width == 1280 && small.height == 720)
        let invalid = CapturePolicy.outputSize(width: 0, height: 0)
        assert(invalid.width == 1 && invalid.height == 1)
        let turns = (0..<12).map { ChatTurn(question: "Frage \($0)", answer: "Antwort \($0)") }
        let prompt = try ChatCore.prompt(turns: turns, question: "Grüße\n\"Test\" 🐉")
        let jsonLine = prompt.components(separatedBy: "\n").last!
        let json = try JSONSerialization.jsonObject(with: Data(jsonLine.utf8)) as! [String: Any]
        assert((json["previous_turns"] as! [[String: String]]).count == 8)
        assert((json["previous_turns"] as! [[String: String]]).first!["user"] == "Frage 4")
        assert(json["user_message"] as! String == "Grüße\n\"Test\" 🐉")
        for invalid in ["   ", String(repeating: "a", count: 4001)] {
            do { _ = try ChatCore.prompt(turns: [], question: invalid); fatalError("Expected validation failure") }
            catch { }
        }
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("screen-chat-tests-" + UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let stub = folder.appendingPathComponent("fake-codex")
        let script = """
        #!/bin/zsh
        set -eu
        [[ -z "${OPENAI_API_KEY:-}" && -z "${CODEX_API_KEY:-}" ]] || exit 8
        output=''
        image=''
        while (( $# )); do
          if [[ "$1" == '--output-last-message' ]]; then
            shift
            output="$1"
          elif [[ "$1" == '--image' ]]; then
            shift
            image="$1"
          fi
          shift
        done
        [[ -z "$image" || -f "$image" ]] || exit 9
        cat >/dev/null
        print -rn 'Hallo 🐉' > "$output"
        print -r -- '{"type":"item.completed","item":{"id":"search-test","type":"web_search"}}'
        """
        try script.write(to: stub, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stub.path)
        let before = Set(try fm.contentsOfDirectory(atPath: fm.temporaryDirectory.path).filter { $0.hasPrefix("screen-chat-") })
        let request = CodexRequest()
        let answer = try request.run(prompt: prompt, timeout: 5, executable: stub.path)
        assert(answer == "Hallo 🐉")
        assert(request.searchCount == 1)
        let imageAnswer = try CodexRequest().run(prompt: prompt, imageData: Data([1, 2, 3]), timeout: 5, executable: stub.path)
        assert(imageAnswer == "Hallo 🐉")
        let after = Set(try fm.contentsOfDirectory(atPath: fm.temporaryDirectory.path).filter { $0.hasPrefix("screen-chat-") })
        assert(before == after, "Temporary request directory leaked")
        let cancelled = CodexRequest()
        cancelled.cancel()
        do { _ = try cancelled.run(prompt: "test", executable: stub.path); fatalError("Expected cancel") }
        catch OverlayError.cancelled { }
        try "#!/bin/zsh\nsleep 10\n".write(to: stub, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stub.path)
        do { _ = try CodexRequest().run(prompt: "test", timeout: 0.1, executable: stub.path); fatalError("Expected timeout") }
        catch OverlayError.timeout { }
        assert(ChatCore.friendlyError("usage limit exceeded").contains("Nutzungslimit"))
        assert(ChatCore.friendlyError("authentication failed").contains("Anmeldung"))
        assert(ChatCore.friendlyError("network connection error").contains("Verbindung"))
        let args = ChatCore.arguments(workspace: folder, output: folder.appendingPathComponent("reply"))
        for value in ["--no-daemon", "--ephemeral", "--ignore-user-config", "read-only", "forced_login_method=\"chatgpt\"", "shell_tool"] {
            assert(args.contains(value))
        }
        assert(args.contains("web_search=\"live\"") && args.contains("--json"))
        assert(!args.contains("web_search=\"disabled\""))
        let hostIndex = args.firstIndex(of: "code_mode_host")!
        assert(args[hostIndex - 1] == "--enable", "The tool host is required for native web search")
        assert(args.contains("mcp_servers={}"))
        let access = FileAccess(root: URL(fileURLWithPath: "/tmp/Test \"ü\" folder"), helper: URL(fileURLWithPath: "/tmp/ScreenFiles"))
        let fileArgs = ChatCore.arguments(workspace: folder, output: folder.appendingPathComponent("reply"), fileAccess: access)
        let config = fileArgs.first(where: { $0.hasPrefix("mcp_servers=") })!
        assert(config.contains("local_files") && config.contains("read_file") && config.contains("\\\"ü\\\""))
        assert(!config.contains("\\/"))
        let filePrompt = try ChatCore.prompt(turns: [], question: "Lies den Bericht", fileRoot: access.root)
        assert(filePrompt.contains("shared_directory") && filePrompt.contains("read_file"))
        let fileEvent = Data(#"{"type":"item.completed","item":{"id":"f1","type":"mcp_tool_call","server":"local_files","status":"completed","result":{"isError":false}}}"#.utf8)
        assert(SearchEvents.completedFileToolCount(fileEvent) == 1)
        print("PASS: web source rendering/URLs, completed search events, display policy, context, Unicode/JSON, input validation, subprocess, cleanup, cancel, timeout, errors, ChatGPT-only auth, live search")
    }
}
