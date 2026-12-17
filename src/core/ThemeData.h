#pragma once

#include <QColor>
#include <QJsonObject>
#include <QString>
#include <QtMath>

#include <algorithm>

namespace mh {

inline QString defaultPageBaseHex(bool dark)
{
    return dark ? QStringLiteral("#FF111317") : QStringLiteral("#FFECEEF2");
}

inline QString formatOpaqueHex(const QColor& color)
{
    QColor c = color.isValid() ? color : QColor(Qt::black);
    c.setAlpha(255);
    return c.name(QColor::HexArgb).toUpper();
}

inline QColor blendColors(const QColor& fg, const QColor& bg, double fgWeight)
{
    const QColor safeBg = bg.isValid() ? bg : QColor(Qt::black);
    if (!fg.isValid()) {
        QColor out = safeBg;
        out.setAlpha(255);
        return out;
    }
    const double w = std::clamp(fgWeight, 0.0, 1.0);
    const int r = std::clamp(qRound(fg.red() * w + safeBg.red() * (1.0 - w)), 0, 255);
    const int g = std::clamp(qRound(fg.green() * w + safeBg.green() * (1.0 - w)), 0, 255);
    const int b = std::clamp(qRound(fg.blue() * w + safeBg.blue() * (1.0 - w)), 0, 255);
    return QColor(r, g, b, 255);
}

inline QString blendOverOpaque(const QString& fgHex, const QString& bgHex)
{
    const QColor fg(fgHex);
    const QColor bg(bgHex);
    if (!fg.isValid()) {
        return formatOpaqueHex(bg);
    }
    if (fg.alpha() >= 255) {
        return formatOpaqueHex(fg);
    }
    return formatOpaqueHex(blendColors(fg, bg, static_cast<double>(fg.alpha()) / 255.0));
}

struct ThemeData {
    bool dark = true;
    bool rounded = true;
    bool rememberWindowSize = true;
    QString locale = QStringLiteral("zh");
    double cardRadius = 20.0;
    double controlRadius = 10.0;
    QString background = QStringLiteral("#FF111317");
    QString layer = QStringLiteral("#FF1D2026");
    QString page = QStringLiteral("#FF111317");
    QString windowEdge = QStringLiteral("#FF2A2E37");
    QString divider = QStringLiteral("#14FFFFFF");
    QString text = QStringLiteral("#FFECEFF4");
    QString subtext = QStringLiteral("#FF939AA6");
    QString faint = QStringLiteral("#FF68707D");
    QString hover = QStringLiteral("#0DFFFFFF");
    QString pressed = QStringLiteral("#1AFFFFFF");
    QString control = QStringLiteral("#FF262A32");
    QString controlHover = QStringLiteral("#FF303540");
    QString controlBorder = QStringLiteral("#14FFFFFF");
    QString inputFocused = QStringLiteral("#FF4E8CFF");
    QString menuBackground = QStringLiteral("#FF1D2026");
    QString menuHover = QStringLiteral("#0DFFFFFF");
    QString accent = QStringLiteral("#FF4E8CFF");
    QString accentFill = QStringLiteral("#FF4E8CFF");
    QString accentText = QStringLiteral("#FFFFFFFF");
    QString danger = QStringLiteral("#FFF87171");

    static ThemeData lightDefaults()
    {
        ThemeData t;
        t.dark = false;
        t.background = QStringLiteral("#FFECEEF2");
        t.layer = QStringLiteral("#FFFAFBFD");
        t.page = QStringLiteral("#FFECEEF2");
        t.windowEdge = QStringLiteral("#FFD5D9E2");
        t.divider = QStringLiteral("#17181B20");
        t.text = QStringLiteral("#FF181B20");
        t.subtext = QStringLiteral("#FF636B78");
        t.faint = QStringLiteral("#FF8C94A2");
        t.hover = QStringLiteral("#0C181B20");
        t.pressed = QStringLiteral("#16181B20");
        t.control = QStringLiteral("#FFF0F2F6");
        t.controlHover = QStringLiteral("#FFE5E8EE");
        t.controlBorder = QStringLiteral("#17181B20");
        t.inputFocused = QStringLiteral("#FF1D68F5");
        t.menuBackground = QStringLiteral("#FFFAFBFD");
        t.menuHover = QStringLiteral("#0C181B20");
        t.accent = QStringLiteral("#FF1D68F5");
        t.accentFill = QStringLiteral("#FF1D68F5");
        t.accentText = QStringLiteral("#FFFFFFFF");
        t.danger = QStringLiteral("#FFDC2626");
        return t;
    }

    static ThemeData fromAppearance(const QString& localeStr, const QString& themeStr, const QJsonObject& app)
    {
        const QJsonObject look = app.value(QStringLiteral("nativeLook")).toObject();
        const bool isDark = look.contains(QStringLiteral("dark"))
            ? look.value(QStringLiteral("dark")).toBool(true)
            : (themeStr != QLatin1String("light"));
        ThemeData t = isDark ? ThemeData{} : lightDefaults();
        t.dark = isDark;
        if (!localeStr.isEmpty()) {
            t.locale = localeStr;
        }
        if (app.contains(QStringLiteral("locale"))) {
            t.locale = app.value(QStringLiteral("locale")).toString(t.locale);
        }
        t.rememberWindowSize = app.value(QStringLiteral("rememberWindowSize")).toBool(true);
        if (look.isEmpty()) {
            const QString corners = app.value(QStringLiteral("corners")).toString();
            if (corners == QLatin1String("square")) {
                t.rounded = false;
                t.cardRadius = 0.0;
                t.controlRadius = 0.0;
            }
        } else {
            t.rounded = look.value(QStringLiteral("rounded")).toBool(true);
            t.cardRadius = t.rounded ? std::max(16.0, look.value(QStringLiteral("cardRadius")).toDouble(20.0)) : 0.0;
            t.controlRadius = t.rounded ? std::max(8.0, look.value(QStringLiteral("controlRadius")).toDouble(10.0)) : 0.0;
        }
        return t;
    }
};

} // namespace mh
