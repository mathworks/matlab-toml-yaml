function data = readyaml(filename, options)
    %READYAML Read data from YAML file
    %   DATA = READYAML(FILENAME) reads the YAML file specified by FILENAME and
    %   returns the data as a YAMLData object with dot notation access and support
    %   for special characters in field names.
    %
    %   DATA = READYAML(FILENAME, 'ArrayType', TYPE) controls how YAML
    %   arrays [item1, item2, ...] are converted to MATLAB:
    %
    %   'auto' (default) - Automatically use specialized arrays when possible:
    %                      [1, 2, 3]        → numeric array [1, 2, 3]
    %                      [a, b, c]        → string array ["a", "b", "c"]
    %                      [1, "two", true] → cell array {1, "two", true}
    %
    %   'cell'           - Always return cell arrays for consistency:
    %                      [1, 2, 3]        → cell array {1, 2, 3}
    %                      [a, b, c]        → cell array {"a", "b", "c"}
    %
    %   DATA = READYAML(FILENAME, 'DatetimeType', TYPE) controls how date-like
    %   string values are returned in MATLAB:
    %
    %   'string' (default) - Return date-like values as strings. Preserves the
    %                        exact text representation from the file.
    %
    %   'datetime'         - Parse values that match ISO 8601 date or datetime
    %                        format as MATLAB datetime objects. Values that do
    %                        not match are returned as strings.
    %                        Note: YAML has no native datetime type; detection
    %                        is heuristic based on ISO 8601 format patterns.
    %
    %   The returned YAMLData object can be converted to a standard struct using:
    %       s = struct(data);
    %
    %   Examples:
    %       % Read a YAML configuration file
    %       config = readyaml('config.yaml');
    %       config.ports  % [8080, 8443] - numeric array
    %
    %       % Force cell arrays for consistency
    %       config = readyaml('config.yaml', 'ArrayType', 'cell');
    %       config.ports  % {8080, 8443} - cell array
    %
    %       % Parse ISO 8601 date strings as MATLAB datetime objects
    %       config = readyaml('config.yaml', 'DatetimeType', 'datetime');
    %       config.created_at  % datetime scalar
    %
    %   See also WRITEYAML, YAMLData, struct

    %   Copyright 2025 The MathWorks, Inc.

    arguments
        filename {mustBeTextScalar, mustBeNonzeroLengthText, mustBeFile}
        options.ArrayType {mustBeMember(options.ArrayType, ["auto", "cell"])} = "auto"
        options.DatetimeType {mustBeMember(options.DatetimeType, ["datetime", "string"])} = "string"
    end

    % Read file contents
    try
        fileContent = fileread(filename);
    catch ME
        error('yamlToolbox:readyaml:FileReadError', ...
            'Unable to read file "%s": %s', filename, ME.message);
    end

    % Parse YAML content
    try
        data = parseYAML(fileContent, options.ArrayType, options.DatetimeType);
    catch ME
        error('yamlToolbox:readyaml:ParseError', ...
            'Error parsing YAML file "%s": %s', filename, ME.message);
    end
end

function data = parseYAML(yamlText, arrayFormat, datetimeType)
    %PARSEYAML Parse YAML text into MATLAB data structures

    % Remove BOM if present
    if ~isempty(yamlText) && uint8(yamlText(1)) == 239
        if length(yamlText) >= 3 && all(uint8(yamlText(1:3)) == [239 187 191])
            yamlText = yamlText(4:end);
        end
    end

    % Split into lines
    lines = splitlines(yamlText);

    % Remove comments, then empty lines, including comment-only lines
    lines = removeComments(lines);
    lines = lines(strlength(strtrim(lines)) > 0);

    % Parse the YAML structure
    [data, ~] = parseBlock(lines, 1, 0, arrayFormat, datetimeType);
end

function lines = removeComments(lines)
    %REMOVECOMMENTS Remove comments from YAML lines
    for i = 1:length(lines)
        commentStart = findCommentStart(lines{i});
        if commentStart > 0
            % Trim only trailing whitespace; leading whitespace is the
            % line's indentation
            lines{i} = strip(lines{i}(1:commentStart-1), "right");
        end
    end
end

function commentStart = findCommentStart(line)
    %FINDCOMMENTSTART Index of the first '#' outside quotes, or 0 if none
    %   A backslash inside a double-quoted string escapes the next
    %   character, so \" does not end the string.

    commentStart = 0;
    inQuotes = false;
    quoteChar = '';
    isEscaped = false;
    for j = 1:length(line)
        if isEscaped
            isEscaped = false;
        elseif inQuotes && quoteChar == '"' && line(j) == '\'
            isEscaped = true;
        elseif ~inQuotes && (line(j) == '"' || line(j) == '''')
            inQuotes = true;
            quoteChar = line(j);
        elseif inQuotes && line(j) == quoteChar
            inQuotes = false;
        elseif ~inQuotes && line(j) == '#'
            commentStart = j;
            return;
        end
    end
end

function [data, nextLine] = parseBlock(lines, startLine, baseIndent, arrayFormat, datetimeType)
    %PARSEBLOCK Parse a block of YAML lines

    fields = {};
    values = {};
    nextLine = startLine;

    while nextLine <= length(lines)
        line = lines{nextLine};

        % Get indentation
        indent = getIndentation(line);

        % If indentation is less than base, we're done with this block
        if indent < baseIndent
            break;
        end

        trimmedLine = strtrim(line);

        % A block is either a sequence or a mapping. Once a sequence has
        % started, a non-item line at the sequence's own indentation ends
        % it. This terminates indentless sequences, whose items share the
        % indentation of the parent key.
        if isempty(fields) && ~isempty(values) && indent == baseIndent ...
                && ~isSequenceItem(trimmedLine)
            break;
        end

        % Check if this is a list item
        if isSequenceItem(trimmedLine)
            % This is a sequence (array)
            itemContent = strtrim(trimmedLine(2:end));

            % Check if there's content on the same line as the dash
            if ~isempty(itemContent)
                % Check if it's a quoted string first - if so, treat as scalar
                isQuotedString = (startsWith(itemContent, '"') && endsWith(itemContent, '"')) || ...
                    (startsWith(itemContent, '''') && endsWith(itemContent, ''''));

                % Check if it's a mapping item: "- key: value" (but not a quoted string containing ':')
                colonIdx = find(itemContent == ':', 1);
                if ~isQuotedString && ~isempty(colonIdx) && colonIdx > 1
                    % It's a mapping - parse this item and any continuation
                    [itemData, nextLine] = parseListItemMapping(lines, nextLine, indent, arrayFormat, datetimeType);
                    values{end+1} = itemData; %#ok<AGROW>
                else
                    % It's a simple scalar value (including quoted strings)
                    value = parseValue(itemContent, arrayFormat, datetimeType);
                    values{end+1} = value; %#ok<AGROW>
                    nextLine = nextLine + 1;
                end
            else
                % Empty dash - content on next lines
                nextLine = nextLine + 1;
                if nextLine <= length(lines)
                    nextIndent = getIndentation(lines{nextLine});
                    if nextIndent > indent
                        [itemValue, nextLine] = parseBlock(lines, nextLine, nextIndent, arrayFormat, datetimeType);
                        values{end+1} = itemValue; %#ok<AGROW>
                    else
                        values{end+1} = []; %#ok<AGROW>
                    end
                else
                    values{end+1} = []; %#ok<AGROW>
                end
            end
        else
            % This is a mapping (key: value)
            colonIdx = find(trimmedLine == ':', 1);
            if ~isempty(colonIdx)
                key = strtrim(trimmedLine(1:colonIdx-1));
                valueStr = strtrim(trimmedLine(colonIdx+1:end));

                if isempty(valueStr)
                    % Value is on next line(s)
                    [value, nextLine] = parseNestedValue(lines, nextLine + 1, indent, arrayFormat, datetimeType);
                else
                    % Value is on same line
                    value = parseValue(valueStr, arrayFormat, datetimeType);
                    nextLine = nextLine + 1;
                end
                fields{end+1} = key; %#ok<AGROW>
                values{end+1} = value; %#ok<AGROW>
            else
                % Not a key-value pair, skip
                nextLine = nextLine + 1;
            end
        end
    end

    % Convert to appropriate return type
    if isempty(fields)
        if ~isempty(values)
            % This is a sequence. Use a column, like flow-style sequences,
            % so cell results are column vectors too.
            values = values(:);

            % If all values are YAMLData or ConfigurationData, handle based on arrayFormat
            allConfig = true;
            for iVal = 1:numel(values)
                if ~isa(values{iVal}, 'matlab.io.config.ConfigurationData')
                    allConfig = false;
                    break;
                end
            end
            if allConfig
                if arrayFormat == "auto"
                    % Convert cell array to object array
                    data = [values{:}];
                else  % arrayFormat == "cell"
                    % Keep as cell array for strict round-trip preservation
                    data = values;
                end
            else
                % Apply arrayFormat consolidation (same logic as flow-style arrays)
                data = consolidateArray(values, arrayFormat);
            end
        else
            data = matlab.io.config.YAMLData;
        end
    else
        % This is a mapping - return as YAMLData
        data = matlab.io.config.YAMLData;
        for i = 1:length(fields)
            data.(fields{i}) = values{i};
        end
    end
end

function [itemData, nextLine] = parseListItemMapping(lines, startLine, dashIndent, arrayFormat, datetimeType)
    %PARSELISTITEMMAPPING Parse a list item that is a mapping
    %   Handles:
    %     - name: Checkout
    %       uses: actions/checkout@v4
    %       with:
    %         ref: main

    line = lines{startLine};
    trimmedLine = strtrim(line);

    % Get the first key-value from the dash line
    itemContent = strtrim(trimmedLine(2:end)); % Remove the '-'
    colonIdx = find(itemContent == ':', 1);

    firstKey = strtrim(itemContent(1:colonIdx-1));
    firstValueStr = strtrim(itemContent(colonIdx+1:end));

    % Start building the mapping. A first key with no inline value takes
    % its value from the following lines, measured from the key's column.
    if isempty(firstValueStr)
        keyIndent = dashIndent + 1 + getIndentation(trimmedLine(2:end));
        [firstValue, nextLine] = parseNestedValue(lines, startLine + 1, keyIndent, arrayFormat, datetimeType);
    else
        firstValue = parseValue(firstValueStr, arrayFormat, datetimeType);
        nextLine = startLine + 1;
    end
    itemFields = {firstKey};
    itemValues = {firstValue};

    % Continue reading keys at the proper indentation level
    % Keys that belong to this list item will be indented MORE than the dash
    % but won't start with another dash
    while nextLine <= length(lines)
        line = lines{nextLine};
        lineIndent = getIndentation(line);
        trimmedLine = strtrim(line);

        % Stop if we've dedented to or past the dash level
        if lineIndent <= dashIndent
            break;
        end

        % Stop if we hit another list item
        if isSequenceItem(trimmedLine)
            break;
        end

        % This should be another key for this mapping
        colonIdx = find(trimmedLine == ':', 1);
        if ~isempty(colonIdx)
            key = strtrim(trimmedLine(1:colonIdx-1));
            valueStr = strtrim(trimmedLine(colonIdx+1:end));

            if isempty(valueStr)
                % Value on next line(s) - nested structure
                [value, nextLine] = parseNestedValue(lines, nextLine + 1, lineIndent, arrayFormat, datetimeType);
            else
                % Value on same line
                value = parseValue(valueStr, arrayFormat, datetimeType);
                nextLine = nextLine + 1;
            end
            itemFields{end+1} = key; %#ok<AGROW>
            itemValues{end+1} = value; %#ok<AGROW>
        else
            % Not a key-value pair, skip
            nextLine = nextLine + 1;
        end
    end

    % Build the mapping for this list item
    itemData = matlab.io.config.YAMLData;
    for i = 1:length(itemFields)
        itemData.(itemFields{i}) = itemValues{i};
    end
end

function [value, nextLine] = parseNestedValue(lines, nextLine, keyIndent, arrayFormat, datetimeType)
    %PARSENESTEDVALUE Parse the value of a key whose value starts on a later line
    %   NEXTLINE is the line after the key. The value is the block indented
    %   deeper than the key, or an indentless sequence at the key's
    %   indentation. Otherwise, the key has no value and VALUE is [].
    value = [];
    if nextLine > length(lines)
        return;
    end
    nextIndent = getIndentation(lines{nextLine});
    if nextIndent > keyIndent || isIndentlessSequence(lines{nextLine}, keyIndent)
        [value, nextLine] = parseBlock(lines, nextLine, nextIndent, arrayFormat, datetimeType);
    end
end

function indent = getIndentation(line)
    %GETINDENTATION Get number of leading spaces
    indent = 0;
    for i = 1:length(line)
        if line(i) == ' '
            indent = indent + 1;
        elseif line(i) == char(9) % tab
            indent = indent + 4; % Count tab as 4 spaces
        else
            break;
        end
    end
end

function tf = isSequenceItem(trimmedLine)
    %ISSEQUENCEITEM True if a trimmed line is a block sequence entry
    %   A dash starts a sequence entry only when followed by a space, a tab,
    %   or the end of the line, so keys such as "-key: 1" remain mapping keys.
    tf = startsWith(trimmedLine, ["- ", "-" + char(9)]) || trimmedLine == "-";
end

function tf = isIndentlessSequence(line, keyIndent)
    %ISINDENTLESSSEQUENCE True if line starts a sequence at the key's indent
    %   YAML allows a sequence value to start at the same indentation as its
    %   parent mapping key:
    %     key:
    %     - a
    %     - b
    tf = getIndentation(line) == keyIndent && isSequenceItem(strtrim(line));
end

function value = consolidateArray(parsedItems, arrayFormat)
    %CONSOLIDATEARRAY Convert cell array to specialized arrays based on arrayFormat
    %   Shared logic for both flow-style and block-style sequences
    %
    %   Note: Array orientation normalization is now handled centrally by
    %   ConfigurationData.tryConcatenate (Issue #77).

    if arrayFormat == "auto"
        % Check if all items are same type
        allText = true; allNumeric = true; allLogical = true;
        for iVal = 1:numel(parsedItems)
            v = parsedItems{iVal};
            % Empty (null) items would be dropped by concatenation, so
            % keep the sequence as a cell array to preserve them
            if isempty(v); allText = false; allNumeric = false; allLogical = false; break; end
            if ~(ischar(v) || isstring(v)); allText = false; end
            if ~isnumeric(v); allNumeric = false; end
            if ~islogical(v); allLogical = false; end
            if ~allText && ~allNumeric && ~allLogical; break; end
        end

        if allText
            % Convert to string array (column)
            value = string(parsedItems);
        elseif allNumeric
            % Convert to numeric array (column)
            value = cell2mat(parsedItems);
        elseif allLogical
            % Convert to logical array (column)
            value = cell2mat(parsedItems);
        else
            % Mixed types - keep as cell array
            value = parsedItems;
        end
    else  % arrayFormat == "cell"
        % Always return cell array
        value = parsedItems;
    end
end

function value = parseValue(valueStr, arrayFormat, datetimeType)
    %PARSEVALUE Parse a YAML value string

    valueStr = strtrim(valueStr);

    % Check for flow-style array: [item1, item2, item3]
    if startsWith(valueStr, '[') && endsWith(valueStr, ']')
        % Parse flow array
        arrayContent = valueStr(2:end-1); % Remove [ ]
        if isempty(strtrim(arrayContent))
            value = string.empty;
            return;
        end

        % Split by comma (simple parser - doesn't handle nested arrays)
        items = split(arrayContent, ',');
        parsedItems = cell(size(items));
        for i = 1:length(items)
            parsedItems{i} = parseValue(strtrim(items{i}), arrayFormat, datetimeType);
        end

        % Convert to specialized arrays based on arrayFormat
        value = consolidateArray(parsedItems, arrayFormat);
        return;
    end

    % Check for quoted string
    if isQuotedWith(valueStr, '"')
        value = unescapeDoubleQuoted(valueStr(2:end-1));
        return;
    end
    if isQuotedWith(valueStr, '''')
        % Single-quoted: the only escape is '' for a literal quote
        value = string(strrep(valueStr(2:end-1), '''''', ''''));
        return;
    end

    % Check for boolean
    switch lower(valueStr)
        case {'true', 'yes', 'on'}
            value = true;
            return;
        case {'false', 'no', 'off'}
            value = false;
            return;
        case {'null', '~', ''}
            value = [];
            return;
    end

    % Try to parse as number
    numValue = str2double(valueStr);
    if ~isnan(numValue)
        value = numValue;
        return;
    end

    % Check for datetime (when DatetimeType is "datetime")
    if datetimeType == "datetime" && isYamlDateTime(valueStr)
        dt = parseYamlDatetime(valueStr);
        if ~isempty(dt)
            value = dt;
            return;
        end
    end

    % Default to string
    value = string(valueStr);
end

function tf = isYamlDateTime(str)
    %ISYAMLDATETIME Check if string matches an ISO 8601 date or datetime pattern
    %   YAML has no native datetime type; this detection is heuristic.

    % Match yyyy-MM-dd with optional time component
    tf = ~isempty(regexp(str, '^\d{4}-\d{2}-\d{2}', 'once'));
end

function dt = parseYamlDatetime(str)
    %PARSEYAMLDATETIME Parse an ISO 8601 date or datetime string
    %   Returns a MATLAB datetime, or empty if parsing fails.

    dt = [];
    try
        dt = datetime(str, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ssXXX', 'TimeZone', 'UTC');
        return;
    catch
    end
    try
        dt = datetime(str, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss');
        return;
    catch
    end
    try
        dt = datetime(str, 'InputFormat', 'yyyy-MM-dd');
        return;
    catch
    end
end

function value = unescapeDoubleQuoted(content)
    %UNESCAPEDOUBLEQUOTED Resolve YAML escape sequences in a double-quoted scalar
    %   Supports \\ \" \/ \n \r \t \0 and \e.
    %   Unrecognized sequences are kept verbatim.

    persistent escapeMap
    if isempty(escapeMap)
        escapeMap = dictionary( ...
            ["\", """", "/", "n", "r", "t", "0", "e"], ...
            ["\", """", "/", string(newline), string(char(13)), ...
             string(char(9)), string(char(0)), string(char(27))]);
    end

    % Split around recognized escapes. Matching runs left to right, so in
    % \\n the escaped backslash is consumed first and the n stays literal.
    content = convertCharsToStrings(content);
    [escapes, literalParts] = regexp(content, '\\[\\"/nrte0]', 'match', 'split');
    if isempty(escapes)
        value = content;
        return;
    end

    replacements = escapeMap(extractAfter(escapes, 1));
    value = join(literalParts, replacements);
end

function tf = isQuotedWith(text, quoteChar)
    %ISQUOTEDWITH True if text is at least two characters wrapped in quoteChar
    tf = strlength(text) >= 2 && startsWith(text, quoteChar) && endsWith(text, quoteChar);
end

function mustBeNonzeroLengthText(str)
    %MUSTBENONZEROLENGTHTEXT Validate that text is not empty
    if strlength(str) == 0
        error('Value must be non-empty text');
    end
end
