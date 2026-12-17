#pragma once

#include "core/LanDetector.h"
#include "core/MihomoApiClient.h"
#include "core/MihomoModels.h"
#include "core/MihomoProcess.h"
#include "ui/ProxyModels.h"
#include "ui/ThemeObject.h"

#include <QJsonArray>
#include <QJsonObject>
#include <QJsonValue>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>
#include <condition_variable>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>

class QFileSystemWatcher;
class QQmlApplicationEngine;
class QQuickWindow;
class QTimer;

namespace mh {

class Protocol;

class AppController : public QObject {
    Q_OBJECT
    Q_PROPERTY(mh::ThemeObject* theme READ theme CONSTANT)
    Q_PROPERTY(mh::ProfileListModel* profileModel READ profileModel CONSTANT)
    Q_PROPERTY(mh::ProxyGroupListModel* proxyGroupModel READ proxyGroupModel CONSTANT)
    Q_PROPERTY(mh::ProxyNodeListModel* proxyNodeModel READ proxyNodeModel CONSTANT)
    Q_PROPERTY(mh::ConnectionListModel* connectionModel READ connectionModel CONSTANT)
    Q_PROPERTY(mh::LogListModel* logModel READ logModel CONSTANT)

    Q_PROPERTY(bool isElevated READ isElevated CONSTANT)
    Q_PROPERTY(bool standaloneMode READ standaloneMode CONSTANT)
    Q_PROPERTY(bool hardwareAccelerated READ hardwareAccelerated CONSTANT)
    Q_PROPERTY(int activeTab READ activeTab WRITE setActiveTab NOTIFY activeTabChanged)
    Q_PROPERTY(QString toolsSubpage READ toolsSubpage WRITE setToolsSubpage NOTIFY toolsSubpageChanged)
    Q_PROPERTY(bool shuttingDown READ shuttingDown NOTIFY shuttingDownChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool dialogOpen READ dialogOpen WRITE setDialogOpen NOTIFY dialogOpenChanged)
    Q_PROPERTY(QString appVersion READ appVersion CONSTANT)
    Q_PROPERTY(QString coreVersionText READ coreVersionText NOTIFY runtimeChanged)
    Q_PROPERTY(bool coreBinaryAvailable READ coreBinaryAvailable NOTIFY runtimeChanged)
    Q_PROPERTY(QString dataDirPath READ dataDirPath NOTIFY settingsChanged)
    Q_PROPERTY(bool autoStartAdaptive READ autoStartAdaptive NOTIFY settingsChanged)

    // Hero & Runtime State
    Q_PROPERTY(bool coreRunning READ coreRunning NOTIFY runtimeChanged)
    Q_PROPERTY(bool proxyActive READ proxyActive NOTIFY runtimeChanged)
    Q_PROPERTY(QString activeTier READ activeTier NOTIFY adaptiveChanged)
    Q_PROPERTY(QString activeTierBadge READ activeTierBadge NOTIFY adaptiveChanged)
    Q_PROPERTY(QString adaptiveReason READ adaptiveReason NOTIFY adaptiveChanged)
    Q_PROPERTY(QString adaptiveOverride READ adaptiveOverride NOTIFY adaptiveChanged)
    Q_PROPERTY(bool adaptiveProbing READ adaptiveProbing NOTIFY adaptiveChanged)
    Q_PROPERTY(QString heroAddressText READ heroAddressText NOTIFY runtimeChanged)
    Q_PROPERTY(QString heroSubtitleText READ heroSubtitleText NOTIFY runtimeChanged)
    Q_PROPERTY(QString uptimeText READ uptimeText NOTIFY telemetryChanged)
    Q_PROPERTY(QString intranetIp READ intranetIp NOTIFY adaptiveChanged)
    Q_PROPERTY(QString activeGatewayText READ activeGatewayText NOTIFY adaptiveChanged)

    // Control strip
    Q_PROPERTY(QString proxyMode READ proxyMode NOTIFY runtimeChanged)
    Q_PROPERTY(bool tunEnabled READ tunEnabled NOTIFY runtimeChanged)
    Q_PROPERTY(bool systemProxyEnabled READ systemProxyEnabled NOTIFY runtimeChanged)
    Q_PROPERTY(bool allowLan READ allowLan NOTIFY settingsChanged)

    // Traffic & Sparklines
    Q_PROPERTY(QString upSpeedText READ upSpeedText NOTIFY telemetryChanged)
    Q_PROPERTY(QString downSpeedText READ downSpeedText NOTIFY telemetryChanged)
    Q_PROPERTY(QString peakUpSpeedText READ peakUpSpeedText NOTIFY telemetryChanged)
    Q_PROPERTY(QString peakDownSpeedText READ peakDownSpeedText NOTIFY telemetryChanged)
    Q_PROPERTY(QString totalUpText READ totalUpText NOTIFY telemetryChanged)
    Q_PROPERTY(QString totalDownText READ totalDownText NOTIFY telemetryChanged)
    Q_PROPERTY(QVariantList upHistory READ upHistory NOTIFY telemetryChanged)
    Q_PROPERTY(QVariantList downHistory READ downHistory NOTIFY telemetryChanged)

    // Service health & memory Bento cards
    Q_PROPERTY(int antigravityLatencyMs READ antigravityLatencyMs NOTIFY healthChanged)
    Q_PROPERTY(int githubLatencyMs READ githubLatencyMs NOTIFY healthChanged)
    Q_PROPERTY(int sideRouterLatencyMs READ sideRouterLatencyMs NOTIFY healthChanged)
    Q_PROPERTY(bool healthChecking READ healthChecking NOTIFY healthChanged)
    Q_PROPERTY(double appMemoryMb READ appMemoryMb NOTIFY telemetryChanged)
    Q_PROPERTY(double coreMemoryMb READ coreMemoryMb NOTIFY telemetryChanged)
    Q_PROPERTY(double totalMemoryMb READ totalMemoryMb NOTIFY telemetryChanged)

    // Active Profile summary & Proxy Group selection
    Q_PROPERTY(QString selectedProfileId READ selectedProfileId NOTIFY profilesChanged)
    Q_PROPERTY(QVariantMap selectedProfileSummary READ selectedProfileSummary NOTIFY profilesChanged)
    Q_PROPERTY(QString selectedGroupName READ selectedGroupName NOTIFY proxiesChanged)
    Q_PROPERTY(int proxyGroupCount READ proxyGroupCount NOTIFY proxiesChanged)
    Q_PROPERTY(QString proxyViewSource READ proxyViewSource NOTIFY proxiesChanged)
    Q_PROPERTY(QString effectiveProxySource READ effectiveProxySource NOTIFY proxiesChanged)
    Q_PROPERTY(bool hasGatewaySource READ hasGatewaySource NOTIFY proxiesChanged)
    Q_PROPERTY(QString gatewaySourceLabel READ gatewaySourceLabel NOTIFY proxiesChanged)
    Q_PROPERTY(QString localSourceLabel READ localSourceLabel NOTIFY proxiesChanged)
    Q_PROPERTY(QString proxySourceText READ proxySourceText NOTIFY proxiesChanged)
    Q_PROPERTY(bool proxyInteractive READ proxyInteractive NOTIFY proxiesChanged)
    Q_PROPERTY(QString proxyApiError READ proxyApiError NOTIFY proxiesChanged)
    Q_PROPERTY(int connectionCount READ connectionCount NOTIFY connectionsChanged)
    Q_PROPERTY(QString connectionFilter READ connectionFilter WRITE setConnectionFilter NOTIFY connectionsChanged)

    // Adaptive settings & network snapshot
    Q_PROPERTY(QVariantMap adaptiveSettings READ adaptiveSettings NOTIFY adaptiveChanged)
    Q_PROPERTY(QVariantMap detectedNetworkInfo READ detectedNetworkInfo NOTIFY adaptiveChanged)

    // Status toast
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusChanged)
    Q_PROPERTY(bool statusError READ statusError NOTIFY statusChanged)

public:
    explicit AppController(
        Protocol* protocol,
        QString dataDir,
        bool standaloneMode,
        QObject* parent = nullptr);
    ~AppController() override;

    ThemeObject* theme() const { return m_theme; }
    ProfileListModel* profileModel() const { return m_profileModel; }
    ProxyGroupListModel* proxyGroupModel() const { return m_proxyGroupModel; }
    ProxyNodeListModel* proxyNodeModel() const { return m_proxyNodeModel; }
    ConnectionListModel* connectionModel() const { return m_connectionModel; }
    LogListModel* logModel() const { return m_logModel; }

    bool isElevated() const { return m_isElevated; }
    bool standaloneMode() const { return m_standaloneMode; }
    bool hardwareAccelerated() const { return m_hardwareAccelerated; }
    int activeTab() const { return m_activeTab; }
    void setActiveTab(int tabIndex);
    QString toolsSubpage() const { return m_toolsSubpage; }
    void setToolsSubpage(const QString& subpage);
    bool shuttingDown() const { return m_shuttingDown; }
    bool busy() const { return m_pendingTasks > 0; }
    bool dialogOpen() const { return m_dialogOpen; }
    QString appVersion() const { return QStringLiteral("0.2.0"); }
    QString coreVersionText() const { return m_coreVersionText; }
    bool coreBinaryAvailable() const { return m_process.executableExists(); }
    QString dataDirPath() const { return m_dataDir; }
    bool autoStartAdaptive() const { return m_autoStartAdaptive; }

    bool coreRunning() const { return m_coreRunning; }
    bool proxyActive() const;
    QString activeTier() const { return m_decision.tier; }
    QString activeTierBadge() const { return m_decision.tierBadge; }
    QString adaptiveReason() const { return m_decision.reason; }
    QString adaptiveOverride() const { return m_adaptiveOverride; }
    bool adaptiveProbing() const { return m_adaptiveProbing; }
    QString heroAddressText() const;
    QString heroSubtitleText() const;
    QString uptimeText() const;
    QString intranetIp() const;
    QString activeGatewayText() const;

    QString proxyMode() const { return m_adaptive.proxyMode; }
    bool tunEnabled() const { return m_tunActive; }
    bool systemProxyEnabled() const { return m_sysProxyActive; }
    bool allowLan() const { return m_adaptive.allowLan; }

    QString upSpeedText() const { return formatHumanSpeed(m_lastUpSpeed); }
    QString downSpeedText() const { return formatHumanSpeed(m_lastDownSpeed); }
    QString peakUpSpeedText() const { return formatHumanSpeed(m_peakUpSpeed); }
    QString peakDownSpeedText() const { return formatHumanSpeed(m_peakDownSpeed); }
    QString totalUpText() const { return formatHumanBytes(m_totalUpBytes); }
    QString totalDownText() const { return formatHumanBytes(m_totalDownBytes); }
    QVariantList upHistory() const { return m_upHistory; }
    QVariantList downHistory() const { return m_downHistory; }

    int antigravityLatencyMs() const { return m_antigravityLatencyMs; }
    int githubLatencyMs() const { return m_githubLatencyMs; }
    int sideRouterLatencyMs() const { return m_sideRouterLatencyMs; }
    bool healthChecking() const { return m_healthChecking; }
    double appMemoryMb() const { return m_appMemoryMb; }
    double coreMemoryMb() const { return m_coreMemoryMb; }
    double totalMemoryMb() const { return m_appMemoryMb + m_coreMemoryMb; }

    QString selectedProfileId() const { return m_selectedProfileId; }
    QVariantMap selectedProfileSummary() const;
    QString selectedGroupName() const { return m_selectedGroupName; }
    int proxyGroupCount() const { return static_cast<int>(m_proxyGroups.size()); }
    QString proxyViewSource() const { return m_proxyViewSource; }
    QString effectiveProxySource() const { return m_effectiveProxySource; }
    bool hasGatewaySource() const;
    QString gatewaySourceLabel() const;
    QString localSourceLabel() const;
    QString proxySourceText() const;
    bool proxyInteractive() const;
    QString proxyApiError() const;
    int connectionCount() const { return static_cast<int>(m_filteredConnections.size()); }
    QString connectionFilter() const { return m_connectionFilter; }
    void setConnectionFilter(const QString& filter);

    QVariantMap adaptiveSettings() const { return m_adaptive.toVariantMap(); }
    QVariantMap detectedNetworkInfo() const { return m_lastNetEnv.toVariantMap(); }

    QString statusMessage() const { return m_statusMessage; }
    bool statusError() const { return m_statusError; }

    // Dashboard & Runtime actions
    Q_INVOKABLE void togglePrimaryRun();
    Q_INVOKABLE void setProxyMode(const QString& mode);
    Q_INVOKABLE void toggleTun(bool enabled);
    Q_INVOKABLE void toggleSystemProxy(bool enabled);
    Q_INVOKABLE void toggleAllowLan(bool enabled);
    Q_INVOKABLE void flushDnsNow();
    Q_INVOKABLE void checkServiceHealthNow();
    Q_INVOKABLE void refreshAllNow();

    // Adaptive L1/L2/L3 controls
    Q_INVOKABLE void setAdaptiveOverride(const QString& mode);
    Q_INVOKABLE void startLocalCoreNow();
    Q_INVOKABLE void saveAdaptiveSettings(const QVariantMap& cfg);
    Q_INVOKABLE void triggerAdaptiveCheckNow(bool forceProbe = true);
    Q_INVOKABLE void addTrustedGatewayMac(const QString& mac);
    Q_INVOKABLE void addTrustedSsid(const QString& ssid);

    // Profiles
    Q_INVOKABLE void selectProfile(const QString& profileId);
    Q_INVOKABLE void addSubscriptionProfile(const QString& name, const QString& url);
    Q_INVOKABLE void updateProfileSubscription(const QString& profileId);
    Q_INVOKABLE void importLocalProfileFile();
    Q_INVOKABLE void createDefaultLocalProfile();
    Q_INVOKABLE void deleteProfile(const QString& profileId);
    Q_INVOKABLE QString readProfileYaml(const QString& profileId) const;
    Q_INVOKABLE void saveProfileYaml(const QString& profileId, const QString& yamlText);

    // Proxies & Nodes
    Q_INVOKABLE void setProxyViewSource(const QString& source);
    Q_INVOKABLE void selectProxyGroup(const QString& groupName);
    Q_INVOKABLE void selectProxyNode(const QString& groupName, const QString& nodeName);
    Q_INVOKABLE void testGroupDelays(const QString& groupName);
    Q_INVOKABLE void testSingleNodeDelay(const QString& nodeName);

    // Connections & Logs
    Q_INVOKABLE void closeConnection(const QString& connId);
    Q_INVOKABLE void closeAllConnections();
    Q_INVOKABLE void clearLogs();

    // Window & Utils
    Q_INVOKABLE void setAutoStartAdaptive(bool enabled);
    Q_INVOKABLE void copyText(const QString& text);
    Q_INVOKABLE void openDataDir();
    Q_INVOKABLE void showWindow();
    Q_INVOKABLE void hideWindow();
    Q_INVOKABLE void setDialogOpen(bool open);
    Q_INVOKABLE void openPage(int tabIndex, const QString& subpage = QString());

signals:
    void activeTabChanged();
    void toolsSubpageChanged();
    void shuttingDownChanged();
    void busyChanged();
    void dialogOpenChanged();
    void settingsChanged();
    void runtimeChanged();
    void adaptiveChanged();
    void telemetryChanged();
    void healthChanged();
    void profilesChanged();
    void proxiesChanged();
    void connectionsChanged();
    void statusChanged();
    void navigateTabRequested(int tabIndex);

private:
    void startWorker();
    void stopWorker();
    void enqueueTask(std::function<void()> task, bool trackBusy = true);
    void beginTask();
    void endTask();
    void beginShutdown();
    bool ensureWindow();
    void releaseWindowResources();
    void startShowTriggerWatch();
    void stopShowTriggerWatch();
    void consumeShowTrigger();

    void locateCoreBinary();
    void loadAllState();
    void saveSettings() const;
    void saveProfiles() const;
    void saveAdaptiveSettingsToDisk() const;
    QString profilesDirPath() const;
    QString runtimeWorkDirPath() const;
    QString activeProfileFilePath() const;
    void syncNetworkWatcherState();
    void scheduleAdaptiveCheck(int delayMs);
    void evaluateAdaptiveAsync(bool notifyOnChange, bool forceProbe);
    void applyAdaptiveDecisionOnWorker(const AdaptiveDecision& next, bool notifyUser);
    void pollTelemetryAsync();
    void appendLogLine(const QString& level, const QString& source, const QString& message);
    void setStatus(const QString& message, bool isError);
    void rebuildFilteredConnections();
    void syncSelectedGroupNodes();
    void refreshLocalProfilePreview();
    void rebuildDisplayedProxies();

    // WinShun JSON-RPC handlers
    void handleMessage(const QJsonValue& id, const QString& method, const QJsonObject& params, bool hasId);
    void handleInitialize(const QJsonValue& id, const QJsonObject& params, bool hasId);
    void handleQuery(const QJsonValue& id, const QJsonObject& params, bool hasId);
    void handleAction(const QJsonValue& id, const QJsonObject& params, bool hasId);
    void handleTrayMenu(const QJsonValue& id, bool hasId);
    void handleMenu(const QJsonObject& params);
    void handleSettingsChanged(const QJsonObject& params);
    void handleAppearance(const QJsonObject& params);
    void handleShutdown(const QJsonValue& id, bool hasId);
    QJsonArray buildQueryItems(const QString& text, int limit) const;

    QPointer<Protocol> m_protocol;
    QString m_pluginDir;
    QString m_dataDir;
    bool m_standaloneMode = false;
    bool m_hardwareAccelerated = false;
    bool m_isElevated = false;
    int m_activeTab = 0;
    QString m_toolsSubpage;
    bool m_initialized = false;
    bool m_shuttingDown = false;
    bool m_shutdownDone = false;
    bool m_dialogOpen = false;
    bool m_autoStartAdaptive = true;
    bool m_statusError = false;
    int m_pendingTasks = 0;

    bool m_coreRunning = false;
    bool m_tunActive = false;
    bool m_sysProxyActive = false;
    bool m_sysProxyOwnedByPlugin = false;
    bool m_adaptiveProbing = false;
    bool m_healthChecking = false;

    QString m_coreVersionText = QStringLiteral("Mihomo Meta");
    QString m_controllerSecret;
    QString m_adaptiveOverride = QStringLiteral("auto"); // "auto" | "force_local" | "force_standby"
    QString m_selectedProfileId;
    QString m_selectedGroupName;
    QString m_proxyViewSource = QStringLiteral("auto"); // "auto" | "gateway" | "local"
    QString m_effectiveProxySource = QStringLiteral("none"); // "gateway" | "local_live" | "local_preview" | "none"
    QString m_gatewayApiError;
    QString m_localApiError;
    QString m_connectionFilter;
    QString m_statusMessage = QStringLiteral("就绪");
    QString m_activeRuntimeConfigKind = QStringLiteral("none");
    QString m_activeRelayEndpoint;

    quint64 m_lastUpSpeed = 0;
    quint64 m_lastDownSpeed = 0;
    quint64 m_peakUpSpeed = 0;
    quint64 m_peakDownSpeed = 0;
    quint64 m_totalUpBytes = 0;
    quint64 m_totalDownBytes = 0;
    QString m_lastTrafficSourceKey;
    qint64 m_lastTrafficSampleMs = 0;
    quint64 m_lastTrafficSampleUp = 0;
    quint64 m_lastTrafficSampleDown = 0;
    QVariantList m_upHistory;
    QVariantList m_downHistory;

    int m_antigravityLatencyMs = -1;
    int m_githubLatencyMs = -1;
    int m_sideRouterLatencyMs = -1;
    double m_appMemoryMb = 0.0;
    double m_coreMemoryMb = 0.0;

    AdaptiveSettings m_adaptive = AdaptiveSettings::defaults();
    NetworkEnvironmentSnapshot m_lastNetEnv;
    AdaptiveDecision m_decision;
    QList<ProfileEntry> m_profiles;
    QList<ProxyGroupInfo> m_proxyGroups;
    QList<ProxyGroupInfo> m_gatewayProxyGroups;
    QList<ProxyGroupInfo> m_localLiveProxyGroups;
    QList<ProxyGroupInfo> m_localProfilePreviewGroups;
    QList<ConnectionItem> m_allConnections;
    QList<ConnectionItem> m_filteredConnections;

    ThemeObject* m_theme = nullptr;
    ProfileListModel* m_profileModel = nullptr;
    ProxyGroupListModel* m_proxyGroupModel = nullptr;
    ProxyNodeListModel* m_proxyNodeModel = nullptr;
    ConnectionListModel* m_connectionModel = nullptr;
    LogListModel* m_logModel = nullptr;

    MihomoProcess m_process;
    MihomoApiClient m_api;
    std::unique_ptr<NetworkChangeWatcher> m_netWatcher;

    QTimer* m_pollTimer = nullptr;
    QTimer* m_netDebounceTimer = nullptr;
    QTimer* m_netPeriodicTimer = nullptr;
    QTimer* m_uiReleaseTimer = nullptr;
    QFileSystemWatcher* m_triggerWatcher = nullptr;
    std::unique_ptr<QQmlApplicationEngine> m_engine;
    QPointer<QQuickWindow> m_window;

    std::atomic<bool> m_pollInFlight{false};
    std::atomic<bool> m_pollQueued{false};
    std::atomic<bool> m_evalInFlight{false};
    std::atomic<bool> m_workerStop{false};
    std::mutex m_workerMutex;
    std::condition_variable m_workerCv;
    std::deque<std::function<void()>> m_workerQueue;
    std::thread m_workerThread;
};

} // namespace mh
