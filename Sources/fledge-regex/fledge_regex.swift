import Foundation
import RegexLib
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
    print(escapeRegex(text))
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
