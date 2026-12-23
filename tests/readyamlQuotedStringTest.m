classdef readyamlQuotedStringTest < ConfigurationFileTestCase
    % Tests for readyaml quoted scalars: escape sequences in double-quoted
    % strings, the '' escape in single-quoted strings, and round-trips of
    % strings that writeyaml must quote (issue #63).

    properties (TestParameter)
        doubleQuotedEscape = struct( ...
            "newline", struct("source", "a\nb", "expected", "a" + newline + "b"), ...
            "carriageReturn", struct("source", "a\rb", "expected", "a" + char(13) + "b"), ...
            "tab", struct("source", "a\tb", "expected", "a" + char(9) + "b"), ...
            "doubleQuote", struct("source", "a\""b", "expected", "a""b"), ...
            "backslash", struct("source", "a\\b", "expected", "a\b"), ...
            "slash", struct("source", "a\/b", "expected", "a/b"), ...
            "escapedBackslashBeforeN", struct("source", "a\\nb", "expected", "a\nb"), ...
            "unknownEscape", struct("source", "a\qb", "expected", "a\qb"));

        roundTripString = struct( ...
            "multiline", join(["echo first"; "echo second"], newline), ...
            "trailingNewline", "line" + newline, ...
            "tab", "col1" + char(9) + "col2", ...
            "carriageReturn", "a" + char(13) + newline + "b", ...
            "quotesAndBackslash", "C:\path: ""quoted"" \n");
    end

    methods(Access = private)
        function file = writeText(testCase, text)
            % Write YAML source text to a temp file and return its path.
            file = testCase.writeTempFile("in.yaml", text);
        end
    end

    methods(Test)
        % --- Escape sequences --------------------------------------------

        function testDoubleQuotedEscapeIsResolved(testCase, doubleQuotedEscape)
            file = testCase.writeText("value: """ + doubleQuotedEscape.source + """");

            config = readyaml(file);

            testCase.verifyEqual(config.value, doubleQuotedEscape.expected);
        end

        function testSingleQuotedDoubledQuoteIsResolved(testCase)
            file = testCase.writeText("value: 'it''s'");

            config = readyaml(file);

            testCase.verifyEqual(config.value, "it's");
        end

        function testSingleQuotedBackslashIsLiteral(testCase)
            file = testCase.writeText("value: 'a\nb'");

            config = readyaml(file);

            testCase.verifyEqual(config.value, "a\nb", ...
                "Single-quoted strings take no backslash escapes");
        end

        function testEscapedQuoteDoesNotEndStringBeforeHash(testCase)
            file = testCase.writeText("value: ""a \"" # b""");

            config = readyaml(file);

            testCase.verifyEqual(config.value, "a "" # b", ...
                "An escaped quote must not end the string for comment stripping");
        end

        function testEscapeInQuotedSequenceItem(testCase)
            file = testCase.writeText("items:" + newline + "  - ""a\nb""");

            config = readyaml(file);

            testCase.verifyEqual(config.items, "a" + newline + "b");
        end

        % --- Round-trip through writeyaml (issue #63) --------------------

        function testWriterQuotesMultilineString(testCase)
            config = yamldata();
            config.run = join(["echo first"; "echo second"], newline);
            file = testCase.tempFile("out.yaml");

            writeyaml(config, file);

            testCase.verifyEqual(strip(string(fileread(file))), ...
                "run: ""echo first\necho second""");
        end

        function testStringRoundTrips(testCase, roundTripString)
            config = yamldata();
            config.value = roundTripString;
            file = testCase.tempFile("out.yaml");

            writeyaml(config, file);
            result = readyaml(file);

            testCase.verifyEqual(result.value, roundTripString);
        end

        function testMultilineSequenceItemRoundTrips(testCase)
            config = yamldata();
            config.items = {"a" + newline + "b", "c"};
            file = testCase.tempFile("out.yaml");

            writeyaml(config, file);
            result = readyaml(file);

            testCase.verifyEqual(result.items, ["a" + newline + "b"; "c"]);
        end
    end
end
