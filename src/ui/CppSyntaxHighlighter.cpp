#include "CppSyntaxHighlighter.h"

#include <QTextDocument>

namespace {

QTextCharFormat MakeFormat(const QColor& color, bool bold = false, bool italic = false) {
    QTextCharFormat format;
    format.setForeground(color);
    if (bold) format.setFontWeight(QFont::Bold);
    format.setFontItalic(italic);
    return format;
}

QRegularExpression MakeWordListRegex(const QStringList& words) {
    return QRegularExpression(QStringLiteral("\\b(?:%1)\\b").arg(words.join(QLatin1Char('|'))));
}

} // namespace

CppSyntaxHighlighter::CppSyntaxHighlighter(QTextDocument* parent)
    : QSyntaxHighlighter(parent) {
    const QTextCharFormat keyword = MakeFormat(QColor("#22d3ee"), true);
    const QTextCharFormat type = MakeFormat(QColor("#fde047"), true);
    const QTextCharFormat domain = MakeFormat(QColor("#60a5fa"), true);
    const QTextCharFormat function = MakeFormat(QColor("#c4b5fd"), true);
    const QTextCharFormat member = MakeFormat(QColor("#ffffff"));
    const QTextCharFormat string = MakeFormat(QColor("#4ade80"));
    const QTextCharFormat number = MakeFormat(QColor("#fb923c"));
    const QTextCharFormat preprocessor = MakeFormat(QColor("#ffffff"), true);
    const QTextCharFormat comment = MakeFormat(QColor("#94a3b8"), false, true);

    const QStringList keywords = {
        "alignas", "alignof", "asm", "auto", "break", "case", "catch", "class",
        "const", "constexpr", "continue", "default", "delete", "do", "else",
        "enum", "explicit", "export", "extern", "for", "friend", "goto", "if",
        "inline", "namespace", "new", "noexcept", "nullptr", "operator", "private",
        "protected", "public", "register", "return", "sizeof", "static", "struct",
        "switch", "template", "this", "throw", "try", "typedef", "typename",
        "union", "using", "virtual", "volatile", "while"
    };

    const QStringList types = {
        "bool", "char", "char8_t", "char16_t", "char32_t", "wchar_t",
        "double", "float", "int", "long", "short", "signed", "unsigned", "void",
        "int8_t", "int16_t", "int32_t", "int64_t",
        "uint8_t", "uint16_t", "uint32_t", "uint64_t",
        "size_t", "ssize_t", "ptrdiff_t", "intptr_t", "uintptr_t",
        "intmax_t", "uintmax_t", "nullptr_t",
        "string", "wstring", "u16string", "u32string",
        "string_view", "wstring_view",
        "vector", "array", "deque", "list", "forward_list",
        "map", "multimap", "set", "multiset",
        "unordered_map", "unordered_set", "unordered_multimap", "unordered_multiset",
        "pair", "tuple", "optional", "variant", "any", "span",
        "shared_ptr", "unique_ptr", "weak_ptr", "atomic",
        "mutex", "recursive_mutex", "shared_mutex", "condition_variable",
        "thread", "future", "promise", "packaged_task",
        "ifstream", "ofstream", "fstream", "stringstream",
        "ostringstream", "istringstream", "ostream", "istream", "iostream",
        "FILE", "HANDLE", "HMODULE", "HWND", "DWORD", "WORD", "BYTE", "BOOL",
        "HRESULT", "LPCSTR", "LPCWSTR", "LPSTR", "LPWSTR",
        "RandomBag", "WeaponModelParams", "WeaponModelOutput", "RandomValueBlob",
        "WeaponObject", "TrajectorySample", "QString", "QByteArray", "QStringList"
    };

    const QStringList domainWords = {
        "Model_Create", "Model_Init", "Model_Step", "Model_Destroy", "Model_GetInfo",
        "MoCreate", "MoInit", "MoStep", "MoDestroy",
        "RecordTrajectoryPoint", "UserMain", "out_lat", "out_lon"
    };

    // Rule order matters:
    // 1. member identifiers (capture group 1 so '.' / '->' stay uncolored)
    m_rules.push_back({ QRegularExpression(QStringLiteral("\\.\\s*([A-Za-z_]\\w*)")), member, 1 });
    m_rules.push_back({ QRegularExpression(QStringLiteral("->\\s*([A-Za-z_]\\w*)")), member, 1 });
    // 2. generic function calls
    m_rules.push_back({ QRegularExpression(QStringLiteral("\\b[A-Za-z_]\\w*(?=\\s*\\()")), function, 0 });
    // 3. keywords (after function calls so if(...)/for(...)/while(...) keep keyword color)
    m_rules.push_back({ MakeWordListRegex(keywords), keyword, 0 });
    // 4. types (single combined alternation + qualified names + template types)
    m_rules.push_back({ MakeWordListRegex(types), type, 0 });
    m_rules.push_back({
        QRegularExpression(QStringLiteral("\\b(?:std|cv|boost|glm|Eigen)(?:::[A-Za-z_]\\w*)+\\b")),
        type, 0
    });
    m_rules.push_back({
        QRegularExpression(QStringLiteral("\\b(?:[A-Z][A-Za-z0-9_]*|[A-Za-z_]\\w*_(?:t|type|ptr|ref))\\b(?=\\s*<)")),
        type, 0
    });
    // 5. domain API symbols
    m_rules.push_back({ MakeWordListRegex(domainWords), domain, 0 });
    // 6. numbers (including C++14 digit separators and integer/float suffixes)
    m_rules.push_back({
        QRegularExpression(QStringLiteral("\\b(?:0[xX][0-9A-Fa-f](?:'?[0-9A-Fa-f])*[uUlL]*|\\d(?:'?\\d)*(?:\\.\\d(?:'?\\d)*)?(?:[eE][+-]?\\d(?:'?\\d)*)?[uUlLfF]*)\\b")),
        number, 0
    });
    // 7. preprocessor directives
    m_rules.push_back({ QRegularExpression(QStringLiteral("^\\s*#.*$")), preprocessor, 0 });

    m_stringFormat = string;
    m_blockCommentFormat = comment;
}

void CppSyntaxHighlighter::highlightBlock(const QString& text) {
    for (const Rule& rule : m_rules) {
        QRegularExpressionMatchIterator matches = rule.pattern.globalMatch(text);
        while (matches.hasNext()) {
            const QRegularExpressionMatch match = matches.next();
            const int g = rule.captureGroup;
            setFormat(match.capturedStart(g), match.capturedLength(g), rule.format);
        }
    }

    // Single stateful pass for string/char literals, // line comments, and /* */ block comments.
    // Prevents "//" or "/*" inside strings from starting comments and properly closes block comments
    // when "*/" appears at column 0 or 1 of a continuation line.
    const int n = text.length();
    int i = 0;
    bool inBlockComment = (previousBlockState() == 1);
    int blockStart = inBlockComment ? 0 : -1;

    while (i < n) {
        if (inBlockComment) {
            const int endIdx = text.indexOf(QStringLiteral("*/"), i);
            if (endIdx < 0) {
                setFormat(blockStart, n - blockStart, m_blockCommentFormat);
                setCurrentBlockState(1);
                return;
            }
            setFormat(blockStart, (endIdx + 2) - blockStart, m_blockCommentFormat);
            inBlockComment = false;
            blockStart = -1;
            i = endIdx + 2;
            continue;
        }

        const QChar ch = text[i];
        if (ch == QLatin1Char('/') && i + 1 < n && text[i + 1] == QLatin1Char('/')) {
            setFormat(i, n - i, m_blockCommentFormat);
            setCurrentBlockState(0);
            return;
        }
        if (ch == QLatin1Char('/') && i + 1 < n && text[i + 1] == QLatin1Char('*')) {
            inBlockComment = true;
            blockStart = i;
            i += 2;
            continue;
        }
        if (ch == QLatin1Char('\'') && i > 0 && i + 1 < n) {
            auto isHexDigit = [](QChar c) {
                const ushort u = c.unicode();
                return (u >= '0' && u <= '9') || (u >= 'a' && u <= 'f') || (u >= 'A' && u <= 'F');
            };
            if (isHexDigit(text[i - 1]) && isHexDigit(text[i + 1])) {
                int s = i - 1;
                while (s > 0 && (text[s - 1].isLetterOrNumber() || text[s - 1] == QLatin1Char('\'') || text[s - 1] == QLatin1Char('_'))) {
                    --s;
                }
                if (text[s].isDigit()) {
                    ++i;
                    continue;
                }
            }
        }
        if (ch == QLatin1Char('"') || ch == QLatin1Char('\'')) {
            const int strStart = i;
            const QChar quote = ch;
            ++i;
            while (i < n) {
                if (text[i] == QLatin1Char('\\') && i + 1 < n) {
                    i += 2;
                    continue;
                }
                if (text[i] == quote) {
                    ++i;
                    break;
                }
                ++i;
            }
            setFormat(strStart, i - strStart, m_stringFormat);
            continue;
        }
        ++i;
    }

    setCurrentBlockState(inBlockComment ? 1 : 0);
}
