#include "ui/AppController.h"

#include "core/SystemProxy.h"
#include "core/YamlMerger.h"
#include "protocol/Protocol.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QHash>
#include <QIcon>
#include <QJsonDocument>
#include <QMetaObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QStyleHints>
#include <QTimer>
#include <QUrl>
#include <QUuid>

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>

#include <algorithm>
#include <unordered_map>
#include <utility>
#include <vector>

namespace mh {

namespace {

constexpr int kHistoryCapacity = 30;
constexpr int kVisiblePollIntervalMs = 2000;
constexpr qint64 kSelfTransitionGuardMs = 3000;

bool detectHardwareAccelerated()
{
    const QString backend = qEnvironmentVariable("QT_QUICK_BACKEND").trimmed();
    if (backend.compare(QLatin1String("software"), Qt::CaseInsensitive) == 0) {
        return false;
    }
    const QString qpa = qEnvironmentVariable("QT_QPA_PLATFORM").trimmed();
    if (qpa.compare(QLatin1String("offscreen"), Qt::CaseInsensitive) == 0) {
        return false;
    }
    return QGuiApplication::platformName().compare(QLatin1String("offscreen"), Qt::CaseInsensitive) != 0;
}

struct WorkerControllerState {
    AdaptiveSettings adaptive = AdaptiveSettings::defaults();
    QString overrideMode = QStringLiteral("auto");
    QString selectedProfileId;
    QString activeProfilePath;
    QString dataDir;
    QString runtimeDir;
    QString controllerSecret;

    QString appliedTier = QStringLiteral("disabled");
    QString appliedConfigKind = QStringLiteral("none");
    QString appliedSignature;
    bool sysProxyOwnedByPlugin = false;
    bool forceReloadCore = false;

    qint64 lastSelfTransitionMs = 0;
    bool evalQueued = false;
    bool evalQueuedNotify = false;
    bool evalQueuedForce = false;
    int pollCounter = 0;
};

std::mutex g_workerStateMutex;
std::unordered_map<const AppController*, WorkerControllerState> g_workerStates;

WorkerControllerState copyWorkerState(const AppController* ctrl)
{
    std::lock_guard<std::mutex> lock(g_workerStateMutex);
    auto it = g_workerStates.find(ctrl);
    return it != g_workerStates.end() ? it->second : WorkerControllerState{};
}

template <typename Fn>
void mutateWorkerState(const AppController* ctrl, Fn&& fn)
{
    std::lock_guard<std::mutex> lock(g_workerStateMutex);
    fn(g_workerStates[ctrl]);
}

void eraseWorkerState(const AppController* ctrl)
{
    std::lock_guard<std::mutex> lock(g_workerStateMutex);
    g_workerStates.erase(ctrl);
}

bool isWindowsPlatform()
{
    return QGuiApplication::platformName().compare(QLatin1String("windows"), Qt::CaseInsensitive) == 0;
}

bool isCurrentProcessElevated()
{
    HANDLE token = nullptr;
    if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
        return false;
    }
    TOKEN_ELEVATION elevation{};
    DWORD returned = 0;
    const BOOL ok = ::GetTokenInformation(token, TokenElevation, &elevation, sizeof(elevation), &returned);
    ::CloseHandle(token);
    return ok && elevation.TokenIsElevated != 0;
}

void applyWindowChrome(QWindow* window, const ThemeData& theme)
{
    if (!window || !isWindowsPlatform()) {
        return;
    }
    const HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd) {
        return;
    }
    using DwmSetAttrFn = HRESULT(WINAPI*)(HWND, DWORD, LPCVOID, DWORD);
    static const DwmSetAttrFn dwmSetAttr = []() -> DwmSetAttrFn {
        HMODULE mod = ::GetModuleHandleW(L"dwmapi.dll");
        if (!mod) {
            mod = ::LoadLibraryW(L"dwmapi.dll");
        }
        return mod ? reinterpret_cast<DwmSetAttrFn>(::GetProcAddress(mod, "DwmSetWindowAttribute")) : nullptr;
    }();
    if (!dwmSetAttr) {
        return;
    }
    const BOOL dark = theme.dark ? TRUE : FALSE;
    dwmSetAttr(hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &dark, sizeof(dark));
    const DWORD corner = theme.rounded ? 2 /* DWMWCP_ROUND */ : 1 /* DWMWCP_DONOTROUND */;
    dwmSetAttr(hwnd, 33 /* DWMWA_WINDOW_CORNER_PREFERENCE */, &corner, sizeof(corner));
}

void trimProcessWorkingSet()
{
    ::SetProcessWorkingSetSizeEx(::GetCurrentProcess(), static_cast<SIZE_T>(-1), static_cast<SIZE_T>(-1), 0);
}

ThemeData standaloneThemeFromSystem()
{
    const auto* hints = QGuiApplication::styleHints();
    const bool isDark = hints && hints->colorScheme() == Qt::ColorScheme::Dark;
    return isDark ? ThemeData{} : ThemeData::lightDefaults();
}

bool matchesKeywords(const QString& haystack, const QString& filterText)
{
    const QString trimmed = filterText.trimmed();
    if (trimmed.isEmpty()) {
        return true;
    }
    static const QRegularExpression kWhitespace(QStringLiteral("\\s+"));
    const QStringList tokens = trimmed.split(kWhitespace, Qt::SkipEmptyParts);
    for (const QString& token : tokens) {
        if (!haystack.contains(token, Qt::CaseInsensitive)) {
            return false;
        }
    }
    return true;
}

QString normalizeMac(const QString& raw)
{
    QString hex;
    hex.reserve(12);
    for (const QChar ch : raw.trimmed()) {
        if ((ch >= QLatin1Char('0') && ch <= QLatin1Char('9'))
            || (ch >= QLatin1Char('a') && ch <= QLatin1Char('f'))
            || (ch >= QLatin1Char('A') && ch <= QLatin1Char('F'))) {
            hex.append(ch.toUpper());
        }
    }
    if (hex.size() != 12) {
        return {};
    }
    return QStringLiteral("%1:%2:%3:%4:%5:%6")
        .arg(hex.mid(0, 2), hex.mid(2, 2), hex.mid(4, 2),
             hex.mid(6, 2), hex.mid(8, 2), hex.mid(10, 2));
}

QString normalizeProxyMode(const QString& raw)
{
    const QString low = raw.trimmed().toLower();
    if (low == QLatin1String("global") || low == QLatin1String("direct") || low == QLatin1String("rule")) {
        return low;
    }
    return QStringLiteral("rule");
}

QString proxyModeDisplayName(const QString& mode)
{
    if (mode == QLatin1String("global")) {
        return QStringLiteral("全局");
    }
    if (mode == QLatin1String("direct")) {
        return QStringLiteral("直连");
    }
    return QStringLiteral("规则");
}

QString formatProfileTimestamp(const QString& isoUtc)
{
    const QString trimmed = isoUtc.trimmed();
    if (trimmed.isEmpty()) {
        return QStringLiteral("未更新");
    }
    const QDateTime dt = QDateTime::fromString(trimmed, Qt::ISODate);
    return dt.isValid() ? dt.toLocalTime().toString(QStringLiteral("yyyy-MM-dd HH:mm")) : trimmed;
}

double computeUsedPercent(const SubscriptionUsage& usage)
{
    if (!usage.valid || usage.totalBytes == 0) {
        return 0.0;
    }
    const quint64 used = usage.uploadBytes + usage.downloadBytes;
    return std::clamp((static_cast<double>(used) * 100.0) / static_cast<double>(usage.totalBytes), 0.0, 100.0);
}

QString formatUsageText(const ProfileEntry& profile)
{
    const SubscriptionUsage& u = profile.usage;
    if (u.valid && u.totalBytes > 0) {
        return QStringLiteral("%1 / %2")
            .arg(formatHumanBytes(u.uploadBytes + u.downloadBytes), formatHumanBytes(u.totalBytes));
    }
    if (u.valid && (u.uploadBytes > 0 || u.downloadBytes > 0)) {
        return QStringLiteral("已用 %1").arg(formatHumanBytes(u.uploadBytes + u.downloadBytes));
    }
    return profile.sourceType == QLatin1String("remote")
        ? QStringLiteral("无流量统计")
        : QStringLiteral("本地配置文件");
}

QString formatExpireText(const SubscriptionUsage& usage)
{
    if (!usage.valid) {
        return QStringLiteral("--");
    }
    if (usage.expireEpoch <= 0) {
        return QStringLiteral("长期有效");
    }
    const qint64 diffSec = usage.expireEpoch - QDateTime::currentSecsSinceEpoch();
    if (diffSec <= 0) {
        return QStringLiteral("已过期");
    }
    return QStringLiteral("剩余 %1 天").arg((diffSec + 86399) / 86400);
}

QString buildRuntimeSignature(
    const AdaptiveDecision& decision,
    const AdaptiveSettings& adaptive,
    const QString& profileId,
    const QString& profilePath)
{
    if (!decision.needLocalCore && !decision.needSystemProxy) {
        return QStringLiteral("standby|%1|%2").arg(decision.tier, decision.activeAnchorHost);
    }
    if (!decision.needLocalCore && decision.needSystemProxy) {
        const QString server = !decision.systemProxyServer.isEmpty()
            ? decision.systemProxyServer
            : QStringLiteral("%1:%2").arg(decision.activeAnchorHost).arg(decision.activeAnchorPort > 0 ? decision.activeAnchorPort : 7890);
        return QStringLiteral("sysproxy|%1").arg(server);
    }
    if (decision.coreConfigKind == QLatin1String("l2_relay")) {
        return QStringLiteral("l2_relay|%1:%2|mp=%3|ap=%4|lan=%5|stack=%6|et=%7|ex=%8|bp=%9|fi=%10|ov=%11")
            .arg(decision.activeAnchorHost)
            .arg(decision.activeAnchorPort > 0 ? decision.activeAnchorPort : 7890)
            .arg(adaptive.mixedPort)
            .arg(adaptive.apiPort)
            .arg(adaptive.allowLan ? 1 : 0)
            .arg(adaptive.tunStack)
            .arg(adaptive.easytierCoexist ? 1 : 0)
            .arg(adaptive.excludeCidrs.join(QLatin1Char(',')))
            .arg(adaptive.bypassProcesses.join(QLatin1Char(',')))
            .arg(adaptive.fakeIpFilters.join(QLatin1Char(',')))
            .arg(qHash(adaptive.customOverrideYaml));
    }

    const QFileInfo fi(profilePath);
    const qint64 mtime = fi.exists() ? fi.lastModified().toMSecsSinceEpoch() : 0;
    const qint64 fsize = fi.exists() ? fi.size() : 0;
    return QStringLiteral("l3_full|%1|%2|%3|tun=%4|sys=%5|mp=%6|ap=%7|lan=%8|stack=%9|et=%10|ex=%11|bp=%12|fi=%13|ov=%14")
        .arg(profileId)
        .arg(mtime)
        .arg(fsize)
        .arg(decision.needTun ? 1 : 0)
        .arg(decision.needSystemProxy ? 1 : 0)
        .arg(adaptive.mixedPort)
        .arg(adaptive.apiPort)
        .arg(adaptive.allowLan ? 1 : 0)
        .arg(adaptive.tunStack)
        .arg(adaptive.easytierCoexist ? 1 : 0)
        .arg(adaptive.excludeCidrs.join(QLatin1Char(',')))
        .arg(adaptive.bypassProcesses.join(QLatin1Char(',')))
        .arg(adaptive.fakeIpFilters.join(QLatin1Char(',')))
        .arg(qHash(adaptive.customOverrideYaml));
}

RuntimeConfigRequest makeRuntimeConfigRequest(
    const AdaptiveDecision& decision,
    const AdaptiveSettings& adaptive,
    const QString& secret)
{
    RuntimeConfigRequest req;
    req.kind = decision.coreConfigKind == QLatin1String("l2_relay")
        ? QStringLiteral("l2_relay")
        : QStringLiteral("l3_full");
    req.relayHost = decision.activeAnchorHost;
    req.relayPort = decision.activeAnchorPort > 0 ? decision.activeAnchorPort : 7890;
    req.controllerListen = QStringLiteral("127.0.0.1:%1").arg(adaptive.apiPort);
    req.controllerSecret = secret;
    req.mixedPort = adaptive.mixedPort;
    req.allowLan = adaptive.allowLan;
    req.mode = normalizeProxyMode(adaptive.proxyMode);
    req.enableTun = decision.needTun;
    req.tunStack = adaptive.tunStack;
    req.easytierCoexist = adaptive.easytierCoexist;
    req.excludeCidrs = adaptive.excludeCidrs;
    req.bypassProcesses = adaptive.bypassProcesses;
    req.fakeIpFilters = adaptive.fakeIpFilters;
    req.customOverrideYaml = adaptive.customOverrideYaml;
    return req;
}

bool writeUtf8Atomic(const QString& filePath, const QString& content, QString* outError = nullptr)
{
    const QFileInfo fi(filePath);
    QDir().mkpath(fi.absolutePath());
    QSaveFile file(filePath);
    if (!file.open(QIODevice::WriteOnly)) {
        if (outError) {
            *outError = QStringLiteral("无法打开文件写入: %1").arg(filePath);
        }
        return false;
    }
    const QByteArray bytes = content.toUtf8();
    if (file.write(bytes) != bytes.size() || !file.commit()) {
        if (outError) {
            *outError = QStringLiteral("写入文件失败: %1").arg(filePath);
        }
        return false;
    }
    return true;
}

QString readUtf8File(const QString& filePath, QString* outError = nullptr)
{
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) {
        if (outError) {
            *outError = QStringLiteral("无法读取文件: %1").arg(filePath);
        }
        return {};
    }
    return QString::fromUtf8(file.readAll());
}

QString encodeNodeActionId(const QString& groupName, const QString& nodeName)
{
    return QStringLiteral("select-node:%1/%2").arg(
        QString::fromLatin1(QUrl::toPercentEncoding(groupName)),
        QString::fromLatin1(QUrl::toPercentEncoding(nodeName)));
}

struct GatewayEndpointInfo {
    bool valid = false;
    QString name;
    QString host;
    int apiPort = 9090;
    QString apiSecret;
};

GatewayEndpointInfo resolveGatewayEndpoint(
    const AdaptiveSettings& adaptive,
    const AdaptiveDecision& decision,
    const NetworkEnvironmentSnapshot& netEnv)
{
    GatewayEndpointInfo info;
    const QString activeHost = decision.activeAnchorHost.trimmed();
    if (!activeHost.isEmpty()) {
        const SideRouterAnchor* matched = nullptr;
        for (const SideRouterAnchor& a : adaptive.sideRouters) {
            if (a.host.trimmed() == activeHost) {
                if (a.enabled) {
                    matched = &a;
                    break;
                }
                if (!matched) {
                    matched = &a;
                }
            }
        }
        info.valid = true;
        info.host = activeHost;
        if (matched) {
            info.name = matched->name.trimmed().isEmpty() ? activeHost : matched->name.trimmed();
            info.apiPort = matched->apiPort > 0 ? matched->apiPort : 9090;
            info.apiSecret = matched->apiSecret;
            return info;
        }
        info.name = decision.activeAnchorName.trimmed().isEmpty() ? activeHost : decision.activeAnchorName.trimmed();
        for (const SideRouterProbeResult& pr : netEnv.probes) {
            if (pr.host.trimmed() == activeHost && pr.apiPort > 0) {
                info.apiPort = pr.apiPort;
                break;
            }
        }
        return info;
    }

    for (const SideRouterProbeResult& pr : netEnv.probes) {
        if (!pr.sameSubnet || (!pr.proxyReachable && !pr.apiReachable)) {
            continue;
        }
        for (const SideRouterAnchor& a : adaptive.sideRouters) {
            if (a.enabled && a.host.trimmed() == pr.host.trimmed()) {
                info.valid = true;
                info.host = a.host.trimmed();
                info.name = a.name.trimmed().isEmpty() ? info.host : a.name.trimmed();
                info.apiPort = a.apiPort > 0 ? a.apiPort : (pr.apiPort > 0 ? pr.apiPort : 9090);
                info.apiSecret = a.apiSecret;
                return info;
            }
        }
    }
    return info;
}

QString formatGatewayApiError(const GatewayEndpointInfo& gw, int statusCode, const QString& rawError)
{
    if (statusCode == 401) {
        return QStringLiteral("旁路由 API (%1:%2) 返回 401 未授权，请在「智能自适应」中填写该旁路由的 API Secret")
            .arg(gw.host)
            .arg(gw.apiPort);
    }
    if (statusCode > 0) {
        return QStringLiteral("旁路由 API (%1:%2) 返回 HTTP %3%4")
            .arg(gw.host)
            .arg(gw.apiPort)
            .arg(statusCode)
            .arg(rawError.trimmed().isEmpty() ? QString() : QStringLiteral("：%1").arg(rawError.trimmed()));
    }
    const QString detail = rawError.trimmed().isEmpty()
        ? QStringLiteral("连接超时或控制器端口未开放")
        : rawError.trimmed();
    return QStringLiteral("无法连接旁路由 API (%1:%2)：%3").arg(gw.host).arg(gw.apiPort).arg(detail);
}

bool decodeNodeActionId(const QString& itemId, QString* outGroup, QString* outNode)
{
    if (!itemId.startsWith(QLatin1String("select-node:"))) {
        return false;
    }
    const QString rest = itemId.mid(12);
    const qsizetype slash = rest.indexOf(QLatin1Char('/'));
    if (slash <= 0 || slash + 1 >= rest.size()) {
        return false;
    }
    if (outGroup) {
        *outGroup = QUrl::fromPercentEncoding(rest.left(slash).toLatin1());
    }
    if (outNode) {
        *outNode = QUrl::fromPercentEncoding(rest.mid(slash + 1).toLatin1());
    }
    return true;
}

} // namespace

AppController::AppController(
    Protocol* protocol,
    QString dataDir,
    bool standaloneMode,
    QObject* parent)
    : QObject(parent)
    , m_protocol(protocol)
    , m_dataDir(std::move(dataDir))
    , m_standaloneMode(standaloneMode)
    , m_hardwareAccelerated(detectHardwareAccelerated())
    , m_isElevated(isCurrentProcessElevated())
    , m_theme(new ThemeObject(this))
    , m_profileModel(new ProfileListModel(this))
    , m_proxyGroupModel(new ProxyGroupListModel(this))
    , m_proxyNodeModel(new ProxyNodeListModel(this))
    , m_connectionModel(new ConnectionListModel(this))
    , m_logModel(new LogListModel(this))
    , m_pollTimer(new QTimer(this))
    , m_netDebounceTimer(new QTimer(this))
    , m_netPeriodicTimer(new QTimer(this))
    , m_uiReleaseTimer(new QTimer(this))
{
    m_upHistory.reserve(kHistoryCapacity);
    m_downHistory.reserve(kHistoryCapacity);
    for (int i = 0; i < kHistoryCapacity; ++i) {
        m_upHistory.append(0.0);
        m_downHistory.append(0.0);
    }

    m_controllerSecret = QUuid::createUuid().toString(QUuid::WithoutBraces);
    m_api.configure(QStringLiteral("127.0.0.1"), m_adaptive.apiPort, m_controllerSecret);

    const QPointer<AppController> self(this);
    m_process.setLogCallback([self](const QString& level, const QString& line) {
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(self.data(), [self, level, line]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            self->appendLogLine(level, QStringLiteral("mihomo"), line);
        }, Qt::QueuedConnection);
    });

    m_uiReleaseTimer->setSingleShot(true);
    m_uiReleaseTimer->setInterval(1500);
    connect(m_uiReleaseTimer, &QTimer::timeout, this, &AppController::releaseWindowResources);

    m_netWatcher = std::make_unique<NetworkChangeWatcher>();
    m_netDebounceTimer->setSingleShot(true);
    connect(m_netDebounceTimer, &QTimer::timeout, this, [this]() {
        if (!m_shuttingDown && m_adaptive.enabled && m_adaptiveOverride == QLatin1String("auto")) {
            evaluateAdaptiveAsync(true, false);
        }
    });

    m_netPeriodicTimer->setInterval(60000);
    connect(m_netPeriodicTimer, &QTimer::timeout, this, [this]() {
        if (!m_shuttingDown && m_adaptive.enabled && m_adaptiveOverride == QLatin1String("auto")) {
            evaluateAdaptiveAsync(true, false);
        }
    });

    m_pollTimer->setInterval(kVisiblePollIntervalMs);
    connect(m_pollTimer, &QTimer::timeout, this, [this]() {
        if (m_shuttingDown || !m_window || !m_window->isVisible()) {
            if (m_pollTimer && m_pollTimer->isActive()) {
                m_pollTimer->stop();
            }
            return;
        }
        pollTelemetryAsync();
    });

    startWorker();

    if (m_protocol) {
        connect(m_protocol, &Protocol::requested, this,
            [this](const QJsonValue& id, const QString& method, const QJsonObject& params) {
                handleMessage(id, method, params, true);
            });
        connect(m_protocol, &Protocol::notified, this,
            [this](const QString& method, const QJsonObject& params) {
                handleMessage(QJsonValue{}, method, params, false);
            });
        connect(m_protocol, &Protocol::closed, this, [this]() {
            beginShutdown();
            QCoreApplication::quit();
        });
    } else if (m_standaloneMode) {
        if (m_dataDir.trimmed().isEmpty()) {
            m_dataDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
        }
        m_theme->update(standaloneThemeFromSystem());
        if (auto* hints = QGuiApplication::styleHints()) {
            connect(hints, &QStyleHints::colorSchemeChanged, this, [this]() {
                m_theme->update(standaloneThemeFromSystem());
                if (m_window) {
                    applyWindowChrome(m_window.data(), m_theme->data());
                }
            });
        }
        locateCoreBinary();
        loadAllState();
        emit settingsChanged();
        emit adaptiveChanged();
        emit runtimeChanged();
        m_initialized = true;
        startShowTriggerWatch();
        syncNetworkWatcherState();

        if (m_process.executableExists()) {
            enqueueTask([this, self]() {
                if (m_workerStop.load(std::memory_order_acquire)) {
                    return;
                }
                const QString ver = m_process.queryCoreVersion();
                if (m_workerStop.load(std::memory_order_acquire) || ver.isEmpty()) {
                    return;
                }
                QMetaObject::invokeMethod(this, [self, ver]() {
                    if (!self || self->m_shuttingDown) {
                        return;
                    }
                    self->m_coreVersionText = ver;
                    emit self->runtimeChanged();
                }, Qt::QueuedConnection);
            }, false);
        }

        if (m_autoStartAdaptive && m_adaptive.enabled) {
            evaluateAdaptiveAsync(false, false);
        }
        showWindow();
    }
}

AppController::~AppController()
{
    beginShutdown();
}

// ============================================================================
// Property Getters
// ============================================================================

bool AppController::proxyActive() const
{
    return m_coreRunning
        || m_sysProxyActive
        || m_decision.tier == QLatin1String("l1_gateway_standby");
}

QString AppController::heroAddressText() const
{
    if (m_decision.tier == QLatin1String("l1_gateway_standby")) {
        if (!m_decision.activeAnchorHost.isEmpty()) {
            return m_decision.activeAnchorHost;
        }
        const QString gw = activeGatewayText();
        return gw == QLatin1String("--") ? QStringLiteral("旁路由透明代理") : gw;
    }
    if (m_decision.tier == QLatin1String("l2_lan_relay_tun")) {
        if (!m_decision.activeAnchorHost.isEmpty()) {
            const int port = m_decision.activeAnchorPort > 0 ? m_decision.activeAnchorPort : 7890;
            return QStringLiteral("%1:%2").arg(m_decision.activeAnchorHost).arg(port);
        }
        return QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    }
    if (m_decision.tier == QLatin1String("l2_lan_system_proxy")) {
        if (!m_decision.systemProxyServer.isEmpty()) {
            return m_decision.systemProxyServer;
        }
        if (!m_decision.activeAnchorHost.isEmpty()) {
            const int port = m_decision.activeAnchorPort > 0 ? m_decision.activeAnchorPort : 7890;
            return QStringLiteral("%1:%2").arg(m_decision.activeAnchorHost).arg(port);
        }
    }
    if (m_coreRunning) {
        return QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    }
    if (m_sysProxyActive) {
        return QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    }
    return QStringLiteral("已待机");
}

QString AppController::heroSubtitleText() const
{
    const QString anchor = !m_decision.activeAnchorName.isEmpty()
        ? m_decision.activeAnchorName
        : m_decision.activeAnchorHost;

    if (m_decision.tier == QLatin1String("l1_gateway_standby")) {
        return anchor.isEmpty()
            ? QStringLiteral("透明旁路由网关直通")
            : QStringLiteral("%1 · 透明网关直通").arg(anchor);
    }
    if (m_decision.tier == QLatin1String("l2_lan_relay_tun")) {
        return anchor.isEmpty()
            ? QStringLiteral("同网段旁路由 · 轻量 TUN 接力")
            : QStringLiteral("%1 · 轻量 TUN 接力").arg(anchor);
    }
    if (m_decision.tier == QLatin1String("l2_lan_system_proxy")) {
        return anchor.isEmpty()
            ? QStringLiteral("同网段旁路由 · 系统代理")
            : QStringLiteral("%1 · 系统代理").arg(anchor);
    }
    if (m_decision.tier == QLatin1String("l2_lan_standby")) {
        return anchor.isEmpty()
            ? QStringLiteral("同网段旁路由 · 待机")
            : QStringLiteral("%1 · 内网待机").arg(anchor);
    }
    if (m_coreRunning) {
        QString profileName;
        for (const ProfileEntry& p : m_profiles) {
            if (p.id == m_selectedProfileId) {
                profileName = p.name;
                break;
            }
        }
        const QString suffix = m_tunActive ? QStringLiteral("本机 TUN 接管") : QStringLiteral("本地混合端口");
        return profileName.isEmpty() ? suffix : QStringLiteral("%1 · %2").arg(profileName, suffix);
    }
    return m_decision.reason.isEmpty() ? QStringLiteral("内核未运行") : m_decision.reason;
}

QString AppController::uptimeText() const
{
    if (m_coreRunning) {
        const qint64 started = m_process.startedAtEpochMs();
        if (started > 0) {
            const qint64 secs = std::max<qint64>(0, (QDateTime::currentMSecsSinceEpoch() - started) / 1000);
            const qint64 days = secs / 86400;
            const qint64 hours = (secs % 86400) / 3600;
            const qint64 mins = (secs % 3600) / 60;
            const qint64 rem = secs % 60;
            if (days > 0) {
                return QStringLiteral("%1d %2:%3:%4")
                    .arg(days)
                    .arg(hours, 2, 10, QLatin1Char('0'))
                    .arg(mins, 2, 10, QLatin1Char('0'))
                    .arg(rem, 2, 10, QLatin1Char('0'));
            }
            return QStringLiteral("%1:%2:%3")
                .arg(hours, 2, 10, QLatin1Char('0'))
                .arg(mins, 2, 10, QLatin1Char('0'))
                .arg(rem, 2, 10, QLatin1Char('0'));
        }
    }
    if (m_decision.tier == QLatin1String("l1_gateway_standby")) {
        return QStringLiteral("旁路由托管");
    }
    if (m_decision.tier == QLatin1String("l2_lan_system_proxy")) {
        return QStringLiteral("系统代理中");
    }
    return QStringLiteral("00:00:00");
}

QString AppController::intranetIp() const
{
    for (const PhysicalInterfaceInfo& iface : m_lastNetEnv.interfaces) {
        if (iface.isDefaultRoute && !iface.localIpv4.isEmpty()) {
            return iface.localIpv4;
        }
    }
    for (const PhysicalInterfaceInfo& iface : m_lastNetEnv.interfaces) {
        if (!iface.localIpv4.isEmpty()) {
            return iface.localIpv4;
        }
    }
    return QStringLiteral("--");
}

QString AppController::activeGatewayText() const
{
    for (const PhysicalInterfaceInfo& iface : m_lastNetEnv.interfaces) {
        if (iface.isDefaultRoute && !iface.gatewayIpv4.isEmpty()) {
            return iface.gatewayIpv4;
        }
    }
    for (const PhysicalInterfaceInfo& iface : m_lastNetEnv.interfaces) {
        if (!iface.gatewayIpv4.isEmpty()) {
            return iface.gatewayIpv4;
        }
    }
    return QStringLiteral("--");
}

QVariantMap AppController::selectedProfileSummary() const
{
    const ProfileEntry* target = nullptr;
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == m_selectedProfileId) {
            target = &p;
            break;
        }
    }
    if (!target && !m_profiles.isEmpty()) {
        target = &m_profiles.first();
    }
    if (!target) {
        return {
            {QStringLiteral("hasProfile"), false},
            {QStringLiteral("id"), QString()},
            {QStringLiteral("name"), QStringLiteral("未导入配置")},
            {QStringLiteral("sourceType"), QStringLiteral("none")},
            {QStringLiteral("subscriptionUrl"), QString()},
            {QStringLiteral("lastUpdated"), QStringLiteral("--")},
            {QStringLiteral("proxyCount"), 0},
            {QStringLiteral("usedPercent"), 0.0},
            {QStringLiteral("usageText"), QStringLiteral("请导入订阅或本地 YAML")},
            {QStringLiteral("expireText"), QStringLiteral("--")},
            {QStringLiteral("lastError"), QString()},
            {QStringLiteral("validUsage"), false},
        };
    }

    return {
        {QStringLiteral("hasProfile"), true},
        {QStringLiteral("id"), target->id},
        {QStringLiteral("name"), target->name},
        {QStringLiteral("sourceType"), target->sourceType},
        {QStringLiteral("subscriptionUrl"), target->subscriptionUrl},
        {QStringLiteral("lastUpdated"), formatProfileTimestamp(target->lastUpdatedUtc)},
        {QStringLiteral("proxyCount"), target->proxyCount},
        {QStringLiteral("usedPercent"), computeUsedPercent(target->usage)},
        {QStringLiteral("usageText"), formatUsageText(*target)},
        {QStringLiteral("expireText"), formatExpireText(target->usage)},
        {QStringLiteral("lastError"), target->lastError},
        {QStringLiteral("validUsage"), target->usage.valid},
    };
}

void AppController::setActiveTab(int tabIndex)
{
    const int clamped = qBound(0, tabIndex, 4);
    if (m_activeTab == clamped) {
        return;
    }
    if (m_dialogOpen) {
        setDialogOpen(false);
    }
    m_activeTab = clamped;
    emit activeTabChanged();

    if (m_window && m_window->isVisible() && (clamped == 0 || clamped == 1 || clamped == 3)) {
        if (clamped == 0 || clamped == 1) {
            mutateWorkerState(this, [](WorkerControllerState& st) {
                st.pollCounter = 0;
            });
        }
        pollTelemetryAsync();
    }
}

void AppController::setToolsSubpage(const QString& subpage)
{
    const QString norm = subpage.trimmed().toLower();
    const QString clean = (norm == QLatin1String("adaptive")
        || norm == QLatin1String("network")
        || norm == QLatin1String("logs"))
        ? norm
        : QString();
    if (m_toolsSubpage == clean) {
        return;
    }
    m_toolsSubpage = clean;
    emit toolsSubpageChanged();
}

void AppController::openPage(int tabIndex, const QString& subpage)
{
    const int clamped = qBound(0, tabIndex, 4);
    if (clamped == 4) {
        setToolsSubpage(subpage);
    }
    setActiveTab(clamped);
    emit navigateTabRequested(m_activeTab);
}

void AppController::startLocalCoreNow()
{
    setAdaptiveOverride(QStringLiteral("force_local"));
}

void AppController::setConnectionFilter(const QString& filter)
{
    if (m_connectionFilter == filter) {
        return;
    }
    m_connectionFilter = filter;
    rebuildFilteredConnections();
    emit connectionsChanged();
}

bool AppController::hasGatewaySource() const
{
    return resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv).valid;
}

QString AppController::gatewaySourceLabel() const
{
    const GatewayEndpointInfo gw = resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv);
    return gw.valid ? gw.name : QString();
}

QString AppController::localSourceLabel() const
{
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == m_selectedProfileId) {
            return p.name;
        }
    }
    if (!m_profiles.isEmpty()) {
        return m_profiles.first().name;
    }
    return {};
}

QString AppController::proxySourceText() const
{
    if (m_effectiveProxySource == QLatin1String("gateway")) {
        const GatewayEndpointInfo gw = resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv);
        if (!gw.valid) {
            return QStringLiteral("旁路由不可达");
        }
        if (!m_gatewayApiError.isEmpty()) {
            return QStringLiteral("旁路由连接异常");
        }
        if (m_gatewayProxyGroups.isEmpty()) {
            return QStringLiteral("旁路由 · %1（加载中）").arg(gw.name);
        }
        return QStringLiteral("旁路由实时 · %1").arg(gw.name);
    }
    if (m_effectiveProxySource == QLatin1String("local_live")) {
        return QStringLiteral("本机核心实时");
    }
    if (m_effectiveProxySource == QLatin1String("local_preview")) {
        return QStringLiteral("订阅预览（内核待机）");
    }
    return QStringLiteral("暂无可用节点源");
}

bool AppController::proxyInteractive() const
{
    if (m_effectiveProxySource == QLatin1String("local_live")) {
        return true;
    }
    if (m_effectiveProxySource == QLatin1String("gateway")) {
        return m_gatewayApiError.isEmpty() && !m_gatewayProxyGroups.isEmpty();
    }
    return false;
}

QString AppController::proxyApiError() const
{
    if (m_effectiveProxySource == QLatin1String("gateway")) {
        if (!hasGatewaySource()) {
            return QStringLiteral("当前网络未检测到可达的旁路由网关");
        }
        return m_gatewayApiError;
    }
    if (m_effectiveProxySource == QLatin1String("local_live")) {
        return m_localApiError;
    }
    return {};
}

// ============================================================================
// Worker Thread & Lifecycle
// ============================================================================

void AppController::startWorker()
{
    m_workerStop.store(false, std::memory_order_release);
    m_workerThread = std::thread([this]() {
        for (;;) {
            std::function<void()> task;
            {
                std::unique_lock<std::mutex> lock(m_workerMutex);
                m_workerCv.wait(lock, [this]() {
                    return m_workerStop.load(std::memory_order_acquire) || !m_workerQueue.empty();
                });
                if (m_workerStop.load(std::memory_order_acquire)) {
                    break;
                }
                task = std::move(m_workerQueue.front());
                m_workerQueue.pop_front();
            }
            if (task) {
                task();
            }
        }
    });
}

void AppController::stopWorker()
{
    m_workerStop.store(true, std::memory_order_release);
    {
        std::lock_guard<std::mutex> lock(m_workerMutex);
        m_workerQueue.clear();
    }
    m_workerCv.notify_all();
    if (m_workerThread.joinable()) {
        m_workerThread.join();
    }
}

void AppController::enqueueTask(std::function<void()> task, bool trackBusy)
{
    if (m_shuttingDown || m_workerStop.load(std::memory_order_acquire)) {
        return;
    }
    if (trackBusy) {
        beginTask();
    }
    {
        std::lock_guard<std::mutex> lock(m_workerMutex);
        m_workerQueue.push_back(std::move(task));
    }
    m_workerCv.notify_one();
}

void AppController::beginTask()
{
    const bool wasBusy = busy();
    ++m_pendingTasks;
    if (!wasBusy && busy()) {
        emit busyChanged();
    }
}

void AppController::endTask()
{
    if (m_pendingTasks > 0) {
        const bool wasBusy = busy();
        --m_pendingTasks;
        if (wasBusy && !busy()) {
            emit busyChanged();
        }
    }
}

void AppController::beginShutdown()
{
    if (!m_shuttingDown) {
        m_shuttingDown = true;
        emit shuttingDownChanged();
    }
    if (m_shutdownDone) {
        return;
    }
    m_shutdownDone = true;

    if (m_uiReleaseTimer && m_uiReleaseTimer->isActive()) {
        m_uiReleaseTimer->stop();
    }
    if (m_netDebounceTimer && m_netDebounceTimer->isActive()) {
        m_netDebounceTimer->stop();
    }
    if (m_netPeriodicTimer && m_netPeriodicTimer->isActive()) {
        m_netPeriodicTimer->stop();
    }
    if (m_pollTimer && m_pollTimer->isActive()) {
        m_pollTimer->stop();
    }
    if (m_netWatcher) {
        m_netWatcher->stop();
    }
    stopShowTriggerWatch();
    stopWorker();

    if (m_process.isRunning()) {
        m_process.stop();
    }
    m_coreRunning = false;
    m_tunActive = false;

    const bool ownedSysProxy = m_sysProxyOwnedByPlugin || copyWorkerState(this).sysProxyOwnedByPlugin;
    if (ownedSysProxy) {
        clearSystemProxy();
        m_sysProxyOwnedByPlugin = false;
        m_sysProxyActive = false;
    }

    eraseWorkerState(this);

    if (m_window) {
        m_window->hide();
    }
    m_engine.reset();
    m_window = nullptr;
}

bool AppController::ensureWindow()
{
    if (m_shuttingDown) {
        return false;
    }
    if (m_window) {
        return true;
    }
    QGuiApplication::setQuitOnLastWindowClosed(m_standaloneMode);
    m_engine = std::make_unique<QQmlApplicationEngine>(this);
    const QString hostQmlDir = qEnvironmentVariable("WS_QT_QML_DIR");
    if (!hostQmlDir.isEmpty()) {
        m_engine->addImportPath(hostQmlDir);
    }
    m_engine->rootContext()->setContextProperty(QStringLiteral("controller"), this);
    m_engine->rootContext()->setContextProperty(QStringLiteral("theme"), m_theme);
    m_engine->load(QUrl(QStringLiteral("qrc:/mh/qml/MainWindow.qml")));
    if (m_engine->rootObjects().isEmpty()) {
        if (m_protocol) {
            m_protocol->log(QStringLiteral("error"), QStringLiteral("Failed to load Mihomo MainWindow.qml"));
        }
        m_engine.reset();
        return false;
    }
    m_window = qobject_cast<QQuickWindow*>(m_engine->rootObjects().first());
    if (!m_window) {
        m_engine.reset();
        return false;
    }
    m_window->setIcon(QIcon(QStringLiteral(":/mh/icon.png")));
    applyWindowChrome(m_window.data(), m_theme->data());
    return true;
}

void AppController::showWindow()
{
    if (m_uiReleaseTimer && m_uiReleaseTimer->isActive()) {
        m_uiReleaseTimer->stop();
    }
    if (m_pollTimer) {
        m_pollTimer->setInterval(kVisiblePollIntervalMs);
        if (!m_pollTimer->isActive()) {
            m_pollTimer->start();
        }
    }
    if (!ensureWindow()) {
        return;
    }
    applyWindowChrome(m_window.data(), m_theme->data());
    m_window->showNormal();
    if (isWindowsPlatform()) {
        if (const HWND hwnd = reinterpret_cast<HWND>(m_window->winId())) {
            ::SetForegroundWindow(hwnd);
        }
        m_window->raise();
        m_window->requestActivate();
    }
    mutateWorkerState(this, [](WorkerControllerState& st) {
        st.pollCounter = 0;
    });
    pollTelemetryAsync();
}

void AppController::hideWindow()
{
    if (m_dialogOpen) {
        setDialogOpen(false);
    }
    if (m_window) {
        m_window->hide();
    }
    if (m_pollTimer && m_pollTimer->isActive()) {
        m_pollTimer->stop();
    }
    if (!m_standaloneMode && !m_shuttingDown && m_uiReleaseTimer) {
        m_uiReleaseTimer->start();
    }
}

void AppController::releaseWindowResources()
{
    if (m_shuttingDown || m_standaloneMode) {
        return;
    }
    if (m_window && m_window->isVisible()) {
        return;
    }
    if (m_dialogOpen) {
        setDialogOpen(false);
    }
    m_window = nullptr;
    if (m_engine) {
        m_engine->collectGarbage();
        m_engine->clearComponentCache();
        m_engine.reset();
    }
    QTimer::singleShot(250, this, []() { trimProcessWorkingSet(); });
}

void AppController::setDialogOpen(bool open)
{
    if (m_dialogOpen == open) {
        return;
    }
    m_dialogOpen = open;
    emit dialogOpenChanged();
}

void AppController::startShowTriggerWatch()
{
    if (m_shuttingDown || m_dataDir.trimmed().isEmpty()) {
        return;
    }
    QDir().mkpath(m_dataDir);
    QFile::remove(QDir(m_dataDir).filePath(QStringLiteral("open.trigger")));

    if (!m_triggerWatcher) {
        m_triggerWatcher = new QFileSystemWatcher(this);
        connect(m_triggerWatcher, &QFileSystemWatcher::directoryChanged, this, [this]() {
            consumeShowTrigger();
        });
    }
    if (!m_triggerWatcher->directories().contains(m_dataDir)) {
        m_triggerWatcher->addPath(m_dataDir);
    }
}

void AppController::stopShowTriggerWatch()
{
    if (!m_triggerWatcher) {
        return;
    }
    const QStringList dirs = m_triggerWatcher->directories();
    if (!dirs.isEmpty()) {
        m_triggerWatcher->removePaths(dirs);
    }
}

void AppController::consumeShowTrigger()
{
    if (m_shuttingDown || m_dataDir.trimmed().isEmpty()) {
        return;
    }
    const QString triggerPath = QDir(m_dataDir).filePath(QStringLiteral("open.trigger"));
    if (!QFile::exists(triggerPath)) {
        return;
    }
    if (QFile::remove(triggerPath)) {
        showWindow();
    } else {
        QTimer::singleShot(30, this, &AppController::consumeShowTrigger);
    }
}

// ============================================================================
// Persistence & Paths
// ============================================================================

void AppController::locateCoreBinary()
{
    QStringList dirs;
    auto addDir = [&dirs](const QString& d) {
        const QString clean = QDir::cleanPath(d.trimmed());
        if (!clean.isEmpty() && !dirs.contains(clean, Qt::CaseInsensitive)) {
            dirs.append(clean);
        }
    };

    addDir(QCoreApplication::applicationDirPath());
    addDir(m_pluginDir);
    addDir(qEnvironmentVariable("WS_PLUGIN_DIR"));
    addDir(qEnvironmentVariable("MIHOMO_BIN_DIR"));

    for (const QString& dir : dirs) {
        const QString candidate = QDir(dir).filePath(QStringLiteral("mihomo.exe"));
        if (QFileInfo::exists(candidate)) {
            m_process.setExecutablePath(candidate);
            emit runtimeChanged();
            return;
        }
    }
    if (!dirs.isEmpty()) {
        m_process.setExecutablePath(QDir(dirs.first()).filePath(QStringLiteral("mihomo.exe")));
    }
    emit runtimeChanged();
}

QString AppController::profilesDirPath() const
{
    return QDir(m_dataDir).filePath(QStringLiteral("profiles"));
}

QString AppController::runtimeWorkDirPath() const
{
    return QDir(m_dataDir).filePath(QStringLiteral("runtime"));
}

QString AppController::activeProfileFilePath() const
{
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == m_selectedProfileId && !p.fileName.isEmpty()) {
            return QDir(profilesDirPath()).filePath(p.fileName);
        }
    }
    if (!m_profiles.isEmpty() && !m_profiles.first().fileName.isEmpty()) {
        return QDir(profilesDirPath()).filePath(m_profiles.first().fileName);
    }
    return {};
}

void AppController::loadAllState()
{
    if (!m_dataDir.trimmed().isEmpty()) {
        QDir().mkpath(m_dataDir);
        QDir().mkpath(profilesDirPath());
        QDir().mkpath(runtimeWorkDirPath());
    }

    // 1. settings.json
    if (!m_dataDir.trimmed().isEmpty()) {
        QFile file(QDir(m_dataDir).filePath(QStringLiteral("settings.json")));
        if (file.open(QIODevice::ReadOnly)) {
            const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
            if (doc.isObject()) {
                const QJsonObject obj = doc.object();
                m_autoStartAdaptive = obj.value(QStringLiteral("autoStartAdaptive")).toBool(true);
                m_selectedProfileId = obj.value(QStringLiteral("selectedProfileId")).toString();
                const QString secret = obj.value(QStringLiteral("controllerSecret")).toString().trimmed();
                if (!secret.isEmpty()) {
                    m_controllerSecret = secret;
                }
            }
        }
    }

    // 2. adaptive.json
    m_adaptive = AdaptiveSettings::defaults();
    if (!m_dataDir.trimmed().isEmpty()) {
        QFile file(QDir(m_dataDir).filePath(QStringLiteral("adaptive.json")));
        if (file.open(QIODevice::ReadOnly)) {
            const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
            if (doc.isObject()) {
                m_adaptive = AdaptiveSettings::fromJson(doc.object());
            }
        }
    }
    m_adaptive.proxyMode = normalizeProxyMode(m_adaptive.proxyMode);
    m_api.configure(QStringLiteral("127.0.0.1"), m_adaptive.apiPort, m_controllerSecret);

    // 3. profiles.json
    m_profiles.clear();
    if (!m_dataDir.trimmed().isEmpty()) {
        QFile file(QDir(m_dataDir).filePath(QStringLiteral("profiles.json")));
        if (file.open(QIODevice::ReadOnly)) {
            const QJsonDocument doc = QJsonDocument::fromJson(file.readAll());
            if (doc.isObject()) {
                m_profiles = profilesFromJsonArray(doc.object().value(QStringLiteral("profiles")).toArray());
            }
        }
    }
    bool selectedFound = false;
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == m_selectedProfileId) {
            selectedFound = true;
            break;
        }
    }
    if (!selectedFound) {
        m_selectedProfileId = m_profiles.isEmpty() ? QString() : m_profiles.first().id;
    }
    m_profileModel->setProfiles(m_profiles, m_selectedProfileId);

    const SystemProxyState sysState = readSystemProxyState();
    m_sysProxyActive = sysState.enabled;

    if (!m_adaptive.enabled) {
        m_decision = AdaptiveDecision{};
        m_decision.tier = QStringLiteral("disabled");
        m_decision.tierBadge = QStringLiteral("未启用");
        m_decision.reason = QStringLiteral("智能自适应模式已关闭");
    } else {
        m_decision = AdaptiveDecision{};
        m_decision.tier = QStringLiteral("disabled");
        m_decision.tierBadge = QStringLiteral("待检测");
        m_decision.reason = QStringLiteral("等待检测物理网络与旁路由状态");
    }

    mutateWorkerState(this, [this](WorkerControllerState& st) {
        st.adaptive = m_adaptive;
        st.overrideMode = m_adaptiveOverride;
        st.selectedProfileId = m_selectedProfileId;
        st.activeProfilePath = activeProfileFilePath();
        st.dataDir = m_dataDir;
        st.runtimeDir = runtimeWorkDirPath();
        st.controllerSecret = m_controllerSecret;
    });

    emit profilesChanged();
    emit adaptiveChanged();
    emit runtimeChanged();
    refreshLocalProfilePreview();
}

void AppController::saveSettings() const
{
    if (m_dataDir.trimmed().isEmpty()) {
        return;
    }
    QDir().mkpath(m_dataDir);
    const QJsonObject root{
        {QStringLiteral("autoStartAdaptive"), m_autoStartAdaptive},
        {QStringLiteral("selectedProfileId"), m_selectedProfileId},
        {QStringLiteral("controllerSecret"), m_controllerSecret},
    };
    QSaveFile file(QDir(m_dataDir).filePath(QStringLiteral("settings.json")));
    if (file.open(QIODevice::WriteOnly)) {
        file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
        file.commit();
    }
}

void AppController::saveProfiles() const
{
    if (m_dataDir.trimmed().isEmpty()) {
        return;
    }
    QDir().mkpath(m_dataDir);
    const QJsonObject root{
        {QStringLiteral("version"), 1},
        {QStringLiteral("profiles"), profilesToJsonArray(m_profiles)},
    };
    QSaveFile file(QDir(m_dataDir).filePath(QStringLiteral("profiles.json")));
    if (file.open(QIODevice::WriteOnly)) {
        file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
        file.commit();
    }
}

void AppController::saveAdaptiveSettingsToDisk() const
{
    if (m_dataDir.trimmed().isEmpty()) {
        return;
    }
    QDir().mkpath(m_dataDir);
    QSaveFile file(QDir(m_dataDir).filePath(QStringLiteral("adaptive.json")));
    if (file.open(QIODevice::WriteOnly)) {
        file.write(QJsonDocument(m_adaptive.toJson()).toJson(QJsonDocument::Indented));
        file.commit();
    }
}

// ============================================================================
// Network Watcher & L1 / L2 / L3 Adaptive Engine
// ============================================================================

void AppController::syncNetworkWatcherState()
{
    if (m_shuttingDown) {
        return;
    }
    if (m_adaptive.enabled) {
        if (m_netWatcher && !m_netWatcher->isRunning()) {
            const QPointer<AppController> self(this);
            m_netWatcher->start([self]() {
                if (!self) {
                    return;
                }
                QMetaObject::invokeMethod(self.data(), [self]() {
                    if (!self || self->m_shuttingDown || !self->m_adaptive.enabled) {
                        return;
                    }
                    if (self->m_adaptiveOverride != QLatin1String("auto")) {
                        return;
                    }
                    const qint64 now = QDateTime::currentMSecsSinceEpoch();
                    const qint64 lastSelf = copyWorkerState(self.data()).lastSelfTransitionMs;
                    if (now - lastSelf < kSelfTransitionGuardMs) {
                        return;
                    }
                    self->scheduleAdaptiveCheck(self->m_adaptive.debounceMs);
                }, Qt::QueuedConnection);
            });
        }
        if (m_netPeriodicTimer && !m_netPeriodicTimer->isActive()) {
            m_netPeriodicTimer->start();
        }
    } else {
        if (m_netDebounceTimer && m_netDebounceTimer->isActive()) {
            m_netDebounceTimer->stop();
        }
        if (m_netPeriodicTimer && m_netPeriodicTimer->isActive()) {
            m_netPeriodicTimer->stop();
        }
        if (m_netWatcher && m_netWatcher->isRunning()) {
            m_netWatcher->stop();
        }
    }
}

void AppController::scheduleAdaptiveCheck(int delayMs)
{
    if (!m_netDebounceTimer || m_shuttingDown) {
        return;
    }
    m_netDebounceTimer->start(qBound(300, delayMs, 10000));
}

void AppController::evaluateAdaptiveAsync(bool notifyOnChange, bool forceProbe)
{
    if (m_shuttingDown) {
        return;
    }
    if (m_evalInFlight.exchange(true, std::memory_order_acq_rel)) {
        mutateWorkerState(this, [notifyOnChange, forceProbe](WorkerControllerState& st) {
            st.evalQueued = true;
            st.evalQueuedNotify = st.evalQueuedNotify || notifyOnChange;
            st.evalQueuedForce = st.evalQueuedForce || forceProbe;
        });
        return;
    }

    m_adaptiveProbing = true;
    emit adaptiveChanged();

    const QString profilePath = activeProfileFilePath();
    const bool hasLocalProfile = !profilePath.isEmpty() && QFileInfo::exists(profilePath);
    const AdaptiveSettings cfg = m_adaptive;
    const QString overrideMode = m_adaptiveOverride;

    mutateWorkerState(this, [this, profilePath](WorkerControllerState& st) {
        st.adaptive = m_adaptive;
        st.overrideMode = m_adaptiveOverride;
        st.selectedProfileId = m_selectedProfileId;
        st.activeProfilePath = profilePath;
        st.dataDir = m_dataDir;
        st.runtimeDir = runtimeWorkDirPath();
        st.controllerSecret = m_controllerSecret;
    });

    const QPointer<AppController> self(this);
    enqueueTask([this, self, cfg, overrideMode, hasLocalProfile, notifyOnChange, forceProbe]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            m_evalInFlight.store(false, std::memory_order_release);
            return;
        }

        const NetworkEnvironmentSnapshot env = captureNetworkEnvironment(cfg, forceProbe);
        const AdaptiveDecision next = evaluateAdaptiveDecision(cfg, overrideMode, env, hasLocalProfile);

        int sideLatency = -1;
        for (const SideRouterProbeResult& pr : env.probes) {
            if (!next.activeAnchorHost.isEmpty() && pr.host == next.activeAnchorHost) {
                sideLatency = pr.latencyMs;
                break;
            }
            if (pr.proxyReachable && sideLatency < 0) {
                sideLatency = pr.latencyMs;
            }
        }

        if (m_workerStop.load(std::memory_order_acquire)) {
            m_evalInFlight.store(false, std::memory_order_release);
            return;
        }

        QMetaObject::invokeMethod(this, [self, env, sideLatency]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            self->m_lastNetEnv = env;
            if (self->m_sideRouterLatencyMs != sideLatency) {
                self->m_sideRouterLatencyMs = sideLatency;
                emit self->healthChanged();
            }
            emit self->adaptiveChanged();
        }, Qt::QueuedConnection);

        applyAdaptiveDecisionOnWorker(next, notifyOnChange);

        m_evalInFlight.store(false, std::memory_order_release);
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }

        QMetaObject::invokeMethod(this, [self, forceProbe]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            self->m_adaptiveProbing = false;
            emit self->adaptiveChanged();
            if (forceProbe) {
                self->endTask();
            }

            bool runQueued = false;
            bool qNotify = false;
            bool qForce = false;
            mutateWorkerState(self.data(), [&](WorkerControllerState& st) {
                if (st.evalQueued) {
                    runQueued = true;
                    qNotify = st.evalQueuedNotify;
                    qForce = st.evalQueuedForce;
                    st.evalQueued = false;
                    st.evalQueuedNotify = false;
                    st.evalQueuedForce = false;
                }
            });
            if (runQueued) {
                self->evaluateAdaptiveAsync(qNotify, qForce);
            }
        }, Qt::QueuedConnection);
    }, forceProbe);
}

void AppController::applyAdaptiveDecisionOnWorker(const AdaptiveDecision& next, bool notifyUser)
{
    if (m_workerStop.load(std::memory_order_acquire)) {
        return;
    }

    const WorkerControllerState snap = copyWorkerState(this);
    const QString nextSig = buildRuntimeSignature(next, snap.adaptive, snap.selectedProfileId, snap.activeProfilePath);
    const bool currentlyRunning = m_process.isRunning();
    const bool prevTierChanged = (snap.appliedTier != next.tier);

    bool actionOk = true;
    QString actionError;
    QString logMsg;
    bool coreNowRunning = currentlyRunning;
    bool tunNowActive = currentlyRunning && (snap.appliedConfigKind == QLatin1String("l2_relay") || snap.adaptive.l3TunEnabled);
    bool sysProxyNowOwned = snap.sysProxyOwnedByPlugin;
    QString newConfigKind = snap.appliedConfigKind;
    QString newSignature = snap.appliedSignature;

    auto markTransition = [this]() {
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        mutateWorkerState(this, [now](WorkerControllerState& st) {
            st.lastSelfTransitionMs = now;
        });
    };

    // Case 1: Standby / L1 / L2 standby / forced_standby / disabled / no_network / L3 without profile
    if (!next.needLocalCore && !next.needSystemProxy) {
        const bool alreadyClean = !currentlyRunning
            && !snap.sysProxyOwnedByPlugin
            && snap.appliedConfigKind == QLatin1String("none")
            && snap.appliedSignature == nextSig;

        if (!alreadyClean) {
            markTransition();
            if (currentlyRunning) {
                m_process.stop();
            }
            if (snap.sysProxyOwnedByPlugin) {
                QString proxyErr;
                clearSystemProxy(&proxyErr);
                sysProxyNowOwned = false;
            }
            if (snap.adaptive.flushDnsOnSwitch && (currentlyRunning || snap.sysProxyOwnedByPlugin)) {
                flushWindowsDnsCache();
            }
            markTransition();
            logMsg = QStringLiteral("切换至 %1（%2）").arg(next.tierBadge, next.reason);
        }
        coreNowRunning = false;
        tunNowActive = false;
        newConfigKind = QStringLiteral("none");
        newSignature = nextSig;
    }
    // Case 2: L2 LAN System Proxy (no local core)
    else if (!next.needLocalCore && next.needSystemProxy) {
        const QString server = !next.systemProxyServer.isEmpty()
            ? next.systemProxyServer
            : QStringLiteral("%1:%2").arg(next.activeAnchorHost).arg(next.activeAnchorPort > 0 ? next.activeAnchorPort : 7890);

        const bool alreadyApplied = !currentlyRunning
            && snap.sysProxyOwnedByPlugin
            && snap.appliedConfigKind == QLatin1String("l2_sysproxy")
            && snap.appliedSignature == nextSig;

        if (!alreadyApplied) {
            markTransition();
            if (currentlyRunning) {
                m_process.stop();
            }
            QString proxyErr;
            if (applySystemProxy(server, defaultProxyOverrideList(), &proxyErr)) {
                sysProxyNowOwned = true;
                if (snap.adaptive.flushDnsOnSwitch) {
                    flushWindowsDnsCache();
                }
                logMsg = QStringLiteral("已切换至 L2 系统代理：%1").arg(server);
            } else {
                actionOk = false;
                actionError = proxyErr.isEmpty() ? QStringLiteral("应用 Windows 系统代理失败") : proxyErr;
            }
            markTransition();
        }
        coreNowRunning = false;
        tunNowActive = false;
        newConfigKind = QStringLiteral("l2_sysproxy");
        newSignature = actionOk ? nextSig : QString();
    }
    // Case 3: Local Mihomo Core (L2 Relay TUN or L3 Full Local)
    else {
        const QString targetKind = next.coreConfigKind == QLatin1String("l2_relay")
            ? QStringLiteral("l2_relay")
            : QStringLiteral("l3_full");

        const bool alreadyRunningSame = currentlyRunning
            && snap.appliedConfigKind == targetKind
            && snap.appliedSignature == nextSig
            && !snap.forceReloadCore;

        if (alreadyRunningSame) {
            // Ensure system proxy flag matches decision without restarting core
            if (next.needSystemProxy && !snap.sysProxyOwnedByPlugin) {
                QString proxyErr;
                const QString localServer = QStringLiteral("127.0.0.1:%1").arg(snap.adaptive.mixedPort);
                if (applySystemProxy(localServer, defaultProxyOverrideList(), &proxyErr)) {
                    sysProxyNowOwned = true;
                }
            } else if (!next.needSystemProxy && snap.sysProxyOwnedByPlugin) {
                clearSystemProxy();
                sysProxyNowOwned = false;
            }
            coreNowRunning = true;
            tunNowActive = next.needTun;
            newConfigKind = targetKind;
            newSignature = nextSig;
        } else {
            if (!m_process.executableExists()) {
                actionOk = false;
                actionError = QStringLiteral("未找到 mihomo.exe 内核文件，请检查插件安装目录");
                coreNowRunning = false;
                tunNowActive = false;
                newConfigKind = QStringLiteral("none");
                newSignature.clear();
            } else {
                QString runtimeYaml;
                QString configFilePath;
                const RuntimeConfigRequest req = makeRuntimeConfigRequest(next, snap.adaptive, snap.controllerSecret);

                if (targetKind == QLatin1String("l2_relay")) {
                    runtimeYaml = generateL2RelayConfig(req);
                    configFilePath = QDir(snap.runtimeDir).filePath(QStringLiteral("runtime-l2.yaml"));
                } else {
                    QString readErr;
                    const QString baseYaml = readUtf8File(snap.activeProfilePath, &readErr);
                    if (baseYaml.trimmed().isEmpty()) {
                        actionOk = false;
                        actionError = readErr.isEmpty()
                            ? QStringLiteral("当前未选中有效的本地 YAML 配置文件")
                            : readErr;
                    } else {
                        runtimeYaml = mergeL3RuntimeConfig(baseYaml, req);
                        configFilePath = QDir(snap.runtimeDir).filePath(QStringLiteral("runtime-l3.yaml"));
                    }
                }

                if (actionOk) {
                    QString writeErr;
                    if (!writeUtf8Atomic(configFilePath, runtimeYaml, &writeErr)) {
                        actionOk = false;
                        actionError = writeErr;
                    }
                }

                if (actionOk) {
                    QString validateErr;
                    if (!m_process.validateConfig(snap.runtimeDir, configFilePath, &validateErr)) {
                        actionOk = false;
                        actionError = QStringLiteral("配置校验失败: %1").arg(validateErr);
                    }
                }

                if (actionOk) {
                    markTransition();
                    if (snap.sysProxyOwnedByPlugin && !next.needSystemProxy) {
                        clearSystemProxy();
                        sysProxyNowOwned = false;
                    }
                    if (currentlyRunning) {
                        m_process.stop();
                    }
                    QString startErr;
                    const int goMemLimitMiB = (targetKind == QLatin1String("l2_relay")) ? 25 : 40;
                    if (m_process.start(snap.runtimeDir, configFilePath, &startErr, goMemLimitMiB)) {
                        m_api.configure(QStringLiteral("127.0.0.1"), snap.adaptive.apiPort, snap.controllerSecret);
                        coreNowRunning = true;
                        tunNowActive = next.needTun;
                        newConfigKind = targetKind;
                        newSignature = nextSig;

                        if (next.needSystemProxy) {
                            QString proxyErr;
                            const QString localServer = QStringLiteral("127.0.0.1:%1").arg(snap.adaptive.mixedPort);
                            if (applySystemProxy(localServer, defaultProxyOverrideList(), &proxyErr)) {
                                sysProxyNowOwned = true;
                            }
                        } else if (sysProxyNowOwned) {
                            clearSystemProxy();
                            sysProxyNowOwned = false;
                        }

                        if (snap.adaptive.flushDnsOnSwitch) {
                            flushWindowsDnsCache();
                        }
                        logMsg = targetKind == QLatin1String("l2_relay")
                            ? QStringLiteral("已启动 L2 轻量 TUN 接力 -> %1:%2").arg(req.relayHost).arg(req.relayPort)
                            : QStringLiteral("已启动本机 Mihomo 核心（%1）").arg(next.tierBadge);
                    } else {
                        actionOk = false;
                        actionError = startErr.isEmpty() ? QStringLiteral("启动 mihomo.exe 失败") : startErr;
                        coreNowRunning = false;
                        tunNowActive = false;
                        newConfigKind = QStringLiteral("none");
                        newSignature.clear();
                    }
                    markTransition();
                } else {
                    coreNowRunning = m_process.isRunning();
                }
            }
        }
    }

    const SystemProxyState actualSysProxy = readSystemProxyState();
    mutateWorkerState(this, [&](WorkerControllerState& st) {
        st.appliedTier = next.tier;
        st.appliedConfigKind = newConfigKind;
        st.appliedSignature = newSignature;
        st.sysProxyOwnedByPlugin = sysProxyNowOwned;
        st.forceReloadCore = false;
    });

    const QPointer<AppController> self(this);
    QMetaObject::invokeMethod(this, [self, next, actionOk, actionError, logMsg, coreNowRunning, tunNowActive,
                                     sysProxyEnabled = actualSysProxy.enabled, sysProxyNowOwned,
                                     newConfigKind, newSignature, notifyUser, prevTierChanged]() {
        if (!self || self->m_shuttingDown) {
            return;
        }
        self->m_decision = next;
        self->m_coreRunning = coreNowRunning;
        self->m_tunActive = tunNowActive;
        self->m_sysProxyActive = sysProxyEnabled;
        self->m_sysProxyOwnedByPlugin = sysProxyNowOwned;
        self->m_activeRuntimeConfigKind = newConfigKind;
        self->m_activeRelayEndpoint = newSignature;

        if (!coreNowRunning || newConfigKind != QLatin1String("l3_full")) {
            self->m_localLiveProxyGroups.clear();
            self->m_localApiError.clear();
        }

        if (!coreNowRunning) {
            self->m_lastUpSpeed = 0;
            self->m_lastDownSpeed = 0;
            self->m_coreMemoryMb = 0.0;
            self->m_lastTrafficSourceKey.clear();
            self->m_lastTrafficSampleMs = 0;
            self->m_lastTrafficSampleUp = 0;
            self->m_lastTrafficSampleDown = 0;
            self->m_allConnections.clear();
            self->rebuildFilteredConnections();
            emit self->connectionsChanged();
            emit self->telemetryChanged();
        }

        if (!logMsg.isEmpty()) {
            self->appendLogLine(QStringLiteral("info"), QStringLiteral("adaptive"), logMsg);
        }
        if (!actionOk && !actionError.isEmpty()) {
            self->appendLogLine(QStringLiteral("error"), QStringLiteral("adaptive"), actionError);
            self->setStatus(actionError, true);
        } else if (!logMsg.isEmpty()) {
            self->setStatus(logMsg, false);
        } else if (!next.reason.isEmpty()) {
            self->setStatus(next.reason, false);
        }

        self->rebuildDisplayedProxies();
        emit self->adaptiveChanged();
        emit self->runtimeChanged();

        if (notifyUser && prevTierChanged && actionOk && self->m_protocol) {
            self->m_protocol->notifyUser(
                QStringLiteral("Mihomo 已切换至 %1：%2").arg(next.tierBadge, next.reason));
        }

        const int pollDelayMs = coreNowRunning ? 350 : 150;
        if (coreNowRunning || self->hasGatewaySource()) {
            mutateWorkerState(self.data(), [](WorkerControllerState& st) {
                st.pollCounter = 0;
            });
            QTimer::singleShot(pollDelayMs, self.data(), [self]() {
                if (self && !self->m_shuttingDown) {
                    self->pollTelemetryAsync();
                }
            });
        }
    }, Qt::QueuedConnection);
}

// ============================================================================
// Telemetry & Service Health
// ============================================================================

void AppController::pollTelemetryAsync()
{
    if (m_shuttingDown) {
        return;
    }
    if (m_pollInFlight.exchange(true, std::memory_order_acq_rel)) {
        m_pollQueued.store(true, std::memory_order_release);
        return;
    }

    const bool windowVisible = m_window && m_window->isVisible();
    const int activeTab = m_activeTab;
    const GatewayEndpointInfo gw = resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv);
    const QString viewSource = m_proxyViewSource;
    const QString activeConfigKind = m_activeRuntimeConfigKind;
    const bool localLiveEmpty = m_localLiveProxyGroups.isEmpty();
    const bool gwEmpty = m_gatewayProxyGroups.isEmpty();

    int pollRound = 0;
    mutateWorkerState(this, [&pollRound](WorkerControllerState& st) {
        pollRound = ++st.pollCounter;
    });
    const bool periodicProxyTick = (pollRound % 5 == 1);

    const QPointer<AppController> self(this);
    enqueueTask([this, self, windowVisible, activeTab, gw, viewSource, activeConfigKind,
                 localLiveEmpty, gwEmpty, periodicProxyTick]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            m_pollQueued.store(false, std::memory_order_release);
            m_pollInFlight.store(false, std::memory_order_release);
            return;
        }

        const double appMemMb = static_cast<double>(currentProcessWorkingSetBytes()) / (1024.0 * 1024.0);
        const bool running = m_process.isRunning();
        const double coreMemMb = running
            ? (static_cast<double>(m_process.workingSetBytes()) / (1024.0 * 1024.0))
            : 0.0;

        const bool localIsL3 = running && (activeConfigKind == QLatin1String("l3_full"));

        quint64 upSpeed = 0;
        quint64 downSpeed = 0;
        bool hasTraffic = false;
        bool gotSideMode = false;
        QString sideMode;

        ConnectionsSnapshotResult connsRes;
        bool fetchedLocalProxies = false;
        ProxySnapshotResult localProxiesRes;
        bool fetchedGwProxies = false;
        ProxySnapshotResult gwProxiesRes;

        const bool onProxyTab = (activeTab == 0 || activeTab == 1);
        const bool needConnections = windowVisible && (activeTab == 0 || activeTab == 3);
        const bool shouldFetchLocalProxies = localIsL3 && (localLiveEmpty || (windowVisible && onProxyTab && periodicProxyTick));
        const bool shouldFetchGwProxies = gw.valid && (
            gwEmpty
            || (windowVisible && onProxyTab && periodicProxyTick && (!localIsL3 || viewSource == QLatin1String("gateway"))));
        const bool needInitialGroups = (localIsL3 && localLiveEmpty) || (gw.valid && gwEmpty);

        QString trafficSourceKey;

        if (running) {
            trafficSourceKey = QStringLiteral("local");
            // 1. Always fetch /proxies FIRST (~5ms) so UI shows groups/nodes immediately
            if (shouldFetchLocalProxies) {
                fetchedLocalProxies = true;
                localProxiesRes = m_api.getProxies();
            }
            if (shouldFetchGwProxies || (!localIsL3 && windowVisible && onProxyTab && gw.valid)) {
                MihomoApiClient sideApi;
                sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
                if (shouldFetchGwProxies) {
                    fetchedGwProxies = true;
                    gwProxiesRes = sideApi.getProxies();
                }
                if (!localIsL3 && windowVisible && onProxyTab) {
                    gotSideMode = sideApi.getMode(&sideMode);
                }
            }
            // 2. Fetch /connections (~5ms) ONLY on Dashboard(0) / Connections(3)
            if (needConnections) {
                connsRes = m_api.getConnections();
                if (!connsRes.ok && !needInitialGroups) {
                    hasTraffic = m_api.getTrafficOnce(&upSpeed, &downSpeed);
                }
            }
        } else if (gw.valid) {
            trafficSourceKey = QStringLiteral("gw:%1:%2").arg(gw.host).arg(gw.apiPort);
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            // 1. Always fetch /proxies FIRST (~5ms)
            if (shouldFetchGwProxies) {
                fetchedGwProxies = true;
                gwProxiesRes = sideApi.getProxies();
            }
            // 2. Fetch /connections (~5ms) & /configs mode (~3ms) only on relevant visible tabs
            if (needConnections) {
                connsRes = sideApi.getConnections();
                if (!connsRes.ok && !needInitialGroups) {
                    hasTraffic = sideApi.getTrafficOnce(&upSpeed, &downSpeed);
                }
            }
            if (windowVisible && onProxyTab) {
                gotSideMode = sideApi.getMode(&sideMode);
            }
        }

        const qint64 sampleEpochMs = QDateTime::currentMSecsSinceEpoch();
        const SystemProxyState sysState = readSystemProxyState();

        if (m_workerStop.load(std::memory_order_acquire)) {
            m_pollQueued.store(false, std::memory_order_release);
            m_pollInFlight.store(false, std::memory_order_release);
            return;
        }

        QMetaObject::invokeMethod(this, [self, appMemMb, coreMemMb, running, hasTraffic, upSpeed, downSpeed,
                                         gotSideMode, sideMode, gw, trafficSourceKey, sampleEpochMs,
                                         connsRes = std::move(connsRes),
                                         fetchedLocalProxies, localProxiesRes = std::move(localProxiesRes),
                                         fetchedGwProxies, gwProxiesRes = std::move(gwProxiesRes),
                                         sysEnabled = sysState.enabled]() {
            if (!self) {
                return;
            }
            self->m_pollInFlight.store(false, std::memory_order_release);
            const bool runAgain = self->m_pollQueued.exchange(false, std::memory_order_acq_rel);
            if (self->m_shuttingDown) {
                return;
            }

            bool runtimeChangedFlag = (self->m_coreRunning != running) || (self->m_sysProxyActive != sysEnabled);
            self->m_coreRunning = running;
            if (!running) {
                self->m_tunActive = false;
            }
            self->m_sysProxyActive = sysEnabled;

            self->m_appMemoryMb = appMemMb;
            self->m_coreMemoryMb = coreMemMb;

            if (connsRes.ok) {
                self->m_totalUpBytes = connsRes.totalUploadBytes;
                self->m_totalDownBytes = connsRes.totalDownloadBytes;
                self->m_allConnections = connsRes.connections;
                self->rebuildFilteredConnections();
                emit self->connectionsChanged();

                const bool sameSource = !trafficSourceKey.isEmpty()
                    && (self->m_lastTrafficSourceKey == trafficSourceKey);
                const qint64 dtMs = sampleEpochMs - self->m_lastTrafficSampleMs;
                if (sameSource && self->m_lastTrafficSampleMs > 0 && dtMs >= 200
                    && connsRes.totalUploadBytes >= self->m_lastTrafficSampleUp
                    && connsRes.totalDownloadBytes >= self->m_lastTrafficSampleDown) {
                    const double dtSec = static_cast<double>(dtMs) / 1000.0;
                    const quint64 calcUp = static_cast<quint64>(
                        static_cast<double>(connsRes.totalUploadBytes - self->m_lastTrafficSampleUp) / dtSec);
                    const quint64 calcDown = static_cast<quint64>(
                        static_cast<double>(connsRes.totalDownloadBytes - self->m_lastTrafficSampleDown) / dtSec);
                    self->m_lastUpSpeed = calcUp;
                    self->m_lastDownSpeed = calcDown;
                    self->m_peakUpSpeed = std::max(self->m_peakUpSpeed, calcUp);
                    self->m_peakDownSpeed = std::max(self->m_peakDownSpeed, calcDown);
                } else {
                    self->m_lastUpSpeed = 0;
                    self->m_lastDownSpeed = 0;
                }
                self->m_lastTrafficSourceKey = trafficSourceKey;
                self->m_lastTrafficSampleMs = sampleEpochMs;
                self->m_lastTrafficSampleUp = connsRes.totalUploadBytes;
                self->m_lastTrafficSampleDown = connsRes.totalDownloadBytes;
            } else if (hasTraffic) {
                self->m_lastUpSpeed = upSpeed;
                self->m_lastDownSpeed = downSpeed;
                self->m_peakUpSpeed = std::max(self->m_peakUpSpeed, upSpeed);
                self->m_peakDownSpeed = std::max(self->m_peakDownSpeed, downSpeed);
            } else if (!running && !gw.valid) {
                self->m_lastUpSpeed = 0;
                self->m_lastDownSpeed = 0;
                self->m_lastTrafficSourceKey.clear();
                self->m_lastTrafficSampleMs = 0;
            }

            if (self->m_upHistory.size() >= kHistoryCapacity) {
                self->m_upHistory.removeFirst();
            }
            self->m_upHistory.append(static_cast<double>(self->m_lastUpSpeed));

            if (self->m_downHistory.size() >= kHistoryCapacity) {
                self->m_downHistory.removeFirst();
            }
            self->m_downHistory.append(static_cast<double>(self->m_lastDownSpeed));

            if (gotSideMode && !sideMode.trimmed().isEmpty()) {
                const QString normMode = normalizeProxyMode(sideMode);
                if (self->m_adaptive.proxyMode != normMode) {
                    self->m_adaptive.proxyMode = normMode;
                    runtimeChangedFlag = true;
                    emit self->adaptiveChanged();
                }
            }

            bool proxiesUpdated = false;
            if (fetchedLocalProxies) {
                proxiesUpdated = true;
                if (localProxiesRes.ok) {
                    self->m_localLiveProxyGroups = localProxiesRes.groups;
                    self->m_localApiError.clear();
                } else {
                    self->m_localApiError = localProxiesRes.error.trimmed().isEmpty()
                        ? QStringLiteral("无法读取本机 Mihomo 代理列表")
                        : localProxiesRes.error.trimmed();
                }
            }

            if (fetchedGwProxies) {
                proxiesUpdated = true;
                if (gwProxiesRes.ok) {
                    self->m_gatewayProxyGroups = gwProxiesRes.groups;
                    self->m_gatewayApiError.clear();
                } else {
                    self->m_gatewayProxyGroups.clear();
                    self->m_gatewayApiError = formatGatewayApiError(gw, gwProxiesRes.statusCode, gwProxiesRes.error);
                }
            } else if (!gw.valid && (!self->m_gatewayProxyGroups.isEmpty() || !self->m_gatewayApiError.isEmpty())) {
                self->m_gatewayProxyGroups.clear();
                self->m_gatewayApiError.clear();
                proxiesUpdated = true;
            }

            if (proxiesUpdated) {
                self->rebuildDisplayedProxies();
            }

            if (runtimeChangedFlag) {
                emit self->runtimeChanged();
            }
            emit self->telemetryChanged();

            if (runAgain && !self->m_shuttingDown) {
                QTimer::singleShot(0, self.data(), [self]() {
                    if (self && !self->m_shuttingDown) {
                        self->pollTelemetryAsync();
                    }
                });
            }
        }, Qt::QueuedConnection);
    }, false);
}

void AppController::checkServiceHealthNow()
{
    if (m_shuttingDown || m_healthChecking) {
        return;
    }
    m_healthChecking = true;
    emit healthChanged();

    QString proxyServer;
    if (m_coreRunning && !m_tunActive) {
        proxyServer = QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    } else if (!m_coreRunning && m_sysProxyActive) {
        const SystemProxyState st = readSystemProxyState();
        if (st.enabled && !st.server.trimmed().isEmpty()) {
            proxyServer = st.server.trimmed();
        }
    }

    const AdaptiveSettings cfg = m_adaptive;
    const QString activeAnchorHost = m_decision.activeAnchorHost;

    const QPointer<AppController> self(this);
    enqueueTask([this, self, proxyServer, cfg, activeAnchorHost]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        const int agMs = MihomoApiClient::probeHttpsEndpointLatency(
            QStringLiteral("https://www.google.com/generate_204"), proxyServer, 3500);
        const int ghMs = MihomoApiClient::probeHttpsEndpointLatency(
            QStringLiteral("https://api.github.com"), proxyServer, 3500);

        int sideMs = -1;
        if (!activeAnchorHost.isEmpty()) {
            const NetworkEnvironmentSnapshot env = captureNetworkEnvironment(cfg, true);
            for (const SideRouterProbeResult& pr : env.probes) {
                if (pr.host == activeAnchorHost) {
                    sideMs = pr.latencyMs;
                    break;
                }
            }
        }

        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, agMs, ghMs, sideMs]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            self->m_antigravityLatencyMs = agMs;
            self->m_githubLatencyMs = ghMs;
            if (sideMs >= 0) {
                self->m_sideRouterLatencyMs = sideMs;
            }
            self->m_healthChecking = false;
            emit self->healthChanged();
            self->appendLogLine(
                QStringLiteral("info"),
                QStringLiteral("health"),
                QStringLiteral("连通性探测：Google/Antigravity %1，GitHub %2")
                    .arg(agMs > 0 ? QStringLiteral("%1 ms").arg(agMs) : QStringLiteral("超时"),
                         ghMs > 0 ? QStringLiteral("%1 ms").arg(ghMs) : QStringLiteral("超时")));
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

// ============================================================================
// Dashboard & Runtime Actions
// ============================================================================

void AppController::togglePrimaryRun()
{
    if (m_shuttingDown) {
        return;
    }
    if (m_coreRunning || m_sysProxyActive) {
        setAdaptiveOverride(QStringLiteral("force_standby"));
        return;
    }
    if (m_adaptiveOverride == QLatin1String("force_standby")) {
        if (m_adaptive.enabled) {
            setAdaptiveOverride(QStringLiteral("auto"));
        } else {
            setAdaptiveOverride(QStringLiteral("force_local"));
        }
        return;
    }
    if (!m_adaptive.enabled
        || m_decision.tier == QLatin1String("l1_gateway_standby")
        || m_decision.tier == QLatin1String("l2_lan_standby")) {
        setAdaptiveOverride(QStringLiteral("force_local"));
        return;
    }
    evaluateAdaptiveAsync(false, true);
}

void AppController::setProxyMode(const QString& mode)
{
    const QString norm = normalizeProxyMode(mode);
    const bool useLocalL3 = m_coreRunning && (m_activeRuntimeConfigKind == QLatin1String("l3_full"));
    const GatewayEndpointInfo gw = resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv);
    const bool useGateway = !useLocalL3 && gw.valid;

    if (m_adaptive.proxyMode == norm && !useLocalL3 && !useGateway) {
        return;
    }
    m_adaptive.proxyMode = norm;
    saveAdaptiveSettingsToDisk();
    mutateWorkerState(this, [norm](WorkerControllerState& st) {
        st.adaptive.proxyMode = norm;
    });
    emit runtimeChanged();
    emit adaptiveChanged();

    if (!useLocalL3 && !useGateway) {
        setStatus(QStringLiteral("出站模式已设为：%1").arg(proxyModeDisplayName(norm)), false);
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, norm, useLocalL3, gw]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        bool ok = false;
        if (useLocalL3) {
            ok = m_api.patchConfig(QJsonObject{{QStringLiteral("mode"), norm}}, &err);
        } else {
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            ok = sideApi.patchConfig(QJsonObject{{QStringLiteral("mode"), norm}}, &err);
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, norm, ok, err, useLocalL3, gw]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            const QString target = useLocalL3
                ? QStringLiteral("本机核心")
                : QStringLiteral("旁路由 %1").arg(gw.name);
            const QString msg = ok
                ? QStringLiteral("%1出站模式已切换为：%2").arg(target, proxyModeDisplayName(norm))
                : QStringLiteral("切换%1出站模式失败: %2").arg(target, err);
            self->appendLogLine(ok ? QStringLiteral("info") : QStringLiteral("error"), QStringLiteral("api"), msg);
            self->setStatus(msg, !ok);
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::toggleTun(bool enabled)
{
    m_adaptive.l3TunEnabled = enabled;
    if (m_decision.tier.startsWith(QLatin1String("l2_"))) {
        if (enabled) {
            m_adaptive.l2Action = QStringLiteral("relay_tun");
        } else if (m_adaptive.l2Action == QLatin1String("relay_tun")) {
            m_adaptive.l2Action = QStringLiteral("system_proxy");
        }
    }
    saveAdaptiveSettingsToDisk();
    emit adaptiveChanged();
    emit runtimeChanged();

    if (m_adaptive.enabled || m_adaptiveOverride == QLatin1String("force_local") || m_coreRunning) {
        evaluateAdaptiveAsync(false, false);
    } else {
        setStatus(enabled ? QStringLiteral("已启用本机 TUN 模式") : QStringLiteral("已关闭本机 TUN 模式"), false);
    }
}

void AppController::toggleSystemProxy(bool enabled)
{
    m_adaptive.l3SystemProxy = enabled;
    saveAdaptiveSettingsToDisk();
    emit adaptiveChanged();

    QString targetServer;
    if (m_decision.tier.startsWith(QLatin1String("l2_")) && !m_coreRunning && !m_decision.activeAnchorHost.isEmpty()) {
        const int port = m_decision.activeAnchorPort > 0 ? m_decision.activeAnchorPort : 7890;
        targetServer = QStringLiteral("%1:%2").arg(m_decision.activeAnchorHost).arg(port);
    } else {
        targetServer = QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, enabled, targetServer]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        const bool ok = enabled
            ? applySystemProxy(targetServer, defaultProxyOverrideList(), &err)
            : clearSystemProxy(&err);
        if (ok) {
            mutateWorkerState(this, [enabled](WorkerControllerState& st) {
                st.sysProxyOwnedByPlugin = enabled;
            });
        }
        const SystemProxyState state = readSystemProxyState();
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, enabled, ok, err, targetServer, actualEnabled = state.enabled]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            if (ok) {
                self->m_sysProxyOwnedByPlugin = enabled;
            }
            self->m_sysProxyActive = actualEnabled;
            emit self->runtimeChanged();
            const QString msg = ok
                ? (enabled ? QStringLiteral("已开启系统代理：%1").arg(targetServer) : QStringLiteral("已关闭系统代理"))
                : QStringLiteral("更新系统代理失败: %1").arg(err);
            self->appendLogLine(ok ? QStringLiteral("info") : QStringLiteral("error"), QStringLiteral("sysproxy"), msg);
            self->setStatus(msg, !ok);
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::toggleAllowLan(bool enabled)
{
    if (m_adaptive.allowLan == enabled) {
        return;
    }
    m_adaptive.allowLan = enabled;
    saveAdaptiveSettingsToDisk();
    mutateWorkerState(this, [enabled](WorkerControllerState& st) {
        st.adaptive.allowLan = enabled;
    });
    emit settingsChanged();
    emit adaptiveChanged();

    if (!m_coreRunning) {
        setStatus(enabled ? QStringLiteral("已开启允许局域网连接") : QStringLiteral("已关闭允许局域网连接"), false);
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, enabled]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        const bool ok = m_api.patchConfig(QJsonObject{{QStringLiteral("allow-lan"), enabled}}, &err);
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, enabled, ok, err]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            self->setStatus(
                ok ? (enabled ? QStringLiteral("已开启允许局域网连接") : QStringLiteral("已关闭允许局域网连接"))
                   : QStringLiteral("更新局域网设置失败: %1").arg(err),
                !ok);
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::flushDnsNow()
{
    const QPointer<AppController> self(this);
    enqueueTask([this, self]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        const bool ok = flushWindowsDnsCache();
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, ok]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            const QString msg = ok
                ? QStringLiteral("已刷新 Windows DNS 缓存")
                : QStringLiteral("刷新 Windows DNS 缓存失败");
            self->appendLogLine(ok ? QStringLiteral("info") : QStringLiteral("warn"), QStringLiteral("dns"), msg);
            self->setStatus(msg, !ok);
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::refreshAllNow()
{
    if (m_shuttingDown) {
        return;
    }
    pollTelemetryAsync();
    checkServiceHealthNow();
    if (m_adaptive.enabled && !m_adaptiveProbing) {
        evaluateAdaptiveAsync(false, false);
    }
}

// ============================================================================
// Adaptive L1 / L2 / L3 Controls
// ============================================================================

void AppController::setAdaptiveOverride(const QString& mode)
{
    const QString norm = mode.trimmed().toLower();
    if (norm != QLatin1String("auto")
        && norm != QLatin1String("force_local")
        && norm != QLatin1String("force_standby")) {
        return;
    }
    m_adaptiveOverride = norm;
    emit adaptiveChanged();
    evaluateAdaptiveAsync(false, norm == QLatin1String("auto"));
}

void AppController::saveAdaptiveSettings(const QVariantMap& cfg)
{
    AdaptiveSettings next = AdaptiveSettings::fromVariantMap(cfg);
    if (!cfg.contains(QStringLiteral("proxyMode"))) {
        next.proxyMode = m_adaptive.proxyMode;
    }
    next.proxyMode = normalizeProxyMode(next.proxyMode);
    next.mixedPort = qBound(1024, next.mixedPort, 65535);
    next.apiPort = qBound(1024, next.apiPort, 65535);
    next.probeTimeoutMs = qBound(150, next.probeTimeoutMs, 5000);
    next.debounceMs = qBound(300, next.debounceMs, 10000);

    const bool wasEnabled = m_adaptive.enabled;
    m_adaptive = next;
    if (wasEnabled && !m_adaptive.enabled) {
        m_adaptiveOverride = QStringLiteral("auto");
    }
    m_api.configure(QStringLiteral("127.0.0.1"), m_adaptive.apiPort, m_controllerSecret);
    saveAdaptiveSettingsToDisk();
    syncNetworkWatcherState();

    m_gatewayApiError.clear();
    mutateWorkerState(this, [](WorkerControllerState& st) {
        st.pollCounter = 0;
    });
    rebuildDisplayedProxies();

    emit settingsChanged();
    emit adaptiveChanged();
    emit runtimeChanged();

    setStatus(QStringLiteral("已保存自适应与内核配置，正在立即生效…"), false);
    evaluateAdaptiveAsync(false, true);
    if (!m_adaptive.enabled && hasGatewaySource()) {
        pollTelemetryAsync();
    }
}

void AppController::triggerAdaptiveCheckNow(bool forceProbe)
{
    if (m_shuttingDown) {
        return;
    }
    evaluateAdaptiveAsync(false, forceProbe);
}

void AppController::addTrustedGatewayMac(const QString& mac)
{
    const QString norm = normalizeMac(mac);
    if (norm.isEmpty()) {
        setStatus(QStringLiteral("无效的网关 MAC 地址"), true);
        return;
    }
    if (!m_adaptive.trustedGatewayMacs.contains(norm, Qt::CaseInsensitive)) {
        m_adaptive.trustedGatewayMacs.append(norm);
        saveAdaptiveSettingsToDisk();
        emit adaptiveChanged();
        setStatus(QStringLiteral("已将网关 MAC %1 加入信任列表").arg(norm), false);
        if (m_adaptive.enabled) {
            evaluateAdaptiveAsync(false, false);
        }
    }
}

void AppController::addTrustedSsid(const QString& ssid)
{
    const QString trimmed = ssid.trimmed();
    if (trimmed.isEmpty()) {
        return;
    }
    if (!m_adaptive.trustedSsids.contains(trimmed, Qt::CaseInsensitive)) {
        m_adaptive.trustedSsids.append(trimmed);
        saveAdaptiveSettingsToDisk();
        emit adaptiveChanged();
        setStatus(QStringLiteral("已将 Wi-Fi「%1」加入信任列表").arg(trimmed), false);
        if (m_adaptive.enabled) {
            evaluateAdaptiveAsync(false, false);
        }
    }
}

// ============================================================================
// Profiles Management
// ============================================================================

void AppController::selectProfile(const QString& profileId)
{
    const QString id = profileId.trimmed();
    bool exists = false;
    QString name;
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == id) {
            exists = true;
            name = p.name;
            break;
        }
    }
    if (!exists || m_selectedProfileId == id) {
        return;
    }
    m_selectedProfileId = id;
    saveSettings();
    m_profileModel->setProfiles(m_profiles, m_selectedProfileId);
    emit profilesChanged();
    emit runtimeChanged();
    refreshLocalProfilePreview();

    setStatus(QStringLiteral("已切换当前配置：%1").arg(name), false);

    if (m_activeRuntimeConfigKind == QLatin1String("l3_full")
        || m_decision.tier == QLatin1String("l3_local_tun")
        || m_decision.tier == QLatin1String("l3_local_proxy")
        || m_decision.tier == QLatin1String("forced_local_tun")) {
        evaluateAdaptiveAsync(false, false);
    }
}

void AppController::addSubscriptionProfile(const QString& name, const QString& url)
{
    const QString trimmedUrl = url.trimmed();
    if (!trimmedUrl.startsWith(QLatin1String("http://"), Qt::CaseInsensitive)
        && !trimmedUrl.startsWith(QLatin1String("https://"), Qt::CaseInsensitive)) {
        setStatus(QStringLiteral("订阅地址必须以 http:// 或 https:// 开头"), true);
        return;
    }

    QString proxyServer;
    if (m_coreRunning && !m_tunActive) {
        proxyServer = QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    } else if (!m_coreRunning && m_sysProxyActive) {
        const SystemProxyState st = readSystemProxyState();
        if (st.enabled && !st.server.trimmed().isEmpty()) {
            proxyServer = st.server.trimmed();
        }
    }

    const QString customName = name.trimmed();
    const QPointer<AppController> self(this);
    enqueueTask([this, self, customName, trimmedUrl, proxyServer]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        SubscriptionFetchResult res = MihomoApiClient::downloadSubscription(trimmedUrl, proxyServer, 15000);
        if (!res.ok && !proxyServer.isEmpty()) {
            // Retry directly if local proxy failed
            res = MihomoApiClient::downloadSubscription(trimmedUrl, QString(), 15000);
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, customName, trimmedUrl, res = std::move(res)]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            if (!res.ok || res.yamlContent.trimmed().isEmpty()) {
                const QString errMsg = res.error.isEmpty() ? QStringLiteral("订阅下载失败或内容为空") : res.error;
                self->appendLogLine(QStringLiteral("error"), QStringLiteral("profile"), errMsg);
                self->setStatus(errMsg, true);
                self->endTask();
                return;
            }

            ProfileEntry entry;
            entry.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
            entry.fileName = entry.id + QStringLiteral(".yaml");
            entry.sourceType = QStringLiteral("remote");
            entry.subscriptionUrl = trimmedUrl;
            entry.lastUpdatedUtc = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
            entry.proxyCount = countProxiesInYaml(res.yamlContent);
            entry.usage = res.usage;

            if (!customName.isEmpty()) {
                entry.name = customName;
            } else if (!res.suggestedName.trimmed().isEmpty()) {
                entry.name = res.suggestedName.trimmed();
            } else {
                const QUrl parsed(trimmedUrl);
                entry.name = parsed.host().isEmpty() ? QStringLiteral("远程订阅") : parsed.host();
            }

            QString writeErr;
            const QString destPath = QDir(self->profilesDirPath()).filePath(entry.fileName);
            if (!writeUtf8Atomic(destPath, res.yamlContent, &writeErr)) {
                self->setStatus(writeErr, true);
                self->endTask();
                return;
            }

            self->m_profiles.append(entry);
            self->m_selectedProfileId = entry.id;
            self->saveProfiles();
            self->saveSettings();
            self->m_profileModel->setProfiles(self->m_profiles, self->m_selectedProfileId);
            emit self->profilesChanged();
            emit self->runtimeChanged();
            self->refreshLocalProfilePreview();

            const QString msg = QStringLiteral("已导入订阅「%1」（%2 个节点）").arg(entry.name).arg(entry.proxyCount);
            self->appendLogLine(QStringLiteral("info"), QStringLiteral("profile"), msg);
            self->setStatus(msg, false);
            self->endTask();

            if (self->m_adaptive.enabled
                && (self->m_decision.tier == QLatin1String("l3_local_tun")
                    || self->m_decision.tier == QLatin1String("l3_local_proxy")
                    || self->m_decision.tier == QLatin1String("forced_local_tun"))) {
                self->evaluateAdaptiveAsync(false, false);
            }
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::updateProfileSubscription(const QString& profileId)
{
    const QString targetId = profileId.trimmed().isEmpty() ? m_selectedProfileId : profileId.trimmed();
    QString url;
    QString name;
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == targetId) {
            url = p.subscriptionUrl.trimmed();
            name = p.name;
            break;
        }
    }
    if (url.isEmpty()) {
        setStatus(QStringLiteral("该配置没有订阅 URL，无法在线更新"), true);
        return;
    }

    QString proxyServer;
    if (m_coreRunning && !m_tunActive) {
        proxyServer = QStringLiteral("127.0.0.1:%1").arg(m_adaptive.mixedPort);
    } else if (!m_coreRunning && m_sysProxyActive) {
        const SystemProxyState st = readSystemProxyState();
        if (st.enabled && !st.server.trimmed().isEmpty()) {
            proxyServer = st.server.trimmed();
        }
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, targetId, name, url, proxyServer]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        SubscriptionFetchResult res = MihomoApiClient::downloadSubscription(url, proxyServer, 15000);
        if (!res.ok && !proxyServer.isEmpty()) {
            res = MihomoApiClient::downloadSubscription(url, QString(), 15000);
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, targetId, name, res = std::move(res)]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            int idx = -1;
            for (int i = 0; i < self->m_profiles.size(); ++i) {
                if (self->m_profiles.at(i).id == targetId) {
                    idx = i;
                    break;
                }
            }
            if (idx < 0) {
                self->endTask();
                return;
            }

            if (!res.ok || res.yamlContent.trimmed().isEmpty()) {
                const QString errMsg = res.error.isEmpty() ? QStringLiteral("更新订阅失败") : res.error;
                self->m_profiles[idx].lastError = errMsg;
                self->saveProfiles();
                self->m_profileModel->setProfiles(self->m_profiles, self->m_selectedProfileId);
                emit self->profilesChanged();
                self->appendLogLine(QStringLiteral("error"), QStringLiteral("profile"), errMsg);
                self->setStatus(errMsg, true);
                self->endTask();
                return;
            }

            if (self->m_profiles.at(idx).fileName.isEmpty()) {
                self->m_profiles[idx].fileName = targetId + QStringLiteral(".yaml");
            }
            QString writeErr;
            const QString destPath = QDir(self->profilesDirPath()).filePath(self->m_profiles.at(idx).fileName);
            if (!writeUtf8Atomic(destPath, res.yamlContent, &writeErr)) {
                self->setStatus(writeErr, true);
                self->endTask();
                return;
            }

            self->m_profiles[idx].lastUpdatedUtc = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
            self->m_profiles[idx].proxyCount = countProxiesInYaml(res.yamlContent);
            self->m_profiles[idx].lastError.clear();
            if (res.usage.valid) {
                self->m_profiles[idx].usage = res.usage;
            }
            self->saveProfiles();
            self->m_profileModel->setProfiles(self->m_profiles, self->m_selectedProfileId);
            emit self->profilesChanged();
            if (targetId == self->m_selectedProfileId) {
                self->refreshLocalProfilePreview();
            }

            const QString msg = QStringLiteral("已更新订阅「%1」（%2 个节点）")
                .arg(name).arg(self->m_profiles.at(idx).proxyCount);
            self->appendLogLine(QStringLiteral("info"), QStringLiteral("profile"), msg);
            self->setStatus(msg, false);
            self->endTask();

            if (targetId == self->m_selectedProfileId
                && self->m_coreRunning
                && self->m_activeRuntimeConfigKind == QLatin1String("l3_full")) {
                mutateWorkerState(self.data(), [](WorkerControllerState& st) {
                    st.forceReloadCore = true;
                });
                self->evaluateAdaptiveAsync(false, false);
            }
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::importLocalProfileFile()
{
    if (!isWindowsPlatform()) {
        return;
    }
    std::vector<wchar_t> fileBuf(4096, L'\0');
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner = m_window ? reinterpret_cast<HWND>(m_window->winId()) : nullptr;
    ofn.lpstrFilter = L"YAML 配置文件 (*.yaml;*.yml)\0*.yaml;*.yml\0所有文件 (*.*)\0*.*\0\0";
    ofn.lpstrFile = fileBuf.data();
    ofn.nMaxFile = static_cast<DWORD>(fileBuf.size());
    ofn.lpstrTitle = L"导入 Mihomo / Clash YAML 配置";
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;

    setDialogOpen(true);
    const BOOL picked = ::GetOpenFileNameW(&ofn);
    setDialogOpen(false);
    if (!picked) {
        return;
    }

    const QString filePath = QString::fromWCharArray(fileBuf.data());
    QString readErr;
    const QString content = readUtf8File(filePath, &readErr);
    if (content.trimmed().isEmpty()) {
        setStatus(readErr.isEmpty() ? QStringLiteral("所选 YAML 文件为空") : readErr, true);
        return;
    }

    ProfileEntry entry;
    entry.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    entry.fileName = entry.id + QStringLiteral(".yaml");
    entry.name = QFileInfo(filePath).completeBaseName();
    if (entry.name.trimmed().isEmpty()) {
        entry.name = QStringLiteral("本地配置");
    }
    entry.sourceType = QStringLiteral("local");
    entry.lastUpdatedUtc = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
    entry.proxyCount = countProxiesInYaml(content);

    QString writeErr;
    const QString destPath = QDir(profilesDirPath()).filePath(entry.fileName);
    if (!writeUtf8Atomic(destPath, content, &writeErr)) {
        setStatus(writeErr, true);
        return;
    }

    m_profiles.append(entry);
    m_selectedProfileId = entry.id;
    saveProfiles();
    saveSettings();
    m_profileModel->setProfiles(m_profiles, m_selectedProfileId);
    emit profilesChanged();
    emit runtimeChanged();
    refreshLocalProfilePreview();

    const QString msg = QStringLiteral("已导入本地配置「%1」（%2 个节点）").arg(entry.name).arg(entry.proxyCount);
    appendLogLine(QStringLiteral("info"), QStringLiteral("profile"), msg);
    setStatus(msg, false);

    if (m_adaptive.enabled
        && (m_decision.tier == QLatin1String("l3_local_tun")
            || m_decision.tier == QLatin1String("l3_local_proxy")
            || m_decision.tier == QLatin1String("forced_local_tun"))) {
        evaluateAdaptiveAsync(false, false);
    }
}

void AppController::createDefaultLocalProfile()
{
    const QString yaml = buildDefaultTemplateProfileYaml();
    ProfileEntry entry;
    entry.id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    entry.fileName = entry.id + QStringLiteral(".yaml");

    QString baseName = QStringLiteral("默认本地模板");
    QString candidate = baseName;
    int suffix = 2;
    auto hasName = [this](const QString& n) {
        for (const ProfileEntry& p : m_profiles) {
            if (p.name.compare(n, Qt::CaseInsensitive) == 0) {
                return true;
            }
        }
        return false;
    };
    while (hasName(candidate)) {
        candidate = QStringLiteral("%1 %2").arg(baseName).arg(suffix++);
    }

    entry.name = candidate;
    entry.sourceType = QStringLiteral("local");
    entry.lastUpdatedUtc = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
    entry.proxyCount = countProxiesInYaml(yaml);

    QString writeErr;
    if (!writeUtf8Atomic(QDir(profilesDirPath()).filePath(entry.fileName), yaml, &writeErr)) {
        setStatus(writeErr, true);
        return;
    }

    m_profiles.append(entry);
    m_selectedProfileId = entry.id;
    saveProfiles();
    saveSettings();
    m_profileModel->setProfiles(m_profiles, m_selectedProfileId);
    emit profilesChanged();
    emit runtimeChanged();
    refreshLocalProfilePreview();

    setStatus(QStringLiteral("已创建本地配置「%1」").arg(entry.name), false);
}

void AppController::deleteProfile(const QString& profileId)
{
    int idx = -1;
    for (int i = 0; i < m_profiles.size(); ++i) {
        if (m_profiles.at(i).id == profileId) {
            idx = i;
            break;
        }
    }
    if (idx < 0) {
        return;
    }

    const ProfileEntry removed = m_profiles.takeAt(idx);
    if (!removed.fileName.isEmpty()) {
        QFile::remove(QDir(profilesDirPath()).filePath(removed.fileName));
    }
    const bool removedActive = (m_selectedProfileId == removed.id);
    if (removedActive) {
        m_selectedProfileId = m_profiles.isEmpty() ? QString() : m_profiles.first().id;
    }
    saveProfiles();
    saveSettings();
    m_profileModel->setProfiles(m_profiles, m_selectedProfileId);
    emit profilesChanged();
    emit runtimeChanged();
    refreshLocalProfilePreview();

    setStatus(QStringLiteral("已删除配置「%1」").arg(removed.name), false);
    if (removedActive && m_coreRunning && m_activeRuntimeConfigKind == QLatin1String("l3_full")) {
        evaluateAdaptiveAsync(false, false);
    }
}

QString AppController::readProfileYaml(const QString& profileId) const
{
    const QString targetId = profileId.trimmed().isEmpty() ? m_selectedProfileId : profileId.trimmed();
    for (const ProfileEntry& p : m_profiles) {
        if (p.id == targetId && !p.fileName.isEmpty()) {
            return readUtf8File(QDir(profilesDirPath()).filePath(p.fileName));
        }
    }
    return {};
}

void AppController::saveProfileYaml(const QString& profileId, const QString& yamlText)
{
    const QString targetId = profileId.trimmed().isEmpty() ? m_selectedProfileId : profileId.trimmed();
    int idx = -1;
    for (int i = 0; i < m_profiles.size(); ++i) {
        if (m_profiles.at(i).id == targetId) {
            idx = i;
            break;
        }
    }
    if (idx < 0) {
        setStatus(QStringLiteral("未找到要保存的配置"), true);
        return;
    }

    QString writeErr;
    const QString destPath = QDir(profilesDirPath()).filePath(m_profiles.at(idx).fileName);
    if (!writeUtf8Atomic(destPath, yamlText, &writeErr)) {
        setStatus(writeErr, true);
        return;
    }

    m_profiles[idx].proxyCount = countProxiesInYaml(yamlText);
    m_profiles[idx].lastUpdatedUtc = QDateTime::currentDateTimeUtc().toString(Qt::ISODate);
    m_profiles[idx].lastError.clear();
    saveProfiles();
    m_profileModel->setProfiles(m_profiles, m_selectedProfileId);
    emit profilesChanged();
    if (targetId == m_selectedProfileId) {
        refreshLocalProfilePreview();
    }

    setStatus(QStringLiteral("已保存配置「%1」（%2 个节点）")
                  .arg(m_profiles.at(idx).name).arg(m_profiles.at(idx).proxyCount), false);

    if (targetId == m_selectedProfileId
        && m_coreRunning
        && m_activeRuntimeConfigKind == QLatin1String("l3_full")) {
        mutateWorkerState(this, [](WorkerControllerState& st) {
            st.forceReloadCore = true;
        });
        evaluateAdaptiveAsync(false, false);
    }
}

// ============================================================================
// Proxies & Nodes
// ============================================================================

void AppController::setProxyViewSource(const QString& source)
{
    const QString low = source.trimmed().toLower();
    const QString norm = (low == QLatin1String("gateway") || low == QLatin1String("local"))
        ? low
        : QStringLiteral("auto");
    if (m_proxyViewSource != norm) {
        m_proxyViewSource = norm;
    }
    rebuildDisplayedProxies();

    if (m_effectiveProxySource == QLatin1String("gateway")
        || m_effectiveProxySource == QLatin1String("local_live")) {
        mutateWorkerState(this, [](WorkerControllerState& st) {
            st.pollCounter = 0;
        });
        pollTelemetryAsync();
    }
}

void AppController::selectProxyGroup(const QString& groupName)
{
    if (m_selectedGroupName == groupName) {
        return;
    }
    m_selectedGroupName = groupName;
    syncSelectedGroupNodes();
    emit proxiesChanged();
}

void AppController::selectProxyNode(const QString& groupName, const QString& nodeName)
{
    if (groupName.trimmed().isEmpty() || nodeName.trimmed().isEmpty()) {
        return;
    }
    const bool useLocalLive = (m_effectiveProxySource == QLatin1String("local_live"));
    const bool useGateway = (m_effectiveProxySource == QLatin1String("gateway"));
    if (!useLocalLive && !useGateway) {
        setStatus(QStringLiteral("当前为订阅离线预览，请切至「旁路由网关」或点击「启动本机 TUN」进行实时切换与测速"), false);
        return;
    }

    const GatewayEndpointInfo gw = useGateway
        ? resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv)
        : GatewayEndpointInfo{};
    if (useGateway && !gw.valid) {
        setStatus(QStringLiteral("当前网络未检测到可达的旁路由网关"), true);
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, groupName, nodeName, useLocalLive, gw]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        bool ok = false;
        ProxySnapshotResult snap;
        if (useLocalLive) {
            ok = m_api.selectProxy(groupName, nodeName, &err);
            if (ok) {
                snap = m_api.getProxies();
            }
        } else {
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            ok = sideApi.selectProxy(groupName, nodeName, &err);
            if (ok) {
                snap = sideApi.getProxies();
            }
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, groupName, nodeName, ok, err, useLocalLive, gw, snap = std::move(snap)]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            QList<ProxyGroupInfo>& targetCache = useLocalLive
                ? self->m_localLiveProxyGroups
                : self->m_gatewayProxyGroups;

            if (ok && snap.ok) {
                targetCache = snap.groups;
                if (useLocalLive) {
                    self->m_localApiError.clear();
                } else {
                    self->m_gatewayApiError.clear();
                }
                self->rebuildDisplayedProxies();
            } else if (ok) {
                for (ProxyGroupInfo& g : targetCache) {
                    if (g.name == groupName) {
                        g.current = nodeName;
                        for (ProxyNodeInfo& n : g.nodes) {
                            n.selected = (n.name == nodeName);
                        }
                        break;
                    }
                }
                self->rebuildDisplayedProxies();
            } else if (!useLocalLive && err.contains(QStringLiteral("401"))) {
                self->m_gatewayApiError = formatGatewayApiError(gw, 401, err);
                self->rebuildDisplayedProxies();
            }

            const QString msg = ok
                ? QStringLiteral("已切换「%1」-> %2").arg(groupName, nodeName)
                : QStringLiteral("切换节点失败: %1").arg(err);
            self->appendLogLine(ok ? QStringLiteral("info") : QStringLiteral("error"), QStringLiteral("proxy"), msg);
            self->setStatus(msg, !ok);
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::testGroupDelays(const QString& groupName)
{
    const QString targetGroup = groupName.trimmed().isEmpty() ? m_selectedGroupName : groupName.trimmed();
    if (targetGroup.isEmpty()) {
        return;
    }
    const bool useLocalLive = (m_effectiveProxySource == QLatin1String("local_live"));
    const bool useGateway = (m_effectiveProxySource == QLatin1String("gateway"));
    if (!useLocalLive && !useGateway) {
        setStatus(QStringLiteral("当前为订阅离线预览，请切至「旁路由网关」或点击「启动本机 TUN」进行实时测速"), false);
        return;
    }

    const GatewayEndpointInfo gw = useGateway
        ? resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv)
        : GatewayEndpointInfo{};
    if (useGateway && !gw.valid) {
        setStatus(QStringLiteral("当前网络未检测到可达的旁路由网关"), true);
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, targetGroup, useLocalLive, gw]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        QMap<QString, int> delays;
        if (useLocalLive) {
            delays = m_api.testGroupDelay(
                targetGroup, QStringLiteral("https://www.gstatic.com/generate_204"), 5000, &err);
        } else {
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            delays = sideApi.testGroupDelay(
                targetGroup, QStringLiteral("https://www.gstatic.com/generate_204"), 5000, &err);
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, targetGroup, delays, err, useLocalLive, gw]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            if (!delays.isEmpty() || err.isEmpty()) {
                QList<ProxyGroupInfo>& targetCache = useLocalLive
                    ? self->m_localLiveProxyGroups
                    : self->m_gatewayProxyGroups;
                for (ProxyGroupInfo& g : targetCache) {
                    if (g.name == targetGroup) {
                        for (ProxyNodeInfo& n : g.nodes) {
                            const auto it = delays.constFind(n.name);
                            n.delayMs = (it != delays.constEnd() && it.value() > 0) ? it.value() : 0;
                        }
                        break;
                    }
                }
                self->rebuildDisplayedProxies();
                self->setStatus(QStringLiteral("已完成代理组「%1」延迟测试").arg(targetGroup), false);
            } else {
                if (!useLocalLive && err.contains(QStringLiteral("401"))) {
                    self->m_gatewayApiError = formatGatewayApiError(gw, 401, err);
                    self->rebuildDisplayedProxies();
                }
                self->setStatus(QStringLiteral("代理组测速失败: %1").arg(err), true);
            }
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::testSingleNodeDelay(const QString& nodeName)
{
    if (nodeName.trimmed().isEmpty()) {
        return;
    }
    const bool useLocalLive = (m_effectiveProxySource == QLatin1String("local_live"));
    const bool useGateway = (m_effectiveProxySource == QLatin1String("gateway"));
    if (!useLocalLive && !useGateway) {
        setStatus(QStringLiteral("当前为订阅离线预览，请切至「旁路由网关」或点击「启动本机 TUN」进行实时测速"), false);
        return;
    }

    const GatewayEndpointInfo gw = useGateway
        ? resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv)
        : GatewayEndpointInfo{};
    if (useGateway && !gw.valid) {
        setStatus(QStringLiteral("当前网络未检测到可达的旁路由网关"), true);
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, nodeName, useLocalLive, gw]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        int delay = -1;
        if (useLocalLive) {
            delay = m_api.testProxyDelay(
                nodeName, QStringLiteral("https://www.gstatic.com/generate_204"), 5000, &err);
        } else {
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            delay = sideApi.testProxyDelay(
                nodeName, QStringLiteral("https://www.gstatic.com/generate_204"), 5000, &err);
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, nodeName, delay, err, useLocalLive, gw]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            const int normalized = delay > 0 ? delay : 0;
            QList<ProxyGroupInfo>& targetCache = useLocalLive
                ? self->m_localLiveProxyGroups
                : self->m_gatewayProxyGroups;
            for (ProxyGroupInfo& g : targetCache) {
                for (ProxyNodeInfo& n : g.nodes) {
                    if (n.name == nodeName) {
                        n.delayMs = normalized;
                    }
                }
            }
            if (!useLocalLive && normalized == 0 && err.contains(QStringLiteral("401"))) {
                self->m_gatewayApiError = formatGatewayApiError(gw, 401, err);
            }
            self->rebuildDisplayedProxies();
            self->setStatus(
                normalized > 0
                    ? QStringLiteral("节点「%1」延迟：%2 ms").arg(nodeName).arg(normalized)
                    : QStringLiteral("节点「%1」测速超时").arg(nodeName),
                normalized == 0);
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

// ============================================================================
// Connections & Logs
// ============================================================================

void AppController::closeConnection(const QString& connId)
{
    if (connId.trimmed().isEmpty()) {
        return;
    }
    const bool useLocal = m_coreRunning;
    const GatewayEndpointInfo gw = useLocal
        ? GatewayEndpointInfo{}
        : resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv);
    if (!useLocal && !gw.valid) {
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, connId, useLocal, gw]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        bool ok = false;
        ConnectionsSnapshotResult snap;
        if (useLocal) {
            ok = m_api.closeConnection(connId, &err);
            snap = m_api.getConnections();
        } else {
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            ok = sideApi.closeConnection(connId, &err);
            snap = sideApi.getConnections();
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, ok, err, snap]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            if (snap.ok) {
                self->m_totalUpBytes = snap.totalUploadBytes;
                self->m_totalDownBytes = snap.totalDownloadBytes;
                self->m_allConnections = snap.connections;
                self->rebuildFilteredConnections();
                emit self->connectionsChanged();
                emit self->telemetryChanged();
            }
            if (!ok) {
                self->setStatus(QStringLiteral("关闭连接失败: %1").arg(err), true);
            }
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::closeAllConnections()
{
    const bool useLocal = m_coreRunning;
    const GatewayEndpointInfo gw = useLocal
        ? GatewayEndpointInfo{}
        : resolveGatewayEndpoint(m_adaptive, m_decision, m_lastNetEnv);
    if (!useLocal && !gw.valid) {
        return;
    }

    const QPointer<AppController> self(this);
    enqueueTask([this, self, useLocal, gw]() {
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QString err;
        bool ok = false;
        if (useLocal) {
            ok = m_api.closeAllConnections(&err);
        } else {
            MihomoApiClient sideApi;
            sideApi.configure(gw.host, gw.apiPort, gw.apiSecret);
            ok = sideApi.closeAllConnections(&err);
        }
        if (m_workerStop.load(std::memory_order_acquire)) {
            return;
        }
        QMetaObject::invokeMethod(this, [self, ok, err]() {
            if (!self || self->m_shuttingDown) {
                return;
            }
            if (ok) {
                self->m_allConnections.clear();
                self->rebuildFilteredConnections();
                emit self->connectionsChanged();
                self->setStatus(QStringLiteral("已断开全部活跃连接"), false);
            } else {
                self->setStatus(QStringLiteral("断开连接失败: %1").arg(err), true);
            }
            self->endTask();
        }, Qt::QueuedConnection);
    }, true);
}

void AppController::clearLogs()
{
    m_logModel->clearLogs();
}

// ============================================================================
// Window & Utility Actions
// ============================================================================

void AppController::setAutoStartAdaptive(bool enabled)
{
    if (m_autoStartAdaptive == enabled) {
        return;
    }
    m_autoStartAdaptive = enabled;
    saveSettings();
    emit settingsChanged();
    if (m_protocol) {
        m_protocol->sendSettingsUpdate(QJsonObject{{QStringLiteral("autoStartAdaptive"), m_autoStartAdaptive}});
    }
    setStatus(enabled ? QStringLiteral("已开启启动时自动运行自适应代理")
                      : QStringLiteral("已关闭启动时自动运行自适应代理"), false);
}

void AppController::copyText(const QString& text)
{
    if (QClipboard* cb = QGuiApplication::clipboard()) {
        cb->setText(text);
        setStatus(QStringLiteral("已复制到剪贴板"), false);
    }
}

void AppController::openDataDir()
{
    if (m_dataDir.trimmed().isEmpty()) {
        return;
    }
    QDir().mkpath(m_dataDir);
    if (!isWindowsPlatform()) {
        return;
    }
    const std::wstring nativeDir = QDir::toNativeSeparators(m_dataDir).toStdWString();
    const HINSTANCE res = ::ShellExecuteW(nullptr, L"open", nativeDir.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    if (reinterpret_cast<INT_PTR>(res) <= 32) {
        setStatus(QStringLiteral("无法打开数据目录: %1").arg(QDir::toNativeSeparators(m_dataDir)), true);
    }
}

// ============================================================================
// Internal Model & Status Helpers
// ============================================================================

void AppController::appendLogLine(const QString& level, const QString& source, const QString& message)
{
    const QString trimmed = message.trimmed();
    if (trimmed.isEmpty()) {
        return;
    }
    LogEntry entry;
    entry.timeText = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss"));
    entry.level = level.isEmpty() ? QStringLiteral("info") : level.toLower();
    entry.source = source;
    entry.message = trimmed;
    m_logModel->appendLog(entry);
}

void AppController::setStatus(const QString& message, bool isError)
{
    if (m_statusMessage == message && m_statusError == isError) {
        return;
    }
    m_statusMessage = message;
    m_statusError = isError;
    emit statusChanged();
}

void AppController::rebuildFilteredConnections()
{
    const QString filter = m_connectionFilter.trimmed();
    if (filter.isEmpty()) {
        m_filteredConnections = m_allConnections;
    } else {
        m_filteredConnections.clear();
        m_filteredConnections.reserve(m_allConnections.size());
        for (const ConnectionItem& c : m_allConnections) {
            const QString hay = QStringLiteral("%1 %2 %3 %4 %5")
                .arg(c.host, c.processName, c.chains, c.rule, c.network);
            if (matchesKeywords(hay, filter)) {
                m_filteredConnections.append(c);
            }
        }
    }
    m_connectionModel->setConnections(m_filteredConnections);
}

void AppController::syncSelectedGroupNodes()
{
    for (const ProxyGroupInfo& g : m_proxyGroups) {
        if (g.name == m_selectedGroupName) {
            m_proxyNodeModel->setNodes(g.nodes);
            return;
        }
    }
    if (!m_proxyGroups.isEmpty()) {
        m_selectedGroupName = m_proxyGroups.first().name;
        m_proxyNodeModel->setNodes(m_proxyGroups.first().nodes);
    } else {
        m_selectedGroupName.clear();
        m_proxyNodeModel->setNodes({});
    }
}

void AppController::refreshLocalProfilePreview()
{
    const QString path = activeProfileFilePath();
    if (path.isEmpty() || !QFileInfo::exists(path)) {
        m_localProfilePreviewGroups.clear();
    } else {
        const QString yaml = readUtf8File(path);
        m_localProfilePreviewGroups = yaml.trimmed().isEmpty()
            ? QList<ProxyGroupInfo>{}
            : parseProfileProxiesFromYaml(yaml);
    }
    rebuildDisplayedProxies();
}

void AppController::rebuildDisplayedProxies()
{
    const bool localLiveAvailable = m_coreRunning && (m_activeRuntimeConfigKind == QLatin1String("l3_full"));
    const bool gwAvailable = hasGatewaySource();

    if (m_proxyViewSource == QLatin1String("gateway")) {
        m_effectiveProxySource = QStringLiteral("gateway");
    } else if (m_proxyViewSource == QLatin1String("local")) {
        m_effectiveProxySource = localLiveAvailable
            ? QStringLiteral("local_live")
            : QStringLiteral("local_preview");
    } else {
        if (localLiveAvailable) {
            m_effectiveProxySource = QStringLiteral("local_live");
        } else if (gwAvailable) {
            m_effectiveProxySource = QStringLiteral("gateway");
        } else if (!m_localProfilePreviewGroups.isEmpty()) {
            m_effectiveProxySource = QStringLiteral("local_preview");
        } else {
            m_effectiveProxySource = QStringLiteral("none");
        }
    }

    if (m_effectiveProxySource == QLatin1String("gateway")) {
        m_proxyGroups = m_gatewayProxyGroups;
    } else if (m_effectiveProxySource == QLatin1String("local_live")) {
        m_proxyGroups = m_localLiveProxyGroups;
    } else if (m_effectiveProxySource == QLatin1String("local_preview")) {
        m_proxyGroups = m_localProfilePreviewGroups;
    } else {
        m_proxyGroups.clear();
    }

    m_proxyGroupModel->setGroups(m_proxyGroups);
    syncSelectedGroupNodes();
    emit proxiesChanged();
}

// ============================================================================
// WinShun JSON-RPC Protocol Handlers
// ============================================================================

QJsonArray AppController::buildQueryItems(const QString& text, int limit) const
{
    QJsonArray items;
    auto pushIfMatch = [&](const QJsonObject& obj, const QString& haystack) {
        if (items.size() >= limit) {
            return;
        }
        if (matchesKeywords(haystack, text)) {
            items.append(obj);
        }
    };

    const QString modeLabel = proxyModeDisplayName(m_adaptive.proxyMode);
    const QString statusSub = QStringLiteral("%1 · %2模式 · %3")
        .arg(heroSubtitleText(), modeLabel, heroAddressText());

    pushIfMatch(
        QJsonObject{
            {QStringLiteral("id"), QStringLiteral("open-panel")},
            {QStringLiteral("title"), QStringLiteral("打开 Mihomo 控制面板 · %1").arg(m_decision.tierBadge)},
            {QStringLiteral("subtitle"), statusSub},
            {QStringLiteral("icon"), QStringLiteral("ph:globe-hemisphere-east")},
            {QStringLiteral("score"), 100},
            {QStringLiteral("actions"), QJsonArray{
                QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
            }},
        },
        QStringLiteral("打开 Mihomo 控制面板 仪表盘 panel dashboard px proxy clash 代理 ") + m_decision.tierBadge + QLatin1Char(' ') + statusSub);

    struct ModeItem {
        const char* id;
        const char* title;
        const char* subtitle;
        const char* keywords;
        int score;
    };
    const ModeItem modes[] = {
        {"mode:rule", "切换出站模式：规则 (Rule)", "按规则分流（国内外自动分流，推荐）", "rule 规则 模式 分流 mode", 92},
        {"mode:global", "切换出站模式：全局 (Global)", "所有流量走代理出口", "global 全局 模式 mode", 90},
        {"mode:direct", "切换出站模式：直连 (Direct)", "所有流量直接连接不走代理", "direct 直连 模式 mode", 88},
    };
    for (const auto& m : modes) {
        const QString modeKey = QString::fromLatin1(m.id).mid(5);
        const bool isCurrent = (m_adaptive.proxyMode == modeKey);
        pushIfMatch(
            QJsonObject{
                {QStringLiteral("id"), QString::fromLatin1(m.id)},
                {QStringLiteral("title"), isCurrent ? QStringLiteral("%1 [当前]").arg(QString::fromUtf8(m.title)) : QString::fromUtf8(m.title)},
                {QStringLiteral("subtitle"), QString::fromUtf8(m.subtitle)},
                {QStringLiteral("icon"), isCurrent ? QStringLiteral("ph:check-circle") : QStringLiteral("ph:arrows-left-right")},
                {QStringLiteral("score"), m.score},
                {QStringLiteral("actions"), QJsonArray{
                    QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("切换模式")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                    QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
                }},
            },
            QString::fromUtf8(m.title) + QLatin1Char(' ') + QString::fromUtf8(m.keywords));
    }

    struct OverrideItem {
        const char* id;
        const char* key;
        const char* title;
        const char* subtitle;
        const char* icon;
        const char* keywords;
        int score;
    };
    const OverrideItem overrides[] = {
        {"override:auto", "auto", "自适应模式：自动 (L1 / L2 / L3)", "按物理网卡与旁路由状态自动切换透明待机 / 轻量 TUN 接力 / 本机全量", "ph:magic-wand", "auto 自动 自适应 l1 l2 l3 bypass", 85},
        {"override:force_local", "force_local", "自适应覆写：强制本机 TUN", "忽略旁路由检测，强制拉起本机 Mihomo 核心", "ph:shield-check", "force local tun 强制 本机 接管", 83},
        {"override:force_standby", "force_standby", "自适应覆写：强制待机", "立即停止本机核心并清理插件系统代理", "ph:pause-circle", "standby 强制 待机 停止 stop off", 81},
    };
    for (const auto& o : overrides) {
        const bool isCurrent = (m_adaptiveOverride == QLatin1String(o.key));
        pushIfMatch(
            QJsonObject{
                {QStringLiteral("id"), QString::fromLatin1(o.id)},
                {QStringLiteral("title"), isCurrent ? QStringLiteral("%1 [当前]").arg(QString::fromUtf8(o.title)) : QString::fromUtf8(o.title)},
                {QStringLiteral("subtitle"), QString::fromUtf8(o.subtitle)},
                {QStringLiteral("icon"), QString::fromLatin1(o.icon)},
                {QStringLiteral("score"), o.score},
                {QStringLiteral("actions"), QJsonArray{
                    QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("应用覆写")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                    QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
                }},
            },
            QString::fromUtf8(o.title) + QLatin1Char(' ') + QString::fromUtf8(o.keywords));
    }

    pushIfMatch(
        QJsonObject{
            {QStringLiteral("id"), QStringLiteral("recheck-adaptive")},
            {QStringLiteral("title"), QStringLiteral("立即重新检测网络与旁路由")},
            {QStringLiteral("subtitle"), QStringLiteral("当前层级：%1 · 网关 %2").arg(m_decision.tierBadge, activeGatewayText())},
            {QStringLiteral("icon"), QStringLiteral("ph:arrows-clockwise")},
            {QStringLiteral("score"), 76},
            {QStringLiteral("actions"), QJsonArray{
                QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("立即探测")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
            }},
        },
        QStringLiteral("重测 重新检测 探测 旁路由 网络 recheck probe adaptive"));

    pushIfMatch(
        QJsonObject{
            {QStringLiteral("id"), QStringLiteral("flush-dns")},
            {QStringLiteral("title"), QStringLiteral("刷新 Windows DNS 缓存")},
            {QStringLiteral("subtitle"), QStringLiteral("执行 DnsFlushResolverCache，消除 Fake-IP 残留解析")},
            {QStringLiteral("icon"), QStringLiteral("ph:broom")},
            {QStringLiteral("score"), 74},
            {QStringLiteral("actions"), QJsonArray{
                QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("刷新 DNS")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
            }},
        },
        QStringLiteral("刷新 dns 缓存 flush cache fakeip 清理"));

    // Proxy group inspection & node switching entries
    int groupRank = 0;
    for (const ProxyGroupInfo& g : m_proxyGroups) {
        if (items.size() >= limit) {
            break;
        }
        pushIfMatch(
            QJsonObject{
                {QStringLiteral("id"), QStringLiteral("open-group:") + g.name},
                {QStringLiteral("title"), QStringLiteral("代理组：%1").arg(g.name)},
                {QStringLiteral("subtitle"), QStringLiteral("当前节点：%1 · %2 · 共 %3 个节点").arg(g.current, g.type).arg(g.nodes.size())},
                {QStringLiteral("icon"), QStringLiteral("ph:tree-structure")},
                {QStringLiteral("score"), std::max(30, 70 - groupRank)},
                {QStringLiteral("actions"), QJsonArray{
                    QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("在面板中选择节点")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                    QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
                }},
            },
            QStringLiteral("代理组 节点 proxy group %1 %2").arg(g.name, g.current));
        ++groupRank;

        if (g.selectable && (!text.isEmpty() || groupRank == 1)) {
            int nodeAdded = 0;
            for (const ProxyNodeInfo& n : g.nodes) {
                if (items.size() >= limit) {
                    break;
                }
                if (text.isEmpty() && nodeAdded >= 6) {
                    break;
                }
                const QString delayStr = n.delayMs > 0
                    ? QStringLiteral("%1 ms").arg(n.delayMs)
                    : (n.delayMs == 0 ? QStringLiteral("超时") : QStringLiteral("未测速"));
                pushIfMatch(
                    QJsonObject{
                        {QStringLiteral("id"), encodeNodeActionId(g.name, n.name)},
                        {QStringLiteral("title"), n.selected
                            ? QStringLiteral("节点：%1 [当前]").arg(n.name)
                            : QStringLiteral("切换节点：%1").arg(n.name)},
                        {QStringLiteral("subtitle"), QStringLiteral("代理组 %1 · %2 · %3").arg(g.name, n.type, delayStr)},
                        {QStringLiteral("icon"), n.selected ? QStringLiteral("ph:radio-button") : QStringLiteral("ph:paper-plane-tilt")},
                        {QStringLiteral("score"), std::max(20, 62 - nodeAdded)},
                        {QStringLiteral("actions"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("default")}, {QStringLiteral("title"), QStringLiteral("切换到此节点")}, {QStringLiteral("key"), QStringLiteral("Enter")}},
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("open-panel")}, {QStringLiteral("title"), QStringLiteral("打开控制面板")}, {QStringLiteral("key"), QStringLiteral("Shift+Enter")}},
                        }},
                    },
                    QStringLiteral("节点 切换 node proxy %1 %2 %3").arg(g.name, n.name, n.type));
                ++nodeAdded;
            }
        }
    }

    return items;
}

void AppController::handleMessage(const QJsonValue& id, const QString& method, const QJsonObject& params, bool hasId)
{
    if (method == QLatin1String("initialize")) {
        handleInitialize(id, params, hasId);
    } else if (method == QLatin1String("query")) {
        handleQuery(id, params, hasId);
    } else if (method == QLatin1String("action")) {
        handleAction(id, params, hasId);
    } else if (method == QLatin1String("trayMenu")) {
        handleTrayMenu(id, hasId);
    } else if (method == QLatin1String("menu")) {
        handleMenu(params);
    } else if (method == QLatin1String("showSettings")) {
        if (hasId && m_protocol) {
            m_protocol->respond(id, QJsonObject{});
        }
        showWindow();
    } else if (method == QLatin1String("settingsChanged")) {
        handleSettingsChanged(params);
        if (hasId && m_protocol) {
            m_protocol->respond(id, QJsonObject{});
        }
    } else if (method == QLatin1String("appearance")) {
        handleAppearance(params);
        if (hasId && m_protocol) {
            m_protocol->respond(id, QJsonObject{});
        }
    } else if (method == QLatin1String("cancel")) {
        if (hasId && m_protocol) {
            m_protocol->respond(id, QJsonObject{});
        }
    } else if (method == QLatin1String("shutdown")) {
        handleShutdown(id, hasId);
    } else if (hasId && m_protocol) {
        m_protocol->respondError(id, -32601, QStringLiteral("Method not found: %1").arg(method));
    }
}

void AppController::handleInitialize(const QJsonValue& id, const QJsonObject& params, bool hasId)
{
    m_pluginDir = params.value(QStringLiteral("pluginDir")).toString();
    const QString dataDir = params.value(QStringLiteral("dataDir")).toString();
    if (!dataDir.trimmed().isEmpty()) {
        m_dataDir = dataDir.trimmed();
    }
    if (m_dataDir.trimmed().isEmpty()) {
        m_dataDir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    }

    locateCoreBinary();
    loadAllState();

    if (params.contains(QStringLiteral("settings")) && params.value(QStringLiteral("settings")).isObject()) {
        const QJsonObject s = params.value(QStringLiteral("settings")).toObject();
        if (s.contains(QStringLiteral("autoStartAdaptive"))) {
            m_autoStartAdaptive = s.value(QStringLiteral("autoStartAdaptive")).toBool(true);
            saveSettings();
        }
    }

    const QString locale = params.value(QStringLiteral("locale")).toString(QStringLiteral("zh"));
    const QString themeStr = params.value(QStringLiteral("theme")).toString(QStringLiteral("dark"));
    const QJsonObject appearance = params.value(QStringLiteral("appearance")).toObject();
    m_theme->update(ThemeData::fromAppearance(locale, themeStr, appearance));

    emit settingsChanged();
    emit adaptiveChanged();
    emit runtimeChanged();
    m_initialized = true;

    // Always respond immediately without blocking on subprocess or network probes
    if (hasId && m_protocol) {
        m_protocol->respond(id, QJsonObject{
            {QStringLiteral("protocol"), 1},
            {QStringLiteral("protocolVersion"), QStringLiteral("1")},
            {QStringLiteral("name"), QStringLiteral("Mihomo 自适应代理")},
        });
    }

    startShowTriggerWatch();
    syncNetworkWatcherState();

    const QPointer<AppController> self(this);
    if (m_process.executableExists()) {
        enqueueTask([this, self]() {
            if (m_workerStop.load(std::memory_order_acquire)) {
                return;
            }
            const QString ver = m_process.queryCoreVersion();
            if (m_workerStop.load(std::memory_order_acquire) || ver.isEmpty()) {
                return;
            }
            QMetaObject::invokeMethod(this, [self, ver]() {
                if (!self || self->m_shuttingDown) {
                    return;
                }
                self->m_coreVersionText = ver;
                emit self->runtimeChanged();
            }, Qt::QueuedConnection);
        }, false);
    }

    if (m_autoStartAdaptive && m_adaptive.enabled) {
        evaluateAdaptiveAsync(false, false);
    }

    QTimer::singleShot(3000, this, [this]() {
        if (!m_shuttingDown && (!m_window || !m_window->isVisible())) {
            trimProcessWorkingSet();
        }
    });
}

void AppController::handleQuery(const QJsonValue& id, const QJsonObject& params, bool hasId)
{
    if (!hasId || !m_protocol) {
        return;
    }
    const QString text = params.value(QStringLiteral("text")).toString().trimmed();
    const int limit = qBound(1, params.value(QStringLiteral("limit")).toInt(30), 200);
    const QJsonArray items = buildQueryItems(text, limit);
    m_protocol->respond(id, QJsonObject{
        {QStringLiteral("items"), items},
        {QStringLiteral("rerun"), 0},
        {QStringLiteral("cache"), 0},
    });
}

void AppController::handleAction(const QJsonValue& id, const QJsonObject& params, bool hasId)
{
    auto replyEffects = [this, id, hasId](const QJsonArray& effects) {
        if (hasId && m_protocol) {
            m_protocol->respond(id, QJsonObject{{QStringLiteral("effects"), effects}});
        }
    };
    auto notifyEffect = [](const QString& text) {
        return QJsonObject{{QStringLiteral("type"), QStringLiteral("notify")}, {QStringLiteral("text"), text}};
    };
    auto hideEffect = []() {
        return QJsonObject{{QStringLiteral("type"), QStringLiteral("hide")}};
    };

    const QString act = params.value(QStringLiteral("action")).toString();
    const QString itemId = params.value(QStringLiteral("item")).toObject().value(QStringLiteral("id")).toString();

    if (act == QLatin1String("open-panel") || itemId == QLatin1String("open-panel")) {
        QMetaObject::invokeMethod(this, [this]() { showWindow(); }, Qt::QueuedConnection);
        replyEffects({hideEffect()});
        return;
    }

    if (itemId.startsWith(QLatin1String("mode:"))) {
        const QString mode = normalizeProxyMode(itemId.mid(5));
        setProxyMode(mode);
        replyEffects({notifyEffect(QStringLiteral("已切换出站模式：%1").arg(proxyModeDisplayName(mode))), hideEffect()});
        return;
    }

    if (itemId.startsWith(QLatin1String("override:"))) {
        const QString ov = itemId.mid(9);
        setAdaptiveOverride(ov);
        const QString label = ov == QLatin1String("force_local")
            ? QStringLiteral("已切换至强制本机 TUN")
            : (ov == QLatin1String("force_standby")
                ? QStringLiteral("已切换至强制待机")
                : QStringLiteral("已恢复 L1/L2/L3 智能自适应自动模式"));
        replyEffects({notifyEffect(label), hideEffect()});
        return;
    }

    if (itemId == QLatin1String("recheck-adaptive")) {
        triggerAdaptiveCheckNow(true);
        replyEffects({notifyEffect(QStringLiteral("正在重新检测物理网络与旁路由…")), hideEffect()});
        return;
    }

    if (itemId == QLatin1String("flush-dns")) {
        flushDnsNow();
        replyEffects({notifyEffect(QStringLiteral("正在刷新 Windows DNS 缓存…")), hideEffect()});
        return;
    }

    if (itemId.startsWith(QLatin1String("open-group:"))) {
        const QString groupName = itemId.mid(11);
        QMetaObject::invokeMethod(this, [this, groupName]() {
            selectProxyGroup(groupName);
            showWindow();
            openPage(1);
        }, Qt::QueuedConnection);
        replyEffects({hideEffect()});
        return;
    }

    QString groupName;
    QString nodeName;
    if (decodeNodeActionId(itemId, &groupName, &nodeName)) {
        selectProxyNode(groupName, nodeName);
        replyEffects({notifyEffect(QStringLiteral("正在切换「%1」-> %2").arg(groupName, nodeName)), hideEffect()});
        return;
    }

    replyEffects({notifyEffect(QStringLiteral("未知操作项：%1").arg(itemId)), hideEffect()});
}

void AppController::handleTrayMenu(const QJsonValue& id, bool hasId)
{
    if (!hasId || !m_protocol) {
        return;
    }

    const QString header = QStringLiteral("Mihomo · %1 · %2模式")
        .arg(m_decision.tierBadge, proxyModeDisplayName(m_adaptive.proxyMode));

    QJsonArray items;
    items.append(QJsonObject{
        {QStringLiteral("title"), header},
        {QStringLiteral("enabled"), false},
    });
    items.append(QJsonObject{});

    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("mode:rule")},
        {QStringLiteral("title"), QStringLiteral("规则模式 (Rule)")},
        {QStringLiteral("checked"), m_adaptive.proxyMode == QLatin1String("rule")},
    });
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("mode:global")},
        {QStringLiteral("title"), QStringLiteral("全局模式 (Global)")},
        {QStringLiteral("checked"), m_adaptive.proxyMode == QLatin1String("global")},
    });
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("mode:direct")},
        {QStringLiteral("title"), QStringLiteral("直连模式 (Direct)")},
        {QStringLiteral("checked"), m_adaptive.proxyMode == QLatin1String("direct")},
    });

    items.append(QJsonObject{});
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("override:auto")},
        {QStringLiteral("title"), QStringLiteral("自适应：自动 (L1/L2/L3)")},
        {QStringLiteral("checked"), m_adaptiveOverride == QLatin1String("auto")},
    });
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("override:force_local")},
        {QStringLiteral("title"), QStringLiteral("自适应：强制本机 TUN")},
        {QStringLiteral("checked"), m_adaptiveOverride == QLatin1String("force_local")},
    });
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("override:force_standby")},
        {QStringLiteral("title"), QStringLiteral("自适应：强制待机")},
        {QStringLiteral("checked"), m_adaptiveOverride == QLatin1String("force_standby")},
    });

    items.append(QJsonObject{});
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("recheck-adaptive")},
        {QStringLiteral("title"), QStringLiteral("立即重测网络环境")},
    });
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("flush-dns")},
        {QStringLiteral("title"), QStringLiteral("刷新 DNS 缓存")},
    });

    items.append(QJsonObject{});
    items.append(QJsonObject{
        {QStringLiteral("id"), QStringLiteral("open")},
        {QStringLiteral("title"), QStringLiteral("打开控制面板")},
    });

    m_protocol->respond(id, QJsonObject{{QStringLiteral("items"), items}});
}

void AppController::handleMenu(const QJsonObject& params)
{
    const QString menuId = params.value(QStringLiteral("id")).toString();
    if (menuId == QLatin1String("open") || menuId == QLatin1String("open-panel")) {
        showWindow();
        return;
    }
    if (menuId.startsWith(QLatin1String("mode:"))) {
        const QString mode = normalizeProxyMode(menuId.mid(5));
        setProxyMode(mode);
        if (m_protocol) {
            m_protocol->notifyUser(QStringLiteral("出站模式已切换为：%1").arg(proxyModeDisplayName(mode)));
        }
        return;
    }
    if (menuId.startsWith(QLatin1String("override:"))) {
        const QString ov = menuId.mid(9);
        setAdaptiveOverride(ov);
        if (m_protocol) {
            const QString msg = ov == QLatin1String("force_local")
                ? QStringLiteral("已切换至强制本机 TUN")
                : (ov == QLatin1String("force_standby")
                    ? QStringLiteral("已切换至强制待机")
                    : QStringLiteral("已恢复 L1/L2/L3 自适应自动模式"));
            m_protocol->notifyUser(msg);
        }
        return;
    }
    if (menuId == QLatin1String("recheck-adaptive")) {
        triggerAdaptiveCheckNow(true);
        if (m_protocol) {
            m_protocol->notifyUser(QStringLiteral("正在重新检测物理网络与旁路由…"));
        }
        return;
    }
    if (menuId == QLatin1String("flush-dns")) {
        flushDnsNow();
        if (m_protocol) {
            m_protocol->notifyUser(QStringLiteral("正在刷新 Windows DNS 缓存…"));
        }
        return;
    }
}

void AppController::handleSettingsChanged(const QJsonObject& params)
{
    const QJsonObject obj = params.contains(QStringLiteral("settings"))
        ? params.value(QStringLiteral("settings")).toObject()
        : params;
    if (obj.contains(QStringLiteral("autoStartAdaptive"))) {
        m_autoStartAdaptive = obj.value(QStringLiteral("autoStartAdaptive")).toBool(true);
        saveSettings();
        emit settingsChanged();
    }
}

void AppController::handleAppearance(const QJsonObject& params)
{
    const QString locale = params.value(QStringLiteral("locale")).toString();
    const QString themeStr = params.value(QStringLiteral("theme")).toString();
    m_theme->update(ThemeData::fromAppearance(locale, themeStr, params));
    if (m_window) {
        applyWindowChrome(m_window.data(), m_theme->data());
    }
}

void AppController::handleShutdown(const QJsonValue& id, bool hasId)
{
    beginShutdown();
    if (hasId && m_protocol) {
        m_protocol->respond(id, QJsonObject{});
    }
    QCoreApplication::quit();
}

} // namespace mh
