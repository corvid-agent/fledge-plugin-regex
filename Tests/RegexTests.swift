import Testing
@testable import RegexLib

// MARK: - makeRegex tests

@Suite("makeRegex")
struct MakeRegexTests {
    @Test("valid pattern compiles")
    func validPatternCompiles() throws {
        let regex = try makeRegex("\\d+")
        #expect(regex.pattern == "\\d+")
    }

    @Test("case-insensitive flag works")
    func caseInsensitiveFlag() throws {
        let regex = try makeRegex("hello", caseInsensitive: true)
        let input = "HELLO world"
        let range = NSRange(input.startIndex..., in: input)
        #expect(regex.firstMatch(in: input, range: range) != nil)
    }

    @Test("case-sensitive by default")
    func caseSensitiveByDefault() throws {
        let regex = try makeRegex("hello")
        let input = "HELLO world"
        let range = NSRange(input.startIndex..., in: input)
        #expect(regex.firstMatch(in: input, range: range) == nil)
    }

    @Test("invalid pattern throws")
    func invalidPatternThrows() {
        #expect(throws: RegexToolError.self) {
            try makeRegex("[invalid")
        }
    }

    @Test("invalid pattern includes pattern name in error")
    func invalidPatternErrorMessage() {
        do {
            _ = try makeRegex("[invalid")
            Issue.record("Expected error")
        } catch let error as RegexToolError {
            if case .invalidPattern(let pattern, _) = error {
                #expect(pattern == "[invalid")
            } else {
                Issue.record("Expected invalidPattern, got \(error)")
            }
        } catch {
            Issue.record("Expected RegexToolError, got \(type(of: error))")
        }
    }

    @Test("complex email pattern compiles and matches")
    func complexPatternCompiles() throws {
        let regex = try makeRegex("^(?:[a-zA-Z0-9._%+-]+)@(?:[a-zA-Z0-9.-]+)\\.[a-zA-Z]{2,}$")
        let input = "user@example.com"
        let range = NSRange(input.startIndex..., in: input)
        #expect(regex.firstMatch(in: input, range: range) != nil)
    }
}

// MARK: - explainPattern tests

@Suite("explainPattern - anchors")
struct ExplainAnchorsTests {
    @Test("start anchor ^")
    func startAnchor() {
        let tokens = explainPattern("^")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "^")
        #expect(tokens[0].description == "start of string")
    }

    @Test("end anchor $")
    func endAnchor() {
        let tokens = explainPattern("$")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "$")
        #expect(tokens[0].description == "end of string")
    }

    @Test("both anchors ^$")
    func bothAnchors() {
        let tokens = explainPattern("^$")
        #expect(tokens.count == 2)
        #expect(tokens[0].description == "start of string")
        #expect(tokens[1].description == "end of string")
    }
}

@Suite("explainPattern - character classes")
struct ExplainCharacterClassTests {
    @Test("simple character class [a-z]")
    func simpleCharClass() {
        let tokens = explainPattern("[a-z]")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "[a-z]")
        #expect(tokens[0].description == "character class: a-z")
    }

    @Test("negated character class [^0-9]")
    func negatedCharClass() {
        let tokens = explainPattern("[^0-9]")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "[^0-9]")
        #expect(tokens[0].description == "negated character class: 0-9")
    }

    @Test("multi-range class [a-zA-Z0-9]")
    func multiRangeCharClass() {
        let tokens = explainPattern("[a-zA-Z0-9]")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "[a-zA-Z0-9]")
        #expect(tokens[0].description == "character class: a-zA-Z0-9")
    }
}

@Suite("explainPattern - quantifiers")
struct ExplainQuantifierTests {
    @Test("star * = zero or more")
    func star() {
        let tokens = explainPattern("a*")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "*")
        #expect(tokens[1].description == "zero or more")
    }

    @Test("plus + = one or more")
    func plus() {
        let tokens = explainPattern("a+")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "+")
        #expect(tokens[1].description == "one or more")
    }

    @Test("question ? = zero or one")
    func question() {
        let tokens = explainPattern("a?")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "?")
        #expect(tokens[1].description == "zero or one (optional)")
    }

    @Test("exact quantifier {3}")
    func exactQuantifier() {
        let tokens = explainPattern("a{3}")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "{3}")
        #expect(tokens[1].description == "exactly 3")
    }

    @Test("range quantifier {2,5}")
    func rangeQuantifier() {
        let tokens = explainPattern("a{2,5}")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "{2,5}")
        #expect(tokens[1].description == "between 2 and 5")
    }

    @Test("open-ended quantifier {2,}")
    func openEndedQuantifier() {
        let tokens = explainPattern("a{2,}")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "{2,}")
        #expect(tokens[1].description == "2 or more")
    }

    @Test("lazy star *?")
    func lazyStar() {
        let tokens = explainPattern("a*?")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "*?")
        #expect(tokens[1].description == "zero or more (lazy)")
    }

    @Test("lazy plus +?")
    func lazyPlus() {
        let tokens = explainPattern("a+?")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "+?")
        #expect(tokens[1].description == "one or more (lazy)")
    }

    @Test("lazy question ??")
    func lazyQuestion() {
        let tokens = explainPattern("a??")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "??")
        #expect(tokens[1].description == "zero or one (lazy)")
    }

    @Test("lazy brace quantifier {2,5}?")
    func lazyBraceQuantifier() {
        let tokens = explainPattern("a{2,5}?")
        #expect(tokens.count == 2)
        #expect(tokens[1].raw == "{2,5}?")
        #expect(tokens[1].description == "between 2 and 5 (lazy)")
    }
}

@Suite("explainPattern - escape sequences")
struct ExplainEscapeTests {
    @Test("\\d = digit")
    func digitEscape() {
        let tokens = explainPattern("\\d")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "\\d")
        #expect(tokens[0].description == "digit [0-9]")
    }

    @Test("\\w = word character")
    func wordEscape() {
        let tokens = explainPattern("\\w")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "\\w")
        #expect(tokens[0].description == "word character [a-zA-Z0-9_]")
    }

    @Test("\\s = whitespace")
    func whitespaceEscape() {
        let tokens = explainPattern("\\s")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "\\s")
        #expect(tokens[0].description == "whitespace")
    }

    @Test("\\b = word boundary")
    func wordBoundary() {
        let tokens = explainPattern("\\b")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == "\\b")
        #expect(tokens[0].description == "word boundary")
    }

    @Test("\\D = non-digit")
    func nonDigitEscape() {
        let tokens = explainPattern("\\D")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "non-digit")
    }

    @Test("\\W = non-word character")
    func nonWordEscape() {
        let tokens = explainPattern("\\W")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "non-word character")
    }

    @Test("\\S = non-whitespace")
    func nonWhitespaceEscape() {
        let tokens = explainPattern("\\S")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "non-whitespace")
    }

    @Test("\\B = non-word boundary")
    func nonWordBoundary() {
        let tokens = explainPattern("\\B")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "non-word boundary")
    }

    @Test("\\n = newline")
    func newlineEscape() {
        let tokens = explainPattern("\\n")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "newline")
    }

    @Test("\\t = tab")
    func tabEscape() {
        let tokens = explainPattern("\\t")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "tab")
    }

    @Test("\\. = literal dot")
    func literalDotEscape() {
        let tokens = explainPattern("\\.")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "literal dot")
    }

    @Test("\\\\ = literal backslash")
    func literalBackslashEscape() {
        let tokens = explainPattern("\\\\")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "literal backslash")
    }

    @Test("trailing backslash")
    func trailingBackslash() {
        let tokens = explainPattern("\\")
        #expect(tokens.count == 1)
        #expect(tokens[0].description == "trailing backslash")
    }
}

@Suite("explainPattern - groups")
struct ExplainGroupTests {
    @Test("capture group (abc)")
    func captureGroup() {
        let tokens = explainPattern("(abc)")
        #expect(tokens.count == 5) // ( a b c )
        #expect(tokens[0].raw == "(")
        #expect(tokens[0].description == "capture group")
        #expect(tokens[4].raw == ")")
        #expect(tokens[4].description == "end group")
    }

    @Test("non-capturing group (?:abc)")
    func nonCapturingGroup() {
        let tokens = explainPattern("(?:abc)")
        #expect(tokens[0].raw == "(?:")
        #expect(tokens[0].description == "non-capturing group")
    }

    @Test("positive lookahead (?=abc)")
    func positiveLookahead() {
        let tokens = explainPattern("(?=abc)")
        #expect(tokens[0].raw == "(?=")
        #expect(tokens[0].description == "positive lookahead")
    }

    @Test("negative lookahead (?!abc)")
    func negativeLookahead() {
        let tokens = explainPattern("(?!abc)")
        #expect(tokens[0].raw == "(?!")
        #expect(tokens[0].description == "negative lookahead")
    }

    @Test("positive lookbehind (?<=abc)")
    func positiveLookbehind() {
        let tokens = explainPattern("(?<=abc)")
        #expect(tokens[0].raw == "(?<=")
        #expect(tokens[0].description == "positive lookbehind")
    }

    @Test("negative lookbehind (?<!abc)")
    func negativeLookbehind() {
        let tokens = explainPattern("(?<!abc)")
        #expect(tokens[0].raw == "(?<!")
        #expect(tokens[0].description == "negative lookbehind")
    }
}

@Suite("explainPattern - alternation and misc")
struct ExplainMiscTests {
    @Test("alternation a|b")
    func alternation() {
        let tokens = explainPattern("a|b")
        #expect(tokens.count == 3)
        #expect(tokens[1].raw == "|")
        #expect(tokens[1].description == "or")
    }

    @Test("dot = any character")
    func dot() {
        let tokens = explainPattern(".")
        #expect(tokens.count == 1)
        #expect(tokens[0].raw == ".")
        #expect(tokens[0].description == "any character")
    }

    @Test("literal characters")
    func literals() {
        let tokens = explainPattern("abc")
        #expect(tokens.count == 3)
        #expect(tokens[0].description == "literal 'a'")
        #expect(tokens[1].description == "literal 'b'")
        #expect(tokens[2].description == "literal 'c'")
    }

    @Test("complex phone number pattern")
    func phoneNumberPattern() {
        let tokens = explainPattern("^\\d{3}-\\d{4}$")
        #expect(tokens[0].description == "start of string")
        #expect(tokens[1].description == "digit [0-9]")
        #expect(tokens[2].description == "exactly 3")
        #expect(tokens[3].description == "literal '-'")
        #expect(tokens[4].description == "digit [0-9]")
        #expect(tokens[5].description == "exactly 4")
        #expect(tokens[6].description == "end of string")
    }
}

// MARK: - escapeRegex tests

@Suite("escapeRegex")
struct EscapeRegexTests {
    @Test("escapes dot")
    func escapesDot() {
        #expect(escapeRegex(".") == "\\.")
    }

    @Test("escapes star")
    func escapesStar() {
        #expect(escapeRegex("*") == "\\*")
    }

    @Test("escapes plus")
    func escapesPlus() {
        #expect(escapeRegex("+") == "\\+")
    }

    @Test("escapes question mark")
    func escapesQuestion() {
        #expect(escapeRegex("?") == "\\?")
    }

    @Test("escapes parentheses")
    func escapesParens() {
        #expect(escapeRegex("(") == "\\(")
        #expect(escapeRegex(")") == "\\)")
    }

    @Test("escapes brackets")
    func escapesBrackets() {
        #expect(escapeRegex("[") == "\\[")
        #expect(escapeRegex("]") == "\\]")
    }

    @Test("escapes braces")
    func escapesBraces() {
        #expect(escapeRegex("{") == "\\{")
        #expect(escapeRegex("}") == "\\}")
    }

    @Test("escapes pipe")
    func escapesPipe() {
        #expect(escapeRegex("|") == "\\|")
    }

    @Test("escapes caret")
    func escapesCaret() {
        #expect(escapeRegex("^") == "\\^")
    }

    @Test("escapes dollar")
    func escapesDollar() {
        #expect(escapeRegex("$") == "\\$")
    }

    @Test("escapes backslash")
    func escapesBackslash() {
        #expect(escapeRegex("\\") == "\\\\")
    }

    @Test("normal chars pass through")
    func normalCharsPassThrough() {
        #expect(escapeRegex("hello") == "hello")
        #expect(escapeRegex("abc123") == "abc123")
    }

    @Test("mixed input with special chars")
    func mixedInput() {
        #expect(escapeRegex("hello (world)") == "hello \\(world\\)")
        #expect(escapeRegex("price: $5.00") == "price: \\$5\\.00")
        #expect(escapeRegex("a+b*c?") == "a\\+b\\*c\\?")
    }

    @Test("empty string returns empty")
    func emptyString() {
        #expect(escapeRegex("") == "")
    }

    @Test("all special chars at once")
    func allSpecialChars() {
        let input = "\\.^$*+?()[]{}|"
        let expected = "\\\\\\.\\^\\$\\*\\+\\?\\(\\)\\[\\]\\{\\}\\|"
        #expect(escapeRegex(input) == expected)
    }
}

// MARK: - parseArgs tests

@Suite("parseArgs")
struct ParseArgsTests {
    @Test("command only")
    func commandOnly() {
        let result = parseArgs(["test"])
        #expect(result.command == "test")
        #expect(result.positional == [])
        #expect(result.flags.isEmpty)
    }

    @Test("command with positional args")
    func commandWithPositional() {
        let result = parseArgs(["test", "\\d+", "hello123"])
        #expect(result.command == "test")
        #expect(result.positional == ["\\d+", "hello123"])
    }

    @Test("flags are parsed separately")
    func flagsParsed() {
        let result = parseArgs(["test", "-g", "--case-insensitive", "\\d+", "input"])
        #expect(result.command == "test")
        #expect(result.positional == ["\\d+", "input"])
        #expect(result.flags.contains("-g"))
        #expect(result.flags.contains("--case-insensitive"))
    }

    @Test("hasFlag with multiple names")
    func hasFlagMultiple() {
        let result = parseArgs(["match", "--count", "-v", "pattern"])
        #expect(result.hasFlag("--count"))
        #expect(result.hasFlag("-v", "--invert"))
        #expect(!result.hasFlag("--json"))
    }

    @Test("empty args")
    func emptyArgs() {
        let result = parseArgs([])
        #expect(result.command == "")
        #expect(result.positional == [])
        #expect(result.flags.isEmpty)
    }

    @Test("flags only, no command")
    func flagsOnly() {
        let result = parseArgs(["-g", "--json"])
        #expect(result.command == "")
        #expect(result.flags.contains("-g"))
        #expect(result.flags.contains("--json"))
    }

    @Test("mixed flags and positional args")
    func mixedFlagsAndPositional() {
        let result = parseArgs(["replace", "-g", "foo", "bar", "--in-place", "file.txt"])
        #expect(result.command == "replace")
        #expect(result.positional == ["foo", "bar", "file.txt"])
        #expect(result.flags.contains("-g"))
        #expect(result.flags.contains("--in-place"))
    }
}

// MARK: - RegexToolError tests

@Suite("RegexToolError descriptions")
struct RegexToolErrorTests {
    @Test("invalidPattern description")
    func invalidPatternDescription() {
        let error = RegexToolError.invalidPattern("[bad", "missing bracket")
        #expect(error.description == "Invalid regex pattern '[bad': missing bracket")
    }

    @Test("fileNotFound description")
    func fileNotFoundDescription() {
        let error = RegexToolError.fileNotFound("/tmp/missing.txt")
        #expect(error.description == "File not found: /tmp/missing.txt")
    }

    @Test("missingArgument description")
    func missingArgumentDescription() {
        let error = RegexToolError.missingArgument("<pattern>")
        #expect(error.description == "Missing argument: <pattern>")
    }

    @Test("unknownCommand description")
    func unknownCommandDescription() {
        let error = RegexToolError.unknownCommand("foobar")
        #expect(error.description == "Unknown command: foobar. Use --help for usage.")
    }

    @Test("unknownFlag description")
    func unknownFlagDescription() {
        let error = RegexToolError.unknownFlag("--bogus")
        #expect(error.description == "Unknown flag: --bogus. Use --help for usage.")
    }
}
