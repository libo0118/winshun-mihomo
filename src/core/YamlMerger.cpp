#include "core/YamlMerger.h"

#include <QRegularExpression>
#include <QSet>
#include <QStringList>

#include <algorithm>

namespace mh {
namespace {

QString yamlQuote(const QString& s)
{
    QString out;
    out.reserve(s.size() + 4);
    out.append(QLatin1Char('"'));
    for (const QChar ch : s) {
        if (ch == QLatin1Char('\\')) {
            out.append(QStringLiteral("\\\\"));
        } else if (ch == QLatin1Char('"')) {
            out.append(QStringLiteral("\\\""));
        } else if (ch == QLatin1Char('\n')) {
            out.append(QStringLiteral("\\n"));
        } else if (ch == QLatin1Char('\t')) {
            out.append(QStringLiteral("\\t"));
        } else if (ch != QLatin1Char('\r')) {
            out.append(ch);
        }
    }
    out.append(QLatin1Char('"'));
    return out;
}

QString normalizeNewlines(QString text)
{
    if (text.startsWith(QChar(0xFEFF))) {
        text.remove(0, 1);
    }
    text.replace(QStringLiteral("\r\n"), QStringLiteral("\n"));
    text.replace(QLatin1Char('\r'), QLatin1Char('\n'));
    return text;
}

QString normalizeMode(const QString& raw)
{
    const QString s = raw.trimmed().toLower();
    if (s == QLatin1String("rule") || s == QLatin1String("global") || s == QLatin1String("direct")) {
        return s;
    }
    return QStringLiteral("rule");
}

QString normalizeStack(const QString& raw)
{
    const QString s = raw.trimmed().toLower();
    if (s == QLatin1String("mixed") || s == QLatin1String("gvisor") || s == QLatin1String("system")) {
        return s;
    }
    return QStringLiteral("mixed");
}

int normalizePort(int port, int fallback)
{
    return (port >= 1 && port <= 65535) ? port : fallback;
}

bool isIpv4Literal(const QString& host)
{
    static const QRegularExpression kIpv4(
        QStringLiteral("^((25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)\\.){3}(25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)$"));
    return kIpv4.match(host.trimmed()).hasMatch();
}

QStringList dedupNonEmpty(const QStringList& list)
{
    QStringList out;
    QSet<QString> seen;
    out.reserve(list.size());
    for (const QString& item : list) {
        const QString t = item.trimmed();
        if (!t.isEmpty() && !seen.contains(t)) {
            seen.insert(t);
            out.append(t);
        }
    }
    return out;
}

QStringList effectiveExcludeCidrs(const RuntimeConfigRequest& req, bool includeRelayHost)
{
    QStringList list;
    if (includeRelayHost && isIpv4Literal(req.relayHost)) {
        list.append(req.relayHost.trimmed() + QStringLiteral("/32"));
    }
    if (!req.excludeCidrs.isEmpty()) {
        list.append(req.excludeCidrs);
    } else if (req.easytierCoexist) {
        list.append(AdaptiveSettings::defaults().excludeCidrs);
    }
    return dedupNonEmpty(list);
}

QStringList effectiveBypassProcesses(const RuntimeConfigRequest& req)
{
    if (!req.bypassProcesses.isEmpty()) {
        return dedupNonEmpty(req.bypassProcesses);
    }
    if (req.easytierCoexist) {
        return dedupNonEmpty(AdaptiveSettings::defaults().bypassProcesses);
    }
    return {};
}

QStringList effectiveFakeIpFilters(const RuntimeConfigRequest& req)
{
    if (!req.fakeIpFilters.isEmpty()) {
        return dedupNonEmpty(req.fakeIpFilters);
    }
    if (req.easytierCoexist) {
        return dedupNonEmpty(AdaptiveSettings::defaults().fakeIpFilters);
    }
    return {};
}

QStringList buildBypassRules(const RuntimeConfigRequest& req, bool includeRelayHost)
{
    QStringList rules;
    const QStringList procs = effectiveBypassProcesses(req);
    for (const QString& proc : procs) {
        rules.append(QStringLiteral("PROCESS-NAME,%1,DIRECT").arg(proc));
    }

    const QStringList cidrs = effectiveExcludeCidrs(req, includeRelayHost);
    for (const QString& cidr : cidrs) {
        const QString ruleType = cidr.contains(QLatin1Char(':'))
            ? QStringLiteral("IP-CIDR6")
            : QStringLiteral("IP-CIDR");
        rules.append(QStringLiteral("%1,%2,DIRECT,no-resolve").arg(ruleType, cidr));
    }
    return dedupNonEmpty(rules);
}

QString buildDnsBlock(const QStringList& fakeIpFilters)
{
    QStringList lines;
    lines << QStringLiteral("dns:");
    lines << QStringLiteral("  enable: true");
    lines << QStringLiteral("  listen: \"127.0.0.1:1053\"");
    lines << QStringLiteral("  ipv6: false");
    lines << QStringLiteral("  enhanced-mode: fake-ip");
    lines << QStringLiteral("  fake-ip-range: \"198.18.0.1/16\"");
    lines << QStringLiteral("  default-nameserver:");
    lines << QStringLiteral("    - \"223.5.5.5\"");
    lines << QStringLiteral("    - \"119.29.29.29\"");
    lines << QStringLiteral("  nameserver:");
    lines << QStringLiteral("    - \"223.5.5.5\"");
    lines << QStringLiteral("    - \"119.29.29.29\"");
    if (!fakeIpFilters.isEmpty()) {
        lines << QStringLiteral("  fake-ip-filter:");
        for (const QString& f : fakeIpFilters) {
            lines << QStringLiteral("    - %1").arg(yamlQuote(f));
        }
    }
    return lines.join(QLatin1Char('\n'));
}

QString buildTunBlock(bool enableTun, const QString& tunStack, const QStringList& excludeCidrs)
{
    QStringList lines;
    lines << QStringLiteral("tun:");
    lines << QStringLiteral("  enable: %1").arg(enableTun ? QStringLiteral("true") : QStringLiteral("false"));
    lines << QStringLiteral("  stack: %1").arg(normalizeStack(tunStack));
    lines << QStringLiteral("  auto-route: true");
    lines << QStringLiteral("  auto-detect-interface: true");
    lines << QStringLiteral("  strict-route: false");
    lines << QStringLiteral("  dns-hijack:");
    lines << QStringLiteral("    - \"any:53\"");
    lines << QStringLiteral("    - \"tcp://any:53\"");
    if (!excludeCidrs.isEmpty()) {
        lines << QStringLiteral("  route-exclude-address:");
        for (const QString& cidr : excludeCidrs) {
            lines << QStringLiteral("    - %1").arg(yamlQuote(cidr));
        }
    }
    return lines.join(QLatin1Char('\n'));
}

qsizetype leadingIndent(const QString& line)
{
    qsizetype i = 0;
    while (i < line.size() && line.at(i) == QLatin1Char(' ')) {
        ++i;
    }
    return i;
}

// Returns the column-0 YAML mapping key name if `line` starts a top-level key, else empty.
QString extractTopLevelKey(const QString& line)
{
    if (line.isEmpty()) {
        return {};
    }
    const QChar first = line.at(0);
    if (first == QLatin1Char(' ') || first == QLatin1Char('\t')
        || first == QLatin1Char('#') || first == QLatin1Char('-')) {
        return {};
    }
    if (line == QLatin1String("---") || line == QLatin1String("...")) {
        return {};
    }
    const qsizetype colon = line.indexOf(QLatin1Char(':'));
    if (colon <= 0) {
        return {};
    }
    QString key = line.left(colon).trimmed();
    if ((key.startsWith(QLatin1Char('"')) && key.endsWith(QLatin1Char('"')))
        || (key.startsWith(QLatin1Char('\'')) && key.endsWith(QLatin1Char('\'')))) {
        key = key.mid(1, key.size() - 2);
    }
    return key;
}

QSet<QString> collectTopLevelKeys(const QString& yamlText)
{
    QSet<QString> keys;
    const QStringList lines = normalizeNewlines(yamlText).split(QLatin1Char('\n'));
    for (const QString& line : lines) {
        const QString key = extractTopLevelKey(line);
        if (!key.isEmpty()) {
            keys.insert(key.toLower());
        }
    }
    return keys;
}

QString unquoteYamlScalar(const QString& raw)
{
    QString s = raw.trimmed();
    if (s.size() >= 2
        && ((s.startsWith(QLatin1Char('"')) && s.endsWith(QLatin1Char('"')))
            || (s.startsWith(QLatin1Char('\'')) && s.endsWith(QLatin1Char('\''))))) {
        s = s.mid(1, s.size() - 2);
    }
    return s;
}

QStringList parseInlineYamlArray(const QString& afterColon)
{
    QString s = afterColon.trimmed();
    const qsizetype hashPos = s.indexOf(QLatin1String(" #"));
    if (hashPos >= 0) {
        s = s.left(hashPos).trimmed();
    }
    if (!s.startsWith(QLatin1Char('[')) || !s.endsWith(QLatin1Char(']'))) {
        return {};
    }
    const QString inner = s.mid(1, s.size() - 2).trimmed();
    if (inner.isEmpty()) {
        return {};
    }
    QStringList items;
    QString cur;
    QChar quoteChar;
    for (qsizetype i = 0; i < inner.size(); ++i) {
        const QChar c = inner.at(i);
        if (!quoteChar.isNull()) {
            if (c == quoteChar && (i == 0 || inner.at(i - 1) != QLatin1Char('\\'))) {
                quoteChar = QChar();
            } else {
                cur.append(c);
            }
        } else {
            if (c == QLatin1Char('"') || c == QLatin1Char('\'')) {
                quoteChar = c;
            } else if (c == QLatin1Char(',')) {
                const QString item = cur.trimmed();
                if (!item.isEmpty()) {
                    items.append(item);
                }
                cur.clear();
            } else {
                cur.append(c);
            }
        }
    }
    const QString tail = cur.trimmed();
    if (!tail.isEmpty()) {
        items.append(tail);
    }
    return items;
}

QStringList ensureFakeIpFiltersInDnsSection(const QStringList& dnsSectionLines, const QStringList& requiredFilters)
{
    if (dnsSectionLines.isEmpty() || requiredFilters.isEmpty()) {
        return dnsSectionLines;
    }

    qsizetype filterKeyIdx = -1;
    qsizetype childIndent = 2;
    for (qsizetype i = 1; i < dnsSectionLines.size(); ++i) {
        const QString& line = dnsSectionLines.at(i);
        const QString trimmed = line.trimmed();
        if (trimmed.isEmpty() || trimmed.startsWith(QLatin1Char('#'))) {
            continue;
        }
        const qsizetype ind = leadingIndent(line);
        if (ind > 0 && childIndent == 2) {
            childIndent = ind;
        }
        if (trimmed.startsWith(QLatin1String("fake-ip-filter:"))) {
            filterKeyIdx = i;
            childIndent = std::max<qsizetype>(2, ind);
            break;
        }
    }

    QStringList out = dnsSectionLines;
    const QString keyIndentStr(childIndent, QLatin1Char(' '));

    if (filterKeyIdx < 0) {
        while (out.size() > 1 && out.last().trimmed().isEmpty()) {
            out.removeLast();
        }
        const QString itemIndentStr(childIndent + 2, QLatin1Char(' '));
        out.append(keyIndentStr + QStringLiteral("fake-ip-filter:"));
        for (const QString& f : requiredFilters) {
            out.append(itemIndentStr + QStringLiteral("- ") + yamlQuote(f));
        }
        return out;
    }

    const QString keyLine = out.at(filterKeyIdx);
    const qsizetype colon = keyLine.indexOf(QLatin1Char(':'));
    const QString afterColon = (colon >= 0) ? keyLine.mid(colon + 1).trimmed() : QString();

    if (afterColon.startsWith(QLatin1Char('['))) {
        const QStringList existing = parseInlineYamlArray(afterColon);
        QStringList merged = existing;
        QSet<QString> seen;
        for (const QString& e : existing) {
            seen.insert(e.trimmed().toLower());
        }
        for (const QString& f : requiredFilters) {
            if (!seen.contains(f.toLower())) {
                seen.insert(f.toLower());
                merged.append(f);
            }
        }
        const QString itemIndentStr(childIndent + 2, QLatin1Char(' '));
        out[filterKeyIdx] = keyIndentStr + QStringLiteral("fake-ip-filter:");
        qsizetype insertPos = filterKeyIdx + 1;
        for (const QString& item : merged) {
            out.insert(insertPos++, itemIndentStr + QStringLiteral("- ") + yamlQuote(item));
        }
        return out;
    }

    // Block list under fake-ip-filter:
    QSet<QString> existing;
    qsizetype itemIndent = childIndent + 2;
    bool foundItemIndent = false;
    for (qsizetype i = filterKeyIdx + 1; i < out.size(); ++i) {
        const QString& line = out.at(i);
        const QString trimmed = line.trimmed();
        if (trimmed.isEmpty() || trimmed.startsWith(QLatin1Char('#'))) {
            continue;
        }
        const qsizetype ind = leadingIndent(line);
        if (ind < childIndent || (ind == childIndent && !trimmed.startsWith(QLatin1Char('-')))) {
            break;
        }
        if (trimmed.startsWith(QLatin1String("- "))) {
            if (!foundItemIndent) {
                itemIndent = ind;
                foundItemIndent = true;
            }
            existing.insert(unquoteYamlScalar(trimmed.mid(2)).toLower());
        }
    }

    const QString itemIndentStr(itemIndent, QLatin1Char(' '));
    QStringList toInsert;
    for (const QString& f : requiredFilters) {
        if (!existing.contains(f.toLower())) {
            toInsert.append(itemIndentStr + QStringLiteral("- ") + yamlQuote(f));
        }
    }
    qsizetype pos = filterKeyIdx + 1;
    for (const QString& ins : toInsert) {
        out.insert(pos++, ins);
    }
    return out;
}

QStringList prependRulesInRulesSection(const QStringList& rulesSectionLines, const QStringList& bypassRules)
{
    if (rulesSectionLines.isEmpty() || bypassRules.isEmpty()) {
        return rulesSectionLines;
    }

    QStringList out = rulesSectionLines;
    const QString firstLine = out.at(0);
    const qsizetype colon = firstLine.indexOf(QLatin1Char(':'));
    const QString afterColon = (colon >= 0) ? firstLine.mid(colon + 1).trimmed() : QString();

    if (afterColon.startsWith(QLatin1Char('['))) {
        const QStringList existing = parseInlineYamlArray(afterColon);
        QSet<QString> seen;
        QStringList rebuilt;
        rebuilt.append(QStringLiteral("rules:"));
        for (const QString& r : bypassRules) {
            if (!seen.contains(r.toLower())) {
                seen.insert(r.toLower());
                rebuilt.append(QStringLiteral("  - ") + yamlQuote(r));
            }
        }
        for (const QString& e : existing) {
            if (!seen.contains(e.toLower())) {
                seen.insert(e.toLower());
                rebuilt.append(QStringLiteral("  - ") + yamlQuote(e));
            }
        }
        for (qsizetype i = 1; i < out.size(); ++i) {
            rebuilt.append(out.at(i));
        }
        return rebuilt;
    }

    QSet<QString> existing;
    qsizetype itemIndent = 2;
    bool foundItemIndent = false;
    for (qsizetype i = 1; i < out.size(); ++i) {
        const QString& line = out.at(i);
        const QString trimmed = line.trimmed();
        if (trimmed.isEmpty() || trimmed.startsWith(QLatin1Char('#'))) {
            continue;
        }
        if (trimmed.startsWith(QLatin1String("- "))) {
            if (!foundItemIndent) {
                itemIndent = leadingIndent(line);
                foundItemIndent = true;
            }
            existing.insert(unquoteYamlScalar(trimmed.mid(2)).toLower());
        }
    }

    const QString itemIndentStr(itemIndent, QLatin1Char(' '));
    qsizetype insertPos = 1;
    for (const QString& r : bypassRules) {
        if (!existing.contains(r.toLower())) {
            out.insert(insertPos++, itemIndentStr + QStringLiteral("- ") + yamlQuote(r));
        }
    }
    return out;
}

} // namespace

QString generateL2RelayConfig(const RuntimeConfigRequest& req)
{
    const int mixedPort = normalizePort(req.mixedPort, 7890);
    const QString controller = req.controllerListen.trimmed().isEmpty()
        ? QStringLiteral("127.0.0.1:19090")
        : req.controllerListen.trimmed();
    const QString mode = normalizeMode(req.mode);
    const QString relayHost = req.relayHost.trimmed().isEmpty()
        ? QStringLiteral("127.0.0.1")
        : req.relayHost.trimmed();
    const int relayPort = normalizePort(req.relayPort, 7890);

    const QStringList excludeCidrs = effectiveExcludeCidrs(req, true);
    const QStringList fakeIpFilters = effectiveFakeIpFilters(req);
    const QStringList bypassRules = buildBypassRules(req, true);

    QStringList out;
    out << QStringLiteral("# Generated by WinShun Mihomo Plugin (L2 LAN Side-Router TUN Relay)");
    out << QStringLiteral("mixed-port: %1").arg(mixedPort);
    out << QStringLiteral("allow-lan: %1").arg(req.allowLan ? QStringLiteral("true") : QStringLiteral("false"));
    out << QStringLiteral("mode: %1").arg(mode);
    out << QStringLiteral("log-level: info");
    out << QStringLiteral("ipv6: false");
    out << QStringLiteral("external-controller: %1").arg(yamlQuote(controller));
    out << QStringLiteral("secret: %1").arg(yamlQuote(req.controllerSecret));
    out << QStringLiteral("find-process-mode: strict");
    out << QString();
    out << buildDnsBlock(fakeIpFilters);
    out << QString();
    out << buildTunBlock(req.enableTun, req.tunStack, excludeCidrs);
    out << QString();
    out << QStringLiteral("proxies:");
    out << QStringLiteral("  - name: \"side-router\"");
    out << QStringLiteral("    type: http");
    out << QStringLiteral("    server: %1").arg(yamlQuote(relayHost));
    out << QStringLiteral("    port: %1").arg(relayPort);
    out << QString();
    out << QStringLiteral("proxy-groups:");
    out << QStringLiteral("  - name: \"PROXY\"");
    out << QStringLiteral("    type: select");
    out << QStringLiteral("    proxies:");
    out << QStringLiteral("      - \"side-router\"");
    out << QStringLiteral("      - \"DIRECT\"");
    out << QString();
    out << QStringLiteral("rules:");
    for (const QString& rule : bypassRules) {
        out << QStringLiteral("  - %1").arg(yamlQuote(rule));
    }
    if (!excludeCidrs.contains(QStringLiteral("127.0.0.0/8"))) {
        out << QStringLiteral("  - \"IP-CIDR,127.0.0.0/8,DIRECT,no-resolve\"");
    }
    out << QStringLiteral("  - \"MATCH,PROXY\"");

    const QString customYaml = normalizeNewlines(req.customOverrideYaml).trimmed();
    if (!customYaml.isEmpty()) {
        out << QString();
        out << QStringLiteral("# Custom Override YAML");
        out << customYaml;
    }

    return out.join(QLatin1Char('\n')) + QLatin1Char('\n');
}

QString mergeL3RuntimeConfig(const QString& baseProfileYaml, const RuntimeConfigRequest& req)
{
    const int mixedPort = normalizePort(req.mixedPort, 7890);
    const QString controller = req.controllerListen.trimmed().isEmpty()
        ? QStringLiteral("127.0.0.1:19090")
        : req.controllerListen.trimmed();
    const QString mode = normalizeMode(req.mode);
    const QStringList excludeCidrs = effectiveExcludeCidrs(req, false);
    const QStringList fakeIpFilters = effectiveFakeIpFilters(req);
    const QStringList bypassRules = buildBypassRules(req, false);

    static const QSet<QString> kManagedKeys = {
        QStringLiteral("port"),
        QStringLiteral("socks-port"),
        QStringLiteral("redir-port"),
        QStringLiteral("tproxy-port"),
        QStringLiteral("mixed-port"),
        QStringLiteral("allow-lan"),
        QStringLiteral("bind-address"),
        QStringLiteral("mode"),
        QStringLiteral("log-level"),
        QStringLiteral("external-controller"),
        QStringLiteral("external-controller-tls"),
        QStringLiteral("secret"),
        QStringLiteral("find-process-mode"),
        QStringLiteral("tun"),
    };

    const QString customYaml = normalizeNewlines(req.customOverrideYaml).trimmed();
    const QSet<QString> customKeys = customYaml.isEmpty() ? QSet<QString>{} : collectTopLevelKeys(customYaml);

    struct TopSection {
        QString keyLower; // empty for preamble comments
        QStringList lines;
    };

    const QString normalizedBase = normalizeNewlines(baseProfileYaml);
    const QStringList baseLines = normalizedBase.split(QLatin1Char('\n'));

    QList<TopSection> sections;
    TopSection current;
    for (const QString& line : baseLines) {
        const QString key = extractTopLevelKey(line);
        if (!key.isEmpty()) {
            if (!current.lines.isEmpty()) {
                sections.append(std::move(current));
                current = TopSection{};
            }
            current.keyLower = key.toLower();
            current.lines.append(line);
        } else {
            current.lines.append(line);
        }
    }
    if (!current.lines.isEmpty()) {
        sections.append(std::move(current));
    }

    bool hasDns = false;
    bool hasRules = false;
    QStringList keptBody;

    for (TopSection& sec : sections) {
        if (!sec.keyLower.isEmpty()) {
            if (kManagedKeys.contains(sec.keyLower) || customKeys.contains(sec.keyLower)) {
                continue;
            }
        }
        if (sec.keyLower == QLatin1String("dns")) {
            hasDns = true;
            if (req.easytierCoexist && !fakeIpFilters.isEmpty()) {
                sec.lines = ensureFakeIpFiltersInDnsSection(sec.lines, fakeIpFilters);
            }
        } else if (sec.keyLower == QLatin1String("rules")) {
            hasRules = true;
            if (!bypassRules.isEmpty()) {
                sec.lines = prependRulesInRulesSection(sec.lines, bypassRules);
            }
        }

        // Trim trailing empty lines within section for clean spacing
        while (!sec.lines.isEmpty() && sec.lines.last().trimmed().isEmpty()) {
            sec.lines.removeLast();
        }
        if (!sec.lines.isEmpty()) {
            if (!keptBody.isEmpty()) {
                keptBody.append(QString());
            }
            keptBody.append(sec.lines);
        }
    }

    QStringList out;
    out << QStringLiteral("# Generated by WinShun Mihomo Plugin (L3 Runtime Merged Config)");
    if (!customKeys.contains(QStringLiteral("mixed-port"))) {
        out << QStringLiteral("mixed-port: %1").arg(mixedPort);
    }
    if (!customKeys.contains(QStringLiteral("allow-lan"))) {
        out << QStringLiteral("allow-lan: %1").arg(req.allowLan ? QStringLiteral("true") : QStringLiteral("false"));
    }
    if (!customKeys.contains(QStringLiteral("mode"))) {
        out << QStringLiteral("mode: %1").arg(mode);
    }
    if (!customKeys.contains(QStringLiteral("log-level"))) {
        out << QStringLiteral("log-level: info");
    }
    if (!customKeys.contains(QStringLiteral("external-controller"))) {
        out << QStringLiteral("external-controller: %1").arg(yamlQuote(controller));
    }
    if (!customKeys.contains(QStringLiteral("secret"))) {
        out << QStringLiteral("secret: %1").arg(yamlQuote(req.controllerSecret));
    }
    if (!customKeys.contains(QStringLiteral("find-process-mode"))) {
        out << QStringLiteral("find-process-mode: strict");
    }

    if (!hasDns && !customKeys.contains(QStringLiteral("dns"))) {
        out << QString();
        out << buildDnsBlock(fakeIpFilters);
    }

    if (!customKeys.contains(QStringLiteral("tun"))) {
        out << QString();
        out << buildTunBlock(req.enableTun, req.tunStack, excludeCidrs);
    }

    if (!keptBody.isEmpty()) {
        out << QString();
        out.append(keptBody);
    }

    if (!hasRules && !customKeys.contains(QStringLiteral("rules"))) {
        out << QString();
        out << QStringLiteral("rules:");
        for (const QString& r : bypassRules) {
            out << QStringLiteral("  - %1").arg(yamlQuote(r));
        }
        out << QStringLiteral("  - \"MATCH,DIRECT\"");
    }

    if (!customYaml.isEmpty()) {
        out << QString();
        out << QStringLiteral("# Custom Override YAML");
        out << customYaml;
    }

    return out.join(QLatin1Char('\n')) + QLatin1Char('\n');
}

int countProxiesInYaml(const QString& yamlText)
{
    const QStringList lines = normalizeNewlines(yamlText).split(QLatin1Char('\n'));
    bool inProxies = false;
    qsizetype itemIndent = -1;
    int count = 0;

    for (const QString& line : lines) {
        const QString topKey = extractTopLevelKey(line);
        if (!topKey.isEmpty()) {
            if (inProxies) {
                break;
            }
            if (topKey.compare(QStringLiteral("proxies"), Qt::CaseInsensitive) == 0) {
                const qsizetype colon = line.indexOf(QLatin1Char(':'));
                const QString afterColon = (colon >= 0) ? line.mid(colon + 1).trimmed() : QString();
                if (afterColon.startsWith(QLatin1Char('['))) {
                    const qsizetype closeIdx = afterColon.lastIndexOf(QLatin1Char(']'));
                    if (closeIdx <= 1) {
                        return 0;
                    }
                    const QString inner = afterColon.mid(1, closeIdx - 1).trimmed();
                    if (inner.isEmpty()) {
                        return 0;
                    }
                    // Count top-level flow items in inline proxies list
                    int depth = 0;
                    int items = 1;
                    for (const QChar c : inner) {
                        if (c == QLatin1Char('{') || c == QLatin1Char('[')) {
                            ++depth;
                        } else if (c == QLatin1Char('}') || c == QLatin1Char(']')) {
                            --depth;
                        } else if (c == QLatin1Char(',') && depth == 0) {
                            ++items;
                        }
                    }
                    return items;
                }
                inProxies = true;
            }
            continue;
        }

        if (!inProxies) {
            continue;
        }
        const QString trimmed = line.trimmed();
        if (trimmed.isEmpty() || trimmed.startsWith(QLatin1Char('#'))) {
            continue;
        }
        if (trimmed.startsWith(QLatin1String("- ")) || trimmed == QLatin1String("-")) {
            const qsizetype ind = leadingIndent(line);
            if (itemIndent < 0) {
                itemIndent = ind;
            }
            if (ind == itemIndent) {
                ++count;
            }
        }
    }
    return count;
}

QString buildDefaultTemplateProfileYaml()
{
    return QStringLiteral(
        "# WinShun Mihomo Default Local Profile Template\n"
        "mixed-port: 7890\n"
        "allow-lan: false\n"
        "mode: rule\n"
        "log-level: info\n"
        "\n"
        "proxies: []\n"
        "\n"
        "proxy-groups:\n"
        "  - name: \"PROXY\"\n"
        "    type: select\n"
        "    proxies:\n"
        "      - \"DIRECT\"\n"
        "      - \"REJECT\"\n"
        "\n"
        "rules:\n"
        "  - \"IP-CIDR,127.0.0.0/8,DIRECT,no-resolve\"\n"
        "  - \"IP-CIDR,192.168.0.0/16,DIRECT,no-resolve\"\n"
        "  - \"IP-CIDR,10.0.0.0/8,DIRECT,no-resolve\"\n"
        "  - \"IP-CIDR,172.16.0.0/12,DIRECT,no-resolve\"\n"
        "  - \"MATCH,PROXY\"\n");
}

} // namespace mh
