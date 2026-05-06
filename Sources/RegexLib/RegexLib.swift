@_exported import Foundation

// MARK: - Errors

public enum RegexToolError: Error, CustomStringConvertible, Equatable {
    case invalidPattern(String, String)
    case fileNotFound(String)
    case missingArgument(String)
    case unknownCommand(String)
    case unknownFlag(String)

    public var description: String {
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

public struct ParsedArgs: Equatable {
    public var command: String = ""
    public var positional: [String] = []
    public var flags: Set<String> = []

    public init(command: String = "", positional: [String] = [], flags: Set<String> = []) {
        self.command = command
        self.positional = positional
        self.flags = flags
    }

    public func hasFlag(_ names: String...) -> Bool {
        for name in names {
            if flags.contains(name) { return true }
        }
        return false
    }
}

public func parseArgs(_ args: [String]) -> ParsedArgs {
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

public func makeRegex(_ pattern: String, caseInsensitive: Bool = false) throws -> NSRegularExpression {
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

// MARK: - Explain

public struct ExplainToken: Equatable {
    public let raw: String
    public let description: String

    public init(raw: String, description: String) {
        self.raw = raw
        self.description = description
    }
}

public func explainPattern(_ pattern: String) -> [ExplainToken] {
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

// MARK: - Escape

public func escapeRegex(_ text: String) -> String {
    let specialChars: [Character] = ["\\", ".", "^", "$", "*", "+", "?", "(", ")", "[", "]", "{", "}", "|"]
    var escaped = ""

    for c in text {
        if specialChars.contains(c) {
            escaped += "\\\(c)"
        } else {
            escaped += String(c)
        }
    }

    return escaped
}
