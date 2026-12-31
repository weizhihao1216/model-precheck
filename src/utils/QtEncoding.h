#ifndef QT_ENCODING_H
#define QT_ENCODING_H

#include <QtCore/QString>
#include <QtCore/QByteArray>
#include <QtCore/QTextCodec>
#include <string>

// Qt 5.14 QString::fromStdString / toStdString use UTF-8; qUtf8 / qToUtf8 make the
// UTF-8 conversion explicit, and qDecodeLog handles mixed UTF-8 / GBK compiler logs.
// Project sources are compiled with /utf-8; internal std::string text is UTF-8.

#if defined(__cpp_char8_t)
inline QString qUtf8Literal(const char8_t* s) {
    return QString::fromUtf8(reinterpret_cast<const char*>(s));
}
#define Q_UTF8(str) qUtf8Literal(u8##str)
#else
#define Q_UTF8(str) QString::fromUtf8(u8##str)
#endif

inline QString qUtf8(const std::string& s) {
    return QString::fromUtf8(s.data(), static_cast<int>(s.size()));
}

inline std::string qToUtf8(const QString& s) {
    const QByteArray ba = s.toUtf8();
    return std::string(ba.constData(), static_cast<size_t>(ba.size()));
}

// For mixed logs (app UTF-8 + MSVC cl.exe system locale / GBK on Chinese Windows)
inline QString qDecodeLog(const std::string& s) {
    if (s.empty()) return QString();
    QTextCodec* utf8 = QTextCodec::codecForName("UTF-8");
    if (!utf8) return QString::fromLocal8Bit(s.data(), static_cast<int>(s.size()));

    QString out;
    out.reserve(static_cast<int>(s.size()));
    size_t start = 0;
    while (start < s.size()) {
        size_t nl = s.find('\n', start);
        const size_t end = (nl == std::string::npos) ? s.size() : (nl + 1);
        const char* segData = s.data() + start;
        const int segLen = static_cast<int>(end - start);

        QTextCodec::ConverterState state;
        QString decoded = utf8->toUnicode(segData, segLen, &state);
        if (state.invalidChars == 0 && state.remainingChars == 0) {
            out.append(decoded);
        } else {
            out.append(QString::fromLocal8Bit(segData, segLen));
        }
        start = end;
    }
    return out;
}

#endif // QT_ENCODING_H
