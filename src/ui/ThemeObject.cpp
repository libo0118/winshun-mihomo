#include "ui/ThemeObject.h"

#include <algorithm>
#include <tuple>

namespace mh {

namespace {

auto themeTuple(const ThemeData& d)
{
    return std::tie(
        d.dark, d.rounded, d.rememberWindowSize, d.locale,
        d.cardRadius, d.controlRadius,
        d.background, d.layer, d.page, d.windowEdge, d.divider,
        d.text, d.subtext, d.faint, d.hover, d.pressed,
        d.control, d.controlHover, d.controlBorder, d.inputFocused,
        d.menuBackground, d.menuHover,
        d.accent, d.accentFill, d.accentText, d.danger);
}

} // namespace

ThemeObject::ThemeObject(QObject* parent)
    : QObject(parent)
{
}

void ThemeObject::update(const ThemeData& data)
{
    if (themeTuple(m_data) == themeTuple(data)) {
        return;
    }
    m_data = data;
    emit changed();
}

QColor ThemeObject::withAlpha(const QColor& color, qreal alpha) const
{
    QColor copy = color;
    const double factor = std::clamp(static_cast<double>(alpha), 0.0, 1.0);
    copy.setAlphaF(std::clamp(copy.alphaF() * factor, 0.0, 1.0));
    return copy;
}

QColor ThemeObject::surface() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF1D2026") : QStringLiteral("#FFFAFBFD"));
}

QColor ThemeObject::sidebarBackground() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF16181D") : QStringLiteral("#FFE4E7EC"));
}

QColor ThemeObject::cardSurface() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF262A32") : QStringLiteral("#FFF0F2F6"));
}

QColor ThemeObject::insetSurface() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF303540") : QStringLiteral("#FFE5E8EE"));
}

QColor ThemeObject::hairline() const
{
    return QColor(m_data.dark ? QStringLiteral("#14FFFFFF") : QStringLiteral("#17181B20"));
}

QColor ThemeObject::accentSoft() const
{
    return QColor(m_data.dark ? QStringLiteral("#294E8CFF") : QStringLiteral("#1C1D68F5"));
}

QColor ThemeObject::cardShadow() const
{
    return QColor(m_data.dark ? QStringLiteral("#38000000") : QStringLiteral("#100F172A"));
}

QColor ThemeObject::delayGood() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF22C55E") : QStringLiteral("#FF16A34A"));
}

QColor ThemeObject::delayWarn() const
{
    return QColor(m_data.dark ? QStringLiteral("#FFF59E0B") : QStringLiteral("#FFD97706"));
}

QColor ThemeObject::delayBad() const
{
    return QColor(m_data.dark ? QStringLiteral("#FFF87171") : QStringLiteral("#FFDC2626"));
}

QColor ThemeObject::softBorder() const
{
    return hairline();
}

QColor ThemeObject::tonalContainer() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF1D2026") : QStringLiteral("#FFFAFBFD"));
}

QColor ThemeObject::tonalBlob() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#1A1D68F5"));
    }
    return QColor(QStringLiteral("#244E8CFF"));
}

QColor ThemeObject::navActiveBg() const
{
    return hover();
}

QColor ThemeObject::successBg() const
{
    return QColor(m_data.dark ? QStringLiteral("#2422C55E") : QStringLiteral("#1A16A34A"));
}

QColor ThemeObject::successBorder() const
{
    return QColor(m_data.dark ? QStringLiteral("#4D22C55E") : QStringLiteral("#3D16A34A"));
}

QColor ThemeObject::successText() const
{
    return delayGood();
}

QColor ThemeObject::warningBg() const
{
    return QColor(m_data.dark ? QStringLiteral("#24F59E0B") : QStringLiteral("#1AD97706"));
}

QColor ThemeObject::warningBorder() const
{
    return QColor(m_data.dark ? QStringLiteral("#4DF59E0B") : QStringLiteral("#3DD97706"));
}

QColor ThemeObject::warningText() const
{
    return delayWarn();
}

QColor ThemeObject::infoBg() const
{
    return accentSoft();
}

QColor ThemeObject::infoBorder() const
{
    return QColor(m_data.dark ? QStringLiteral("#4D4E8CFF") : QStringLiteral("#3D1D68F5"));
}

QColor ThemeObject::infoText() const
{
    return accent();
}

QColor ThemeObject::activeCardBg() const
{
    return surface();
}

QColor ThemeObject::activeCardBorder() const
{
    return accent();
}

QColor ThemeObject::badgeNeutralBg() const
{
    return cardSurface();
}

QColor ThemeObject::badgeNeutralText() const
{
    return subtext();
}

QColor ThemeObject::chartUpload() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF4E8CFF") : QStringLiteral("#FF1D68F5"));
}

QColor ThemeObject::chartDownload() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF2DD4BF") : QStringLiteral("#FF0D9488"));
}

} // namespace mh
