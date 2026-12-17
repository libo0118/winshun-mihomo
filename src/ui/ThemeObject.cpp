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

QColor opaquePageColor(const ThemeData& d)
{
    return QColor(blendOverOpaque(d.page, defaultPageBaseHex(d.dark)));
}

QColor opaqueLayerColor(const ThemeData& d)
{
    return QColor(blendOverOpaque(d.layer, opaquePageColor(d).name(QColor::HexArgb)));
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
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFFFFFFF"));
    }
    return blendColors(QColor(QStringLiteral("#FFFFFFFF")), opaqueLayerColor(m_data), 0.06);
}

QColor ThemeObject::sidebarBackground() const
{
    const QColor pageColor = opaquePageColor(m_data);
    if (!m_data.dark) {
        return blendColors(QColor(QStringLiteral("#FFEEF2F9")), pageColor, 0.82);
    }
    return blendColors(QColor(QStringLiteral("#FF151820")), pageColor, 0.78);
}

QColor ThemeObject::cardSurface() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFF8FAFE"));
    }
    return blendColors(QColor(QStringLiteral("#FF242834")), opaqueLayerColor(m_data), 0.72);
}

QColor ThemeObject::softBorder() const
{
    const QColor pageColor = opaquePageColor(m_data);
    if (!m_data.dark) {
        return blendColors(QColor(QStringLiteral("#FF0F172A")), pageColor, 0.09);
    }
    return blendColors(QColor(QStringLiteral("#FFFFFFFF")), pageColor, 0.11);
}

QColor ThemeObject::tonalContainer() const
{
    if (!m_data.dark) {
        return blendColors(accent(), QColor(QStringLiteral("#FFE8F0FE")), 0.12);
    }
    const QColor warmCharcoal = blendColors(
        QColor(QStringLiteral("#FF2A2622")),
        opaqueLayerColor(m_data),
        0.58);
    return blendColors(accent(), warmCharcoal, 0.12);
}

QColor ThemeObject::tonalBlob() const
{
    if (!m_data.dark) {
        return blendColors(accent(), QColor(QStringLiteral("#FFDBEAFE")), 0.18);
    }
    const QColor baseTint = blendColors(accent(), tonalContainer(), 0.24);
    return blendColors(QColor(QStringLiteral("#FFD97706")), baseTint, 0.16);
}

QColor ThemeObject::navActiveBg() const
{
    if (!m_data.dark) {
        return blendColors(accent(), QColor(QStringLiteral("#FFE2ECFE")), 0.18);
    }
    return blendColors(accent(), sidebarBackground(), 0.22);
}

QColor ThemeObject::successBg() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFECFDF5"));
    }
    return blendColors(QColor(QStringLiteral("#FF10B981")), opaqueLayerColor(m_data), 0.18);
}

QColor ThemeObject::successBorder() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFA7F3D0"));
    }
    return blendColors(QColor(QStringLiteral("#FF34D399")), opaqueLayerColor(m_data), 0.44);
}

QColor ThemeObject::successText() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF6EE7B7") : QStringLiteral("#FF047857"));
}

QColor ThemeObject::warningBg() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFFEF3C7"));
    }
    return blendColors(QColor(QStringLiteral("#FFF59E0B")), opaqueLayerColor(m_data), 0.20);
}

QColor ThemeObject::warningBorder() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFF59E0B"));
    }
    return blendColors(QColor(QStringLiteral("#FFFBBF24")), opaqueLayerColor(m_data), 0.48);
}

QColor ThemeObject::warningText() const
{
    return QColor(m_data.dark ? QStringLiteral("#FFFCD34D") : QStringLiteral("#FF92400E"));
}

QColor ThemeObject::infoBg() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFDBEAFE"));
    }
    return blendColors(accent(), opaqueLayerColor(m_data), 0.20);
}

QColor ThemeObject::infoBorder() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FF93C5FD"));
    }
    return blendColors(accent(), opaqueLayerColor(m_data), 0.46);
}

QColor ThemeObject::infoText() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF93C5FD") : QStringLiteral("#FF1E40AF"));
}

QColor ThemeObject::activeCardBg() const
{
    if (!m_data.dark) {
        return blendColors(accent(), QColor(QStringLiteral("#FFFFFFFF")), 0.05);
    }
    return blendColors(accent(), surface(), 0.12);
}

QColor ThemeObject::activeCardBorder() const
{
    if (!m_data.dark) {
        return blendColors(accent(), QColor(QStringLiteral("#FF2563EB")), 0.50);
    }
    return blendColors(accent(), surface(), 0.80);
}

QColor ThemeObject::badgeNeutralBg() const
{
    if (!m_data.dark) {
        return QColor(QStringLiteral("#FFF1F5F9"));
    }
    return blendColors(QColor(QStringLiteral("#FFFFFFFF")), surface(), 0.09);
}

QColor ThemeObject::badgeNeutralText() const
{
    return QColor(m_data.dark ? QStringLiteral("#FFCBD5E1") : QStringLiteral("#FF475569"));
}

QColor ThemeObject::chartUpload() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF38BDF8") : QStringLiteral("#FF0284C7"));
}

QColor ThemeObject::chartDownload() const
{
    return QColor(m_data.dark ? QStringLiteral("#FF2DD4BF") : QStringLiteral("#FF0D9488"));
}

} // namespace mh
