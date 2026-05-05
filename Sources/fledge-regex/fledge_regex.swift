import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Color support

let isTTY = isatty(STDOUT_FILENO) != 0
let noColor = ProcessInfo.processInfo.environment["NO_COLOR"] != nil
let colorEnabled = isTTY && !noColor

func red(_ s: String) -> String { colorEnabled ? "\u{1b}[1;31m\(s)\u{1b}[0m" : s }
func green(_ s: String) -> String { colorEnabled ? "\u{1b}[32m\(s)\u{1b}[0m" : s }
func yellow(_ s: String) -> String { colorEnabled ? "\u{1b}[33m\(s)\u{1b}[0m" : s }
func cyan(_ s: String) -> String { colorEnabled ? "\u{1b}[36m\(s)\u{1b}[0m" : s }
func bold(_ s: String) -> String { colorEnabled ? "\u{1b}[1m\(s)\u{1b}[0m" : s }
func dim(_ s: String) -> String { colorEnabled ? "\u{1b}[2m\(s)\u{1b}[0m" : s }

// MARK: - Errors

enum RegexToolError: Error, CustomStringConvertible {
    case invalidPattern(String, String)
    case fileNotFound(String)
    case missingArgument(String)
    case unknownCommand(String)
    case unknownFlag(String)

    var description: String {
        switch self {
        case .invalidPattern(let p, let msg): return "Invalid regex pattern '\(p)': \(msg)"
        case .fileNotFound(let path): return "File not found: \(path)"
        case .missingArgument(let what): return "Missing argument: \(what)"
        case .unknownCommand(let cmd): return "Unknown command: \(cmd). Use --help for usage."
        case .unknownFlag(let flag): return "Unknown flag: \(flag). Use --help for usage."
        }
    }
}

// MARK: - Argument parsing helpers

struct ParsedArgs {
    var command: String = ""
    var positional: [String] = []
    var flags: Set<String> = []

    func hasFlag(_ names: String...) -> Bool {
        for name in names {
            if flags.contains(name) { return true }
        }
        return false
    }
}

func parseArgs(_ args: [String]) -> ParsedArgs {
    var parsed = ParsedArgs()
    var positional = [String]()
    var i = 0

    while i < args.count {
        let arg = args[i]
        if arg.hasPrefix("-") {
            parsed.flags.insert(arg)
        } else {
            positional.append(arg)
        }
        i += 1
    }

    if let first = positional.first {
        parsed.command = first
        parsed.positional = Array(positional.dropFirst())
    }

    return parsed
}

// MARK: - Regex helpers

func makeRegex(_ pattern: String, caseInsensitive: Bool = false) throws -> NSRegularExpression {
    var opts: NSRegularExpression.Options = []
    if caseInsensitive {
        opts.insert(.caseInsensitive)
    }
    do {
        return try NSRegularExpression(pattern: pattern, options: opts)
    } catch {
        throw RegexToolError.invalidPattern(pattern, error.localizedDescription)
    }
}

// MARK: - test command

func cmdTest(_ args: ParsedArgs) throws -> Int32 {
    guard args.positional.count >= 1 else {
        throw RegexToolError.missingArgument("<pattern>")
    }
    guard args.positional.count >= 2 else {
        throw RegexToolError.missingArgument("<input>")
    }

    let pattern = args.positional[0]
    let input = args.positional[1]
    let global = args.hasFlag("-g", "--global")
    let ci = args.hasFlag("-i", "--case-insensitive")

    let regex = try makeRegex(pattern, caseInsensitive: ci)
    let range = NSRange(input.startIndex..., in: input)

    let results: [NSTextCheckingResult]
    if global {
        results = regex.matches(in: input, range: range)
    } else {
        if let m = regex.firstMatch(in: input, range: range) {
            results = [m]
        } else {
            results = []
        }
    }

    if results.isEmpty {
        print(red("No match"))
        return 1
    }

    print(green("Match found!"))
    print("")

    // Show input with highlighted matches
    var highlighted = ""
    var lastEnd = input.startIndex
    for result in results {
        guard let matchRange = Range(result.range, in: input) else { continue }
        highlighted += String(input[lastEnd..<matchRange.lowerBound])
        highlighted += red(String(input[matchRange]))
        lastEnd = matchRange.upperBound
    }
    highlighted += String(input[lastEnd...])
    print("Input:   \(highlighted)")
    print("")

    for (i, result) in results.enumerated() {
        if results.count > 1 {
            print(bold("Match \(i + 1):"))
        }
        guard let matchRange = Range(result.range, in: input) else { continue }
        let matchStr = String(input[matchRange])
        print("  Full match: \(red(matchStr))  \(dim("(offset \(result.range.location)..\(result.range.location + result.range.length))"))")

        // Show capture groups
        if result.numberOfRanges > 1 {
            for g in 1..<result.numberOfRanges {
                let groupRange = result.range(at: g)
                if groupRange.location != NSNotFound, let r = Range(groupRange, in: input) {
                    let groupStr = String(input[r])
                    print("  Group \(g):      \(cyan(groupStr))  \(dim("(offset \(groupRange.location)..\(groupRange.location + groupRange.length))"))")
                } else {
                    print("  Group \(g):      \(dim("(not captured)"))")
                }
            }
        }
    }

    return 0
}

// MARK: - match command

func cmdMatch(_ args: ParsedArgs) throws -> Int32 {
    guard args.positional.count >= 1 else {
        throw RegexToolError.missingArgument("<pattern>")
    }

    let pattern = args.positional[0]
    let filePath = args.positional.count >= 2 ? args.positional[1] : nil
    let countOnly = args.hasFlag("--count")
    let invert = args.hasFlag("-v", "--invert")
    let jsonOutput = args.hasFlag("--json")
    let ci = args.hasFlag("-i", "--case-insensitive")

    let regex = try makeRegex(pattern, caseInsensitive: ci)

    let lines: [String]
    if let path = filePath {
        guard FileManager.default.fileExists(atPath: path) else {
            throw RegexToolError.fileNotFound(path)
        }
        let content = try String(contentsOfFile: path, encoding: .utf8)
        lines = content.components(separatedBy: "\n")
    } else {
        // Read from stdin
        var stdinLines: [String] = []
        while let line = readLine(strippingNewline: true) {
            stdinLines.append(line)
        }
        lines = stdinLines
    }

    var matchCount = 0
    var jsonResults: [[String: Any]] = []

    for (lineNum, line) in lines.enumerated() {
        let range = NSRange(line.startIndex..., in: line)
        let hasMatch = regex.firstMatch(in: line, range: range) != nil
        let shouldPrint = invert ? !hasMatch : hasMatch

        if shouldPrint {
            matchCount += 1

            if jsonOutput {
                var entry: [String: Any] = [
                    "line_number": lineNum + 1,
                    "text": line
                ]
                if !invert {
                    let matches = regex.matches(in: line, range: range)
                    var matchList: [[String: Any]] = []
                    for m in matches {
                        if let r = Range(m.range, in: line) {
                            matchList.append([
                                "match": String(line[r]),
                                "offset": m.range.location,
                                "length": m.range.length
                            ])
                        }
                    }
                    entry["matches"] = matchList
                }
                jsonResults.append(entry)
            } else if !countOnly {
                let lineLabel = yellow("\(lineNum + 1):")
                if invert || !colorEnabled {
                    print("\(lineLabel) \(line)")
                } else {
                    // Highlight matches
                    let matches = regex.matches(in: line, range: range)
                    var highlighted = ""
                    var lastEnd = line.startIndex
                    for m in matches {
                        guard let matchRange = Range(m.range, in: line) else { continue }
                        highlighted += String(line[lastEnd..<matchRange.lowerBound])
                        highlighted += red(String(line[matchRange]))
                        lastEnd = matchRange.upperBound
                    }
                    highlighted += String(line[lastEnd...])
                    print("\(lineLabel) \(highlighted)")
                }
            }
        }
    }

    if jsonOutput {
        // Simple JSON serialization
        let jsonDict: [String: Any] = [
            "pattern": pattern,
            "match_count": matchCount,
            "results": jsonResults
        ]
        if let data = try? JSONSerialization.data(withJSONObject: jsonDict, options: [.prettyPrinted, .sortedKeys]),
           let str = String(data: data, encoding: .utf8) {
            print(str)
        }
    } else if countOnly {
        print("\(matchCount)")
    }

    return matchCount > 0 ? 0 : 1
}

// MARK: - replace command

func cmdReplace(_ args: ParsedArgs) throws -> Int32 {
    guard args.positional.count >= 1 else {
        throw RegexToolError.missingArgument("<pattern>")
    }
    guard args.positional.count >= 2 else {
        throw RegexToolError.missingArgument("<replacement>")
    }

    let pattern = args.positional[0]
    let replacement = args.positional[1]
    let filePath = args.positional.count >= 3 ? args.positional[2] : nil
    let global = args.hasFlag("-g", "--global")
    let inPlace = args.hasFlag("--in-place")
    let ci = args.hasFlag("-i", "--case-insensitive")

    let regex = try makeRegex(pattern, caseInsensitive: ci)

    let content: String
    if let path = filePath {
        guard FileManager.default.fileExists(atPath: path) else {
            throw RegexToolError.fileNotFound(path)
        }
        content = try String(contentsOfFile: path, encoding: .utf8)
    } else {
        var stdinContent = ""
        while let line = readLine(strippingNewline: false) {
            stdinContent += line
        }
        content = stdinContent
    }

    // NSRegularExpression already uses $n syntax for capture group references
    let lines = content.components(separatedBy: "\n")
    var result: [String] = []

    for line in lines {
        let range = NSRange(line.startIndex..., in: line)
        let replaced: String
        if global {
            replaced = regex.stringByReplacingMatches(in: line, range: range, withTemplate: replacement)
        } else {
            // Replace only first match
            if let match = regex.firstMatch(in: line, range: range) {
                let mutableLine = NSMutableString(string: line)
                regex.replaceMatches(in: mutableLine, range: match.range, withTemplate: replacement)
                replaced = mutableLine as String
            } else {
                replaced = line
            }
        }
        result.append(replaced)
    }

    let output = result.joined(separator: "\n")

    if inPlace, let path = filePath {
        try output.write(toFile: path, atomically: true, encoding: .utf8)
    } else {
        print(output, terminator: "")
    }

    return 0
}

// MARK: - explain command

struct ExplainToken {
    let raw: String
    let description: String
}

func explainPattern(_ pattern: String) -> [ExplainToken] {
    var tokens: [ExplainToken] = []
    let chars = Array(pattern)
    var i = 0

    while i < chars.count {
        let c = chars[i]

        switch c {
        case "\\":
            // Escape sequence
            if i + 1 < chars.count {
                let next = chars[i + 1]
                let raw = String(chars[i...i+1])
                let desc: String
                switch next {
                case "d": desc = "digit [0-9]"
                case "D": desc = "non-digit"
                case "w": desc = "word character [a-zA-Z0-9_]"
                case "W": desc = "non-word character"
                case "s": desc = "whitespace"
                case "S": desc = "non-whitespace"
                case "b": desc = "word boundary"
                case "B": desc = "non-word boundary"
                case "n": desc = "newline"
                case "t": desc = "tab"
                case "r": desc = "carriage return"
                case "\\": desc = "literal backslash"
                case ".": desc = "literal dot"
                case "*": desc = "literal asterisk"
                case "+": desc = "literal plus"
                case "?": desc = "literal question mark"
                case "(": desc = "literal open paren"
                case ")": desc = "literal close paren"
                case "[": desc = "literal open bracket"
                case "]": desc = "literal close bracket"
                case "{": desc = "literal open brace"
                case "}": desc = "literal close brace"
                case "|": desc = "literal pipe"
                case "^": desc = "literal caret"
                case "$": desc = "literal dollar"
                default: desc = "literal '\(next)'"
                }
                tokens.append(ExplainToken(raw: raw, description: desc))
                i += 2
            } else {
                tokens.append(ExplainToken(raw: "\\", description: "trailing backslash"))
                i += 1
            }

        case "^":
            tokens.append(ExplainToken(raw: "^", description: "start of string"))
            i += 1

        case "$":
            tokens.append(ExplainToken(raw: "$", description: "end of string"))
            i += 1

        case ".":
            tokens.append(ExplainToken(raw: ".", description: "any character"))
            i += 1

        case "*":
            if i + 1 < chars.count && chars[i + 1] == "?" {
                tokens.append(ExplainToken(raw: "*?", description: "zero or more (lazy)"))
                i += 2
            } else {
                tokens.append(ExplainToken(raw: "*", description: "zero or more"))
                i += 1
            }

        case "+":
            if i + 1 < chars.count && chars[i + 1] == "?" {
                tokens.append(ExplainToken(raw: "+?", description: "one or more (lazy)"))
                i += 2
            } else {
                tokens.append(ExplainToken(raw: "+", description: "one or more"))
                i += 1
            }

        case "?":
            if i + 1 < chars.count && chars[i + 1] == "?" {
                tokens.append(ExplainToken(raw: "??", description: "zero or one (lazy)"))
                i += 2
            } else {
                tokens.append(ExplainToken(raw: "?", description: "zero or one (optional)"))
                i += 1
            }

        case "|":
            tokens.append(ExplainToken(raw: "|", description: "or"))
            i += 1

        case "[":
            // Character class - collect until ]
            var classStr = "["
            var j = i + 1
            let negated = j < chars.count && chars[j] == "^"
            if negated { classStr += "^"; j += 1 }
            // Handle ] as first char in class
            if j < chars.count && chars[j] == "]" {
                classStr += "]"; j += 1
            }
            while j < chars.count && chars[j] != "]" {
                classStr += String(chars[j])
                if chars[j] == "\\" && j + 1 < chars.count {
                    j += 1
                    classStr += String(chars[j])
                }
                j += 1
            }
            if j < chars.count {
                classStr += "]"
                j += 1
            }
            let inner = String(classStr.dropFirst().dropLast())
            let prefix = negated ? "negated character class" : "character class"
            let displayInner = negated ? String(inner.dropFirst()) : inner
            tokens.append(ExplainToken(raw: classStr, description: "\(prefix): \(displayInner)"))
            i = j

        case "(":
            // Groups
            if i + 1 < chars.count && chars[i + 1] == "?" {
                if i + 2 < chars.count {
                    let c3 = chars[i + 2]
                    if c3 == ":" {
                        tokens.append(ExplainToken(raw: "(?:", description: "non-capturing group"))
                        i += 3
                    } else if c3 == "=" {
                        tokens.append(ExplainToken(raw: "(?=", description: "positive lookahead"))
                        i += 3
                    } else if c3 == "!" {
                        tokens.append(ExplainToken(raw: "(?!", description: "negative lookahead"))
                        i += 3
                    } else if c3 == "<" && i + 3 < chars.count {
                        let c4 = chars[i + 3]
                        if c4 == "=" {
                            tokens.append(ExplainToken(raw: "(?<=", description: "positive lookbehind"))
                            i += 4
                        } else if c4 == "!" {
                            tokens.append(ExplainToken(raw: "(?<!", description: "negative lookbehind"))
                            i += 4
                        } else {
                            tokens.append(ExplainToken(raw: "(", description: "capture group"))
                            i += 1
                        }
                    } else {
                        tokens.append(ExplainToken(raw: "(", description: "capture group"))
                        i += 1
                    }
                } else {
                    tokens.append(ExplainToken(raw: "(", description: "capture group"))
                    i += 1
                }
            } else {
                tokens.append(ExplainToken(raw: "(", description: "capture group"))
                i += 1
            }

        case ")":
            tokens.append(ExplainToken(raw: ")", description: "end group"))
            i += 1

        case "{":
            // Quantifier {n}, {n,}, {n,m}
            var quantStr = "{"
            var j = i + 1
            while j < chars.count && chars[j] != "}" {
                quantStr += String(chars[j])
                j += 1
            }
            if j < chars.count {
                quantStr += "}"
                j += 1
            }
            let inner = String(quantStr.dropFirst().dropLast())
            let parts = inner.split(separator: ",", omittingEmptySubsequences: false)
            let desc: String
            if parts.count == 1 {
                desc = "exactly \(parts[0])"
            } else if parts.count == 2 && parts[1].isEmpty {
                desc = "\(parts[0]) or more"
            } else if parts.count == 2 {
                desc = "between \(parts[0]) and \(parts[1])"
            } else {
                desc = "quantifier \(quantStr)"
            }
            // Check for lazy variant
            if j < chars.count && chars[j] == "?" {
                tokens.append(ExplainToken(raw: quantStr + "?", description: "\(desc) (lazy)"))
                j += 1
            } else {
                tokens.append(ExplainToken(raw: quantStr, description: desc))
            }
            i = j

        default:
            tokens.append(ExplainToken(raw: String(c), description: "literal '\(c)'"))
            i += 1
        }
    }

    return tokens
}

func cmdExplain(_ args: ParsedArgs) throws -> Int32 {
    guard args.positional.count >= 1 else {
        throw RegexToolError.missingArgument("<pattern>")
    }

    let pattern = args.positional[0]

    // Validate the pattern
    _ = try makeRegex(pattern)

    let tokens = explainPattern(pattern)

    print(bold("Pattern: ") + cyan(pattern))
    print("")

    // Find max raw width for alignment
    let maxWidth = tokens.map { $0.raw.count }.max() ?? 0

    for token in tokens {
        let padded = token.raw.padding(toLength: max(maxWidth, 8), withPad: " ", startingAt: 0)
        print("  \(cyan(padded))  \(token.description)")
    }

    return 0
}

// MARK: - escape command

func cmdEscape(_ args: ParsedArgs) throws -> Int32 {
    guard args.positional.count >= 1 else {
        throw RegexToolError.missingArgument("<text>")
    }

    let text = args.positional[0]
    let specialChars: [Character] = ["\\", ".", "^", "$", "*", "+", "?", "(", ")", "[", "]", "{", "}", "|"]
    var escaped = ""

    for c in text {
        if specialChars.contains(c) {
            escaped += "\\\(c)"
        } else {
            escaped += String(c)
        }
    }

    print(escaped)
    return 0
}

// MARK: - Usage / help

func printUsage() {
    print("""
    \(bold("fledge regex")) - Test, match, and explain regular expressions

    \(bold("USAGE:"))
      fledge regex <command> [arguments] [flags]

    \(bold("COMMANDS:"))
      test <pattern> <input>             Test if a pattern matches input
      match <pattern> [file]             Find matching lines in file/stdin
      replace <pattern> <repl> [file]    Replace matches in file/stdin
      explain <pattern>                  Explain a regex pattern
      escape <text>                      Escape special regex characters

    \(bold("FLAGS (test):"))
      -g, --global                       Find all matches
      -i, --case-insensitive             Case-insensitive matching

    \(bold("FLAGS (match):"))
      --count                            Show only match count
      -v, --invert                       Show non-matching lines
      --json                             JSON output
      -i, --case-insensitive             Case-insensitive matching

    \(bold("FLAGS (replace):"))
      -g, --global                       Replace all occurrences per line
      --in-place                         Modify file in place
      -i, --case-insensitive             Case-insensitive matching

    \(bold("EXAMPLES:"))
      fledge regex test '\\d{3}-\\d{4}' '555-1234'
      fledge regex test -g '(\\w+)@(\\w+)' 'a@b c@d'
      fledge regex match 'TODO' src/main.swift
      fledge regex replace 'foo' 'bar' -g file.txt
      fledge regex explain '^\\d{3}-\\d{4}$'
      fledge regex escape 'hello (world)'
    """)
}

// MARK: - Dispatch

func dispatch(_ args: ParsedArgs) throws -> Int32 {
    if args.command.isEmpty || args.hasFlag("-h", "--help") {
        printUsage()
        return 0
    }

    switch args.command {
    case "test": return try cmdTest(args)
    case "match": return try cmdMatch(args)
    case "replace": return try cmdReplace(args)
    case "explain": return try cmdExplain(args)
    case "escape": return try cmdEscape(args)
    default: throw RegexToolError.unknownCommand(args.command)
    }
}

// MARK: - Main

@main
struct FledgeRegex {
    static func main() {
        let allArgs = Array(CommandLine.arguments.dropFirst())
        let parsed = parseArgs(allArgs)

        do {
            let code = try dispatch(parsed)
            exit(code)
        } catch {
            fputs("Error: \(error)\n", stderr)
            exit(1)
        }
    }
}
