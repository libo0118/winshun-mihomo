#pragma once

#include <QColor>
#include <QJsonObject>
#include <QString>
#include <QtMath>

#include <algorithm>

namespace mh {

inline QString defaultPageBaseHex(bool dark)
{
    return dark ? QStringLiteral("#FF14161B") : QStringLiteral("#FFF5F7FB");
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
    double cardRadius = 14.0;
    double controlRadius = 8.0;
    QString background = QStringLiteral("#FF14161B");
    QString layer = QStringLiteral("#FF1D2027");
    QString page = QStringLiteral("#FF161920");
    QString windowEdge = QStringLiteral("#FF2E3340");
    QString divider = QStringLiteral("#FF2A2E38");
    QString text = QStringLiteral("#FFF1F3F9");
    QString subtext = QStringLiteral("#FFA1A8B8");
    QString faint = QStringLiteral("#FF6E768A");
    QString hover = QStringLiteral("#FF272B36");
    QString pressed = QStringLiteral("#FF313746");
    QString control = QStringLiteral("#FF222630");
    QString controlHover = QStringLiteral("#FF2C313F");
    QString controlBorder = QStringLiteral("#FF383E4F");
    QString inputFocused = QStringLiteral("#FF38BDF8");
    QString menuBackground = QStringLiteral("#FF1F232C");
    QString menuHover = QStringLiteral("#FF2D3342");
    QString accent = QStringLiteral("#FF38BDF8");
    QString accentFill = QStringLiteral("#FF2563EB");
    QString accentText = QStringLiteral("#FFFFFFFF");
    QString danger = QStringLiteral("#FFEF4444");

    static ThemeData lightDefaults()
    {
        ThemeData t;
        t.dark = false;
        t.background = QStringLiteral("#FFF3F6FB");
        t.layer = QStringLiteral("#FFFFFFFF");
        t.page = QStringLiteral("#FFF5F7FB");
        t.windowEdge = QStringLiteral("#FFD6DCE8");
        t.divider = QStringLiteral("#FFE4E9F2");
        t.text = QStringLiteral("#FF181C24");
        t.subtext = QStringLiteral("#FF5A6375");
        t.faint = QStringLiteral("#FF8A93A6");
        t.hover = QStringLiteral("#FFEBF0F8");
        t.pressed = QStringLiteral("#FFDFE6F2");
        t.control = QStringLiteral("#FFFFFFFF");
        t.controlHover = QStringLiteral("#FFF0F4FA");
        t.controlBorder = QStringLiteral("#FFD3DBE8");
        t.inputFocused = QStringLiteral("#FF2563EB");
        t.menuBackground = QStringLiteral("#FFFFFFFF");
        t.menuHover = QStringLiteral("#FFEDF2FA");
        t.accent = QStringLiteral("#FF2563EB");
        t.accentFill = QStringLiteral("#FF1D4ED8");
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
            t.cardRadius = t.rounded ? std::max(10.0, look.value(QStringLiteral("cardRadius")).toDouble(12.0)) : 0.0;
            t.controlRadius = t.rounded ? std::max(6.0, look.value(QStringLiteral("controlRadius")).toDouble(8.0)) : 0.0;
            auto pick = [&](const char* key, QString& dst) {
                const QString v = look.value(QLatin1String(key)).toString();
                if (v.startsWith(u'#') && (v.size() == 7 || v.size() == 9) && QColor(v).isValid()) {
                    dst = v;
                }
            };
            pick("background", t.background);
            pick("layer", t.layer);
            pick("page", t.page);
            pick("windowEdge", t.windowEdge);
            pick("divider", t.divider);
            pick("text", t.text);
            pick("subtext", t.subtext);
            pick("faint", t.faint);
            pick("hover", t.hover);
            pick("pressed", t.pressed);
            pick("control", t.control);
            pick("controlHover", t.controlHover);
            pick("controlBorder", t.controlBorder);
            pick("inputFocused", t.inputFocused);
            pick("menuBackground", t.menuBackground);
            pick("menuHover", t.menuHover);
            pick("accent", t.accent);
            pick("accentFill", t.accentFill);
            pick("accentText", t.accentText);
            pick("danger", t.danger);
        }

        t.page = blendOverOpaque(t.page, defaultPageBaseHex(t.dark));
        t.background = blendOverOpaque(t.background, t.page);
        t.layer = blendOverOpaque(t.layer, t.page);
        t.menuBackground = blendOverOpaque(t.menuBackground, t.layer);
        t.control = blendOverOpaque(t.control, t.layer);
        t.windowEdge = blendOverOpaque(t.windowEdge, t.page);
        t.divider = blendOverOpaque(t.divider, t.page);
        t.controlBorder = blendOverOpaque(t.controlBorder, t.page);
        t.hover = blendOverOpaque(t.hover, t.page);
        t.pressed = blendOverOpaque(t.pressed, t.page);
        t.controlHover = blendOverOpaque(t.controlHover, t.layer);
        t.menuHover = blendOverOpaque(t.menuHover, t.menuBackground);
        if (!t.dark) {
            const QColor pageColor(t.page);
            auto softenIntoPage = [&](QString& hex, int minLightness, double weight) {
                const QColor c(hex);
                if (c.isValid() && c.lightness() < minLightness) {
                    hex = formatOpaqueHex(blendColors(c, pageColor, weight));
                }
            };
            softenIntoPage(t.windowEdge, 150, 0.22);
            softenIntoPage(t.divider, 190, 0.10);
            softenIntoPage(t.controlBorder, 150, 0.22);
            softenIntoPage(t.hover, 210, 0.08);
            softenIntoPage(t.pressed, 195, 0.14);
            softenIntoPage(t.controlHover, 215, 0.07);
            softenIntoPage(t.menuHover, 210, 0.08);
        }
        return t;
    }
};

} // namespace mh
