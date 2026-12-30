#ifndef CPP_SYNTAX_HIGHLIGHTER_H
#define CPP_SYNTAX_HIGHLIGHTER_H

#include <QSyntaxHighlighter>
#include <QTextCharFormat>
#include <QVector>
#include <QRegularExpression>

class CppSyntaxHighlighter : public QSyntaxHighlighter {
    Q_OBJECT
public:
    explicit CppSyntaxHighlighter(QTextDocument* parent);

protected:
    void highlightBlock(const QString& text) override;

private:
    struct Rule {
        QRegularExpression pattern;
        QTextCharFormat format;
        int captureGroup = 0;
    };

    QVector<Rule> m_rules;
    QTextCharFormat m_stringFormat;
    QTextCharFormat m_blockCommentFormat;
};

#endif // CPP_SYNTAX_HIGHLIGHTER_H
