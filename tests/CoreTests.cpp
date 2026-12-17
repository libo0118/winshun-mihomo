#include "core/LanDetector.h"
#include "core/MihomoModels.h"
#include "core/SystemProxy.h"
#include "core/YamlMerger.h"

#include <QCoreApplication>
#include <QJsonObject>
#include <QString>
#include <QVariantMap>

#include <cstdlib>
#include <iostream>

namespace {

int g_failures = 0;

void check(bool cond, const char* expr, int line, const QString& detail = {})
{
    if (!cond) {
        ++g_failures;
        std::cerr << "[FAIL] CoreTests.cpp:" << line << " -> " << expr;
        if (!detail.isEmpty()) {
            std::cerr << " (" << detail.toStdString() << ")";
        }
        std::cerr << "\n";
    }
}

#define MH_ASSERT(cond) check((cond), #cond, __LINE__)
#define MH_ASSERT_MSG(cond, msg) check((cond), #cond, __LINE__, (msg))

mh::SideRouterProbeResult makeProbe(
    const QString& name,
    const QString& host,
    bool sameSubnet,
    bool isDefaultGateway,
    bool proxyReachable,
    bool apiReachable = false,
    const QString& viaIface = QStringLiteral("WLAN"))
{
    mh::SideRouterProbeResult p;
    p.anchorName = name;
    p.host = host;
    p.proxyPort = 7890;
    p.apiPort = 9090;
    p.sameSubnet = sameSubnet;
    p.isDefaultGateway = isDefaultGateway;
    p.proxyReachable = proxyReachable;
    p.apiReachable = apiReachable;
    p.viaInterface = proxyReachable || apiReachable ? viaIface : QString();
    p.latencyMs = proxyReachable || apiReachable ? 3 : -1;
    return p;
}

void testVirtualAdapterFiltering()
{
    MH_ASSERT(mh::isVirtualOrTunnelAdapterName(QStringLiteral("et_hp845"), QStringLiteral("Wintun Userspace Tunnel")));
    MH_ASSERT(mh::isVirtualOrTunnelAdapterName(QStringLiteral("Mihomo"), QStringLiteral("Mihomo Tunnel")));
    MH_ASSERT(mh::isVirtualOrTunnelAdapterName(QStringLiteral("Meta"), QStringLiteral("Meta Virtual Adapter")));
    MH_ASSERT(mh::isVirtualOrTunnelAdapterName(QStringLiteral("Wintun"), QStringLiteral("Wintun Userspace Tunnel")));
    MH_ASSERT(mh::isVirtualOrTunnelAdapterName(QStringLiteral("vEthernet (WSL)"), QStringLiteral("Hyper-V Virtual Ethernet Adapter")));

    MH_ASSERT(!mh::isVirtualOrTunnelAdapterName(QStringLiteral("WLAN"), QStringLiteral("Intel(R) Wi-Fi 6E AX211 160MHz")));
    MH_ASSERT(!mh::isVirtualOrTunnelAdapterName(QStringLiteral("以太网"), QStringLiteral("Realtek PCIe GbE Family Controller")));
}

void testSubnetMatching()
{
    MH_ASSERT(mh::isIpInSameSubnet(QStringLiteral("192.168.10.166"), 24, QStringLiteral("192.168.10.252")));
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("192.168.10.166"), 24, QStringLiteral("192.168.6.252")));
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("192.168.43.4"), 24, QStringLiteral("192.168.10.252")));
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("192.168.10.166"), 24, QStringLiteral("192.168.43.4")));

    // Invalid prefix lengths & malformed IPs must return false
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("192.168.10.166"), 0, QStringLiteral("192.168.10.252")));
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("192.168.10.166"), 33, QStringLiteral("192.168.10.252")));
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("not-an-ip"), 24, QStringLiteral("192.168.10.252")));
    MH_ASSERT(!mh::isIpInSameSubnet(QStringLiteral("192.168.10.166"), 24, QStringLiteral("999.168.10.252")));
}

void testAdaptiveDecisionMatrix()
{
    mh::AdaptiveSettings cfg = mh::AdaptiveSettings::defaults();
    MH_ASSERT(cfg.enabled);
    MH_ASSERT(cfg.l2Action == QLatin1String("relay_tun"));
    MH_ASSERT(cfg.sideRouters.size() >= 2);

    // 1. Disabled
    {
        mh::AdaptiveSettings disabled = cfg;
        disabled.enabled = false;
        mh::NetworkEnvironmentSnapshot env;
        const auto d = mh::evaluateAdaptiveDecision(disabled, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(d.tier == QLatin1String("disabled"), d.tier);
        MH_ASSERT(!d.needLocalCore);
        MH_ASSERT(!d.needTun);
        MH_ASSERT(!d.needSystemProxy);
    }

    // 2. No network
    {
        mh::NetworkEnvironmentSnapshot env;
        const auto d = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(d.tier == QLatin1String("no_network"), d.tier);
        MH_ASSERT(!d.needLocalCore);
        MH_ASSERT(!d.needTun);
        MH_ASSERT(!d.needSystemProxy);
    }

    // 3. L1: default gateway is 192.168.6.252 and :7890 is reachable -> l1_gateway_standby
    {
        mh::PhysicalInterfaceInfo nic;
        nic.ifIndex = 11;
        nic.friendlyName = QStringLiteral("以太网");
        nic.localIpv4 = QStringLiteral("192.168.6.100");
        nic.prefixLength = 24;
        nic.gatewayIpv4 = QStringLiteral("192.168.6.252");
        nic.isDefaultRoute = true;

        mh::NetworkEnvironmentSnapshot env;
        env.interfaces = {nic};
        env.probes = {
            makeProbe(QStringLiteral("proxy-gw"), QStringLiteral("192.168.10.252"), false, false, false),
            makeProbe(QStringLiteral("office-proxy-gw"), QStringLiteral("192.168.6.252"), true, true, true, true, QStringLiteral("以太网")),
        };

        const auto d = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(d.tier == QLatin1String("l1_gateway_standby"), d.tier);
        MH_ASSERT(!d.needLocalCore);
        MH_ASSERT(d.coreConfigKind == QLatin1String("none"));
        MH_ASSERT(!d.needTun);
        MH_ASSERT(!d.needSystemProxy);
        MH_ASSERT(d.activeAnchorHost == QLatin1String("192.168.6.252"));
    }

    // 4. L2: default gateway is 192.168.10.1, local 192.168.10.166/24 reaches 192.168.10.252:7890 on same subnet
    {
        mh::PhysicalInterfaceInfo nic;
        nic.ifIndex = 12;
        nic.friendlyName = QStringLiteral("WLAN");
        nic.localIpv4 = QStringLiteral("192.168.10.166");
        nic.prefixLength = 24;
        nic.gatewayIpv4 = QStringLiteral("192.168.10.1");
        nic.isDefaultRoute = true;

        mh::NetworkEnvironmentSnapshot env;
        env.interfaces = {nic};
        env.probes = {
            makeProbe(QStringLiteral("proxy-gw"), QStringLiteral("192.168.10.252"), true, false, true, true, QStringLiteral("WLAN")),
            makeProbe(QStringLiteral("office-proxy-gw"), QStringLiteral("192.168.6.252"), false, false, false),
        };

        // 4a. relay_tun -> l2_lan_relay_tun
        mh::AdaptiveSettings l2Relay = cfg;
        l2Relay.l2Action = QStringLiteral("relay_tun");
        const auto dRelay = mh::evaluateAdaptiveDecision(l2Relay, QStringLiteral("auto"), env, false);
        MH_ASSERT_MSG(dRelay.tier == QLatin1String("l2_lan_relay_tun"), dRelay.tier);
        MH_ASSERT(dRelay.needLocalCore);
        MH_ASSERT(dRelay.coreConfigKind == QLatin1String("l2_relay"));
        MH_ASSERT(dRelay.needTun);
        MH_ASSERT(!dRelay.needSystemProxy);
        MH_ASSERT(dRelay.activeAnchorHost == QLatin1String("192.168.10.252"));
        MH_ASSERT(dRelay.activeAnchorPort == 7890);

        // 4b. system_proxy -> l2_lan_system_proxy
        mh::AdaptiveSettings l2Proxy = cfg;
        l2Proxy.l2Action = QStringLiteral("system_proxy");
        const auto dProxy = mh::evaluateAdaptiveDecision(l2Proxy, QStringLiteral("auto"), env, false);
        MH_ASSERT_MSG(dProxy.tier == QLatin1String("l2_lan_system_proxy"), dProxy.tier);
        MH_ASSERT(!dProxy.needLocalCore);
        MH_ASSERT(dProxy.coreConfigKind == QLatin1String("none"));
        MH_ASSERT(!dProxy.needTun);
        MH_ASSERT(dProxy.needSystemProxy);
        MH_ASSERT(dProxy.systemProxyServer == QLatin1String("192.168.10.252:7890"));

        // 4c. standby -> l2_lan_standby
        mh::AdaptiveSettings l2Standby = cfg;
        l2Standby.l2Action = QStringLiteral("standby");
        const auto dStandby = mh::evaluateAdaptiveDecision(l2Standby, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(dStandby.tier == QLatin1String("l2_lan_standby"), dStandby.tier);
        MH_ASSERT(!dStandby.needLocalCore);
        MH_ASSERT(dStandby.coreConfigKind == QLatin1String("none"));
        MH_ASSERT(!dStandby.needTun);
        MH_ASSERT(!dStandby.needSystemProxy);
    }

    // 5. Anti-EasyTier loopback guard: sameSubnet=false AND proxyReachable=true MUST NOT match L2, must enter L3!
    {
        mh::PhysicalInterfaceInfo nic;
        nic.ifIndex = 15;
        nic.friendlyName = QStringLiteral("WLAN");
        nic.localIpv4 = QStringLiteral("192.168.43.4");
        nic.prefixLength = 24;
        nic.gatewayIpv4 = QStringLiteral("192.168.43.1");
        nic.isDefaultRoute = true;
        nic.isWifi = true;
        nic.ssid = QStringLiteral("PhoneHotspot");

        mh::NetworkEnvironmentSnapshot env;
        env.interfaces = {nic};
        env.probes = {
            makeProbe(QStringLiteral("proxy-gw"), QStringLiteral("192.168.10.252"), false, false, true, true, QStringLiteral("WLAN")),
            makeProbe(QStringLiteral("office-proxy-gw"), QStringLiteral("192.168.6.252"), false, false, true, false, QStringLiteral("WLAN")),
        };

        const auto d = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(d.tier == QLatin1String("l3_local_tun"), d.tier);
        MH_ASSERT(d.needLocalCore);
        MH_ASSERT(d.coreConfigKind == QLatin1String("l3_full"));
        MH_ASSERT(d.needTun);
    }

    // 6. L3 hotspot with and without local profile
    {
        mh::PhysicalInterfaceInfo nic;
        nic.ifIndex = 16;
        nic.friendlyName = QStringLiteral("WLAN");
        nic.localIpv4 = QStringLiteral("192.168.43.4");
        nic.prefixLength = 24;
        nic.gatewayIpv4 = QStringLiteral("192.168.43.1");
        nic.isDefaultRoute = true;

        mh::NetworkEnvironmentSnapshot env;
        env.interfaces = {nic};
        env.probes = {
            makeProbe(QStringLiteral("proxy-gw"), QStringLiteral("192.168.10.252"), false, false, false),
            makeProbe(QStringLiteral("office-proxy-gw"), QStringLiteral("192.168.6.252"), false, false, false),
        };

        const auto dWithProfile = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(dWithProfile.tier == QLatin1String("l3_local_tun"), dWithProfile.tier);
        MH_ASSERT(dWithProfile.needLocalCore);
        MH_ASSERT(dWithProfile.coreConfigKind == QLatin1String("l3_full"));
        MH_ASSERT(dWithProfile.needTun);

        const auto dNoProfile = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("auto"), env, false);
        MH_ASSERT_MSG(dNoProfile.tier == QLatin1String("l3_local_tun"), dNoProfile.tier);
        MH_ASSERT(!dNoProfile.needLocalCore);

        mh::AdaptiveSettings proxyOnly = cfg;
        proxyOnly.l3TunEnabled = false;
        proxyOnly.l3SystemProxy = true;
        const auto dL3Proxy = mh::evaluateAdaptiveDecision(proxyOnly, QStringLiteral("auto"), env, true);
        MH_ASSERT_MSG(dL3Proxy.tier == QLatin1String("l3_local_proxy"), dL3Proxy.tier);
        MH_ASSERT(dL3Proxy.needLocalCore);
        MH_ASSERT(!dL3Proxy.needTun);
        MH_ASSERT(dL3Proxy.needSystemProxy);
    }

    // 7. Manual overrides: force_local & force_standby
    {
        mh::PhysicalInterfaceInfo nic;
        nic.ifIndex = 11;
        nic.friendlyName = QStringLiteral("以太网");
        nic.localIpv4 = QStringLiteral("192.168.6.100");
        nic.prefixLength = 24;
        nic.gatewayIpv4 = QStringLiteral("192.168.6.252");
        nic.isDefaultRoute = true;

        mh::NetworkEnvironmentSnapshot env;
        env.interfaces = {nic};
        env.probes = {
            makeProbe(QStringLiteral("office-proxy-gw"), QStringLiteral("192.168.6.252"), true, true, true, true, QStringLiteral("以太网")),
        };

        const auto dForceLocal = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("force_local"), env, true);
        MH_ASSERT_MSG(dForceLocal.tier == QLatin1String("forced_local_tun"), dForceLocal.tier);
        MH_ASSERT(dForceLocal.needLocalCore);
        MH_ASSERT(dForceLocal.coreConfigKind == QLatin1String("l3_full"));

        const auto dForceStandby = mh::evaluateAdaptiveDecision(cfg, QStringLiteral("force_standby"), env, true);
        MH_ASSERT_MSG(dForceStandby.tier == QLatin1String("forced_standby"), dForceStandby.tier);
        MH_ASSERT(!dForceStandby.needLocalCore);
        MH_ASSERT(!dForceStandby.needTun);
        MH_ASSERT(!dForceStandby.needSystemProxy);
    }
}

void testYamlGenerationAndMerging()
{
    const mh::AdaptiveSettings defaults = mh::AdaptiveSettings::defaults();

    mh::RuntimeConfigRequest l2Req;
    l2Req.kind = QStringLiteral("l2_relay");
    l2Req.relayHost = QStringLiteral("192.168.10.252");
    l2Req.relayPort = 7890;
    l2Req.controllerListen = QStringLiteral("127.0.0.1:19090");
    l2Req.controllerSecret = QStringLiteral("mh-secret-xyz");
    l2Req.mixedPort = 7890;
    l2Req.allowLan = false;
    l2Req.mode = QStringLiteral("rule");
    l2Req.enableTun = true;
    l2Req.tunStack = QStringLiteral("mixed");
    l2Req.easytierCoexist = true;
    l2Req.excludeCidrs = defaults.excludeCidrs;
    l2Req.bypassProcesses = defaults.bypassProcesses;
    l2Req.fakeIpFilters = defaults.fakeIpFilters;

    const QString l2Yaml = mh::generateL2RelayConfig(l2Req);
    MH_ASSERT(l2Yaml.contains(QStringLiteral("external-controller")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("127.0.0.1:19090")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("secret")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("mh-secret-xyz")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("geodata-loader: memconservative")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("store-fake-ip: false")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("tun:")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("192.168.10.252")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("EasyTierPlugin.exe")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("10.66.66.0/24")));
    MH_ASSERT(l2Yaml.contains(QStringLiteral("*.siasunagv.cn")));

    const QString baseProfile = QStringLiteral(R"(port: 7890
socks-port: 7891
allow-lan: true
mode: global
ipv6: true
external-controller: 0.0.0.0:9090

proxies:
  - name: "HK-01"
    type: ss
    server: hk.example.com
    port: 443
    cipher: aes-128-gcm
    password: demo
  - name: "JP-01"
    type: ss
    server: jp.example.com
    port: 443
    cipher: aes-128-gcm
    password: demo

proxy-groups:
  - name: "PROXY"
    type: select
    proxies:
      - HK-01
      - JP-01

rules:
  - DOMAIN-SUFFIX,google.com,PROXY
  - MATCH,PROXY
)");

    MH_ASSERT(mh::countProxiesInYaml(baseProfile) == 2);

    mh::RuntimeConfigRequest l3Req = l2Req;
    l3Req.kind = QStringLiteral("l3_full");
    l3Req.relayHost.clear();

    const QString merged = mh::mergeL3RuntimeConfig(baseProfile, l3Req);
    MH_ASSERT(merged.contains(QStringLiteral("external-controller")));
    MH_ASSERT(merged.contains(QStringLiteral("127.0.0.1:19090")));
    MH_ASSERT(merged.contains(QStringLiteral("secret")));
    MH_ASSERT(merged.contains(QStringLiteral("mh-secret-xyz")));
    MH_ASSERT(merged.contains(QStringLiteral("unified-delay: true")));
    MH_ASSERT(merged.contains(QStringLiteral("tcp-concurrent: true")));
    MH_ASSERT(merged.contains(QStringLiteral("ipv6: false")));
    MH_ASSERT(!merged.contains(QStringLiteral("ipv6: true")));
    MH_ASSERT(merged.contains(QStringLiteral("geodata-loader: memconservative")));
    MH_ASSERT(merged.contains(QStringLiteral("store-fake-ip: false")));
    MH_ASSERT(merged.contains(QStringLiteral("tun:")));
    MH_ASSERT(merged.contains(QStringLiteral("EasyTierPlugin.exe")));
    MH_ASSERT(merged.contains(QStringLiteral("10.66.66.0/24")));
    MH_ASSERT(merged.contains(QStringLiteral("*.siasunagv.cn")));
    MH_ASSERT(merged.contains(QStringLiteral("proxies:")));
    MH_ASSERT(merged.contains(QStringLiteral("HK-01")));
    MH_ASSERT(merged.contains(QStringLiteral("JP-01")));
    MH_ASSERT(merged.contains(QStringLiteral("proxy-groups:")));
    MH_ASSERT(merged.contains(QStringLiteral("DOMAIN-SUFFIX,google.com,PROXY")));

    mh::RuntimeConfigRequest l3CustomOverride = l3Req;
    l3CustomOverride.customOverrideYaml = QStringLiteral("ipv6: true\nunified-delay: false\ngeodata-loader: standard\n");
    const QString mergedCustom = mh::mergeL3RuntimeConfig(baseProfile, l3CustomOverride);
    MH_ASSERT(mergedCustom.contains(QStringLiteral("\nipv6: true")));
    MH_ASSERT(!mergedCustom.contains(QStringLiteral("\nipv6: false")));
    MH_ASSERT(mergedCustom.contains(QStringLiteral("unified-delay: false")));
    MH_ASSERT(!mergedCustom.contains(QStringLiteral("unified-delay: true")));
    MH_ASSERT(mergedCustom.contains(QStringLiteral("tcp-concurrent: true")));
    MH_ASSERT(mergedCustom.contains(QStringLiteral("geodata-loader: standard")));
    MH_ASSERT(!mergedCustom.contains(QStringLiteral("geodata-loader: memconservative")));

    const QString tpl = mh::buildDefaultTemplateProfileYaml();
    MH_ASSERT(!tpl.trimmed().isEmpty());
    MH_ASSERT(tpl.contains(QStringLiteral("rules:")));
}

void testModelsFormattingAndSerialization()
{
    // Subscription-Userinfo parsing
    const mh::SubscriptionUsage u1 = mh::parseSubscriptionUserinfo(
        QStringLiteral("upload=1048576; download=2097152; total=10737418240; expire=1799999999"));
    MH_ASSERT(u1.valid);
    MH_ASSERT(u1.uploadBytes == 1048576ULL);
    MH_ASSERT(u1.downloadBytes == 2097152ULL);
    MH_ASSERT(u1.totalBytes == 10737418240ULL);
    MH_ASSERT(u1.expireEpoch == 1799999999LL);

    const mh::SubscriptionUsage u2 = mh::parseSubscriptionUserinfo(
        QStringLiteral(" Upload = 100 ; TOTAL = 500 "));
    MH_ASSERT(u2.valid);
    MH_ASSERT(u2.uploadBytes == 100ULL);
    MH_ASSERT(u2.downloadBytes == 0ULL);
    MH_ASSERT(u2.totalBytes == 500ULL);
    MH_ASSERT(u2.expireEpoch == 0LL);

    const mh::SubscriptionUsage uEmpty = mh::parseSubscriptionUserinfo(QString());
    MH_ASSERT(!uEmpty.valid);

    // Human readable byte & speed formatting
    const QString b0 = mh::formatHumanBytes(0);
    MH_ASSERT_MSG(b0.contains(QLatin1Char('0')) && b0.contains(QLatin1Char('B')), b0);
    const QString b512 = mh::formatHumanBytes(512);
    MH_ASSERT_MSG(b512.contains(QStringLiteral("512")) && b512.contains(QLatin1Char('B')), b512);
    const QString b15k = mh::formatHumanBytes(1536);
    MH_ASSERT_MSG(b15k.contains(QStringLiteral("1.5")) && b15k.contains(QLatin1Char('K')), b15k);
    const QString b1m = mh::formatHumanBytes(1048576);
    MH_ASSERT_MSG(b1m.contains(QStringLiteral("1.0")) && b1m.contains(QLatin1Char('M')), b1m);

    const QString spd = mh::formatHumanSpeed(2048);
    MH_ASSERT_MSG(spd.contains(QStringLiteral("2.0")) && spd.contains(QStringLiteral("/s")), spd);

    // AdaptiveSettings JSON & VariantMap round-trip
    mh::AdaptiveSettings cfg = mh::AdaptiveSettings::defaults();
    cfg.enabled = true;
    cfg.l2Action = QStringLiteral("system_proxy");
    cfg.l3TunEnabled = false;
    cfg.l3SystemProxy = true;
    cfg.tunStack = QStringLiteral("gvisor");
    cfg.proxyMode = QStringLiteral("global");
    cfg.mixedPort = 17890;
    cfg.apiPort = 29090;
    cfg.allowLan = true;
    cfg.probeTimeoutMs = 750;
    cfg.debounceMs = 2000;
    cfg.flushDnsOnSwitch = false;
    cfg.easytierCoexist = true;
    cfg.trustedGatewayMacs = {QStringLiteral("cc:d8:43:c7:5d:8d")};
    cfg.trustedSsids = {QStringLiteral("Office-5G")};
    cfg.customOverrideYaml = QStringLiteral("log-level: debug\n");

    const QJsonObject jsonObj = cfg.toJson();
    const mh::AdaptiveSettings fromJson = mh::AdaptiveSettings::fromJson(jsonObj);
    MH_ASSERT(fromJson == cfg);

    const QVariantMap varMap = cfg.toVariantMap();
    const mh::AdaptiveSettings fromVm = mh::AdaptiveSettings::fromVariantMap(varMap);
    MH_ASSERT(fromVm == cfg);

    // SideRouterAnchor apiSecret JSON / VariantMap round-trip & legacy compatibility
    mh::SideRouterAnchor anchor;
    anchor.name = QStringLiteral("gw-test");
    anchor.host = QStringLiteral("192.168.10.252");
    anchor.proxyPort = 7890;
    anchor.apiPort = 9090;
    anchor.apiSecret = QStringLiteral("anchor-secret-123");
    anchor.gatewayMac = QStringLiteral("cc:d8:43:c7:5d:8d");
    anchor.ssid = QStringLiteral("LabWifi");
    anchor.enabled = true;

    const QJsonObject anchorJson = anchor.toJson();
    MH_ASSERT(anchorJson.value(QStringLiteral("apiSecret")).toString() == QLatin1String("anchor-secret-123"));
    MH_ASSERT(mh::SideRouterAnchor::fromJson(anchorJson) == anchor);
    MH_ASSERT(mh::SideRouterAnchor::fromVariantMap(anchor.toVariantMap()) == anchor);

    const QJsonObject legacyAnchorJson{
        {QStringLiteral("name"), QStringLiteral("legacy-gw")},
        {QStringLiteral("host"), QStringLiteral("192.168.6.252")},
        {QStringLiteral("proxyPort"), 7890},
        {QStringLiteral("apiPort"), 9090},
    };
    const mh::SideRouterAnchor legacyAnchor = mh::SideRouterAnchor::fromJson(legacyAnchorJson);
    MH_ASSERT(legacyAnchor.name == QLatin1String("legacy-gw"));
    MH_ASSERT(legacyAnchor.apiSecret.isEmpty());

    // ProfileEntry JSON array round-trip
    mh::ProfileEntry p;
    p.id = QStringLiteral("prof-1");
    p.name = QStringLiteral("Test Sub");
    p.sourceType = QStringLiteral("remote");
    p.subscriptionUrl = QStringLiteral("https://example.com/sub");
    p.fileName = QStringLiteral("prof-1.yaml");
    p.lastUpdatedUtc = QStringLiteral("2026-12-17T00:00:00Z");
    p.updateIntervalHours = 12;
    p.proxyCount = 42;
    p.usage = u1;

    const QList<mh::ProfileEntry> restored = mh::profilesFromJsonArray(mh::profilesToJsonArray({p}));
    MH_ASSERT(restored.size() == 1);
    MH_ASSERT(restored.at(0) == p);

    // Default proxy override list sanity
    const QString overrides = mh::defaultProxyOverrideList();
    MH_ASSERT(!overrides.isEmpty());
    MH_ASSERT(overrides.contains(QStringLiteral("127.0.0.1")) || overrides.contains(QStringLiteral("localhost")));
}

void testParseProfileProxiesFromYaml()
{
    // 1. 0-indent block-style proxies + proxy-groups (emoji/Chinese names, nested groups, DIRECT/REJECT, all group types)
    const QString zeroIndentYaml = QStringLiteral(R"(mixed-port: 7890
proxies:
- name: "🇭🇰 香港节点 01"
  type: vless
  server: hk1.example.com
  port: 443
- name: "🇯🇵 日本高速"
  type: hysteria2
  server: jp1.example.com
  port: 443
- name: "🇺🇸 美国专线"
  type: trojan
  server: us1.example.com
  port: 443
proxy-groups:
- name: "🚀 节点选择"
  type: select
  proxies:
  - "⚡ 自动选择"
  - "🇭🇰 香港节点 01"
  - DIRECT
  - REJECT
- name: "⚡ 自动选择"
  type: url-test
  url: https://www.gstatic.com/generate_204
  interval: 300
  proxies:
  - "🇭🇰 香港节点 01"
  - "🇯🇵 日本高速"
- name: "🛟 故障转移"
  type: fallback
  proxies:
  - "🇯🇵 日本高速"
  - "🇺🇸 美国专线"
- name: "⚖️ 负载均衡"
  type: load-balance
  proxies:
  - "🇭🇰 香港节点 01"
  - "🇺🇸 美国专线"
)");

    MH_ASSERT(mh::countProxiesInYaml(zeroIndentYaml) == 3);
    const QList<mh::ProxyGroupInfo> g0 = mh::parseProfileProxiesFromYaml(zeroIndentYaml);
    MH_ASSERT_MSG(g0.size() == 4, QString::number(g0.size()));
    if (g0.size() == 4) {
        MH_ASSERT(g0.at(0).name == QStringLiteral("🚀 节点选择"));
        MH_ASSERT(g0.at(0).type == QLatin1String("Selector"));
        MH_ASSERT(g0.at(0).selectable);
        MH_ASSERT(g0.at(0).current == QStringLiteral("⚡ 自动选择"));
        MH_ASSERT(g0.at(0).nodes.size() == 4);
        MH_ASSERT(g0.at(0).nodes.at(0).selected);
        MH_ASSERT(g0.at(0).nodes.at(1).name == QStringLiteral("🇭🇰 香港节点 01"));
        MH_ASSERT(g0.at(0).nodes.at(1).type.compare(QStringLiteral("vless"), Qt::CaseInsensitive) == 0);
        MH_ASSERT(!g0.at(0).nodes.at(1).selected);
        MH_ASSERT(g0.at(0).nodes.at(2).type == QLatin1String("Direct"));
        MH_ASSERT(g0.at(0).nodes.at(3).type == QLatin1String("Reject"));

        MH_ASSERT(g0.at(1).type == QLatin1String("URLTest"));
        MH_ASSERT(g0.at(2).type == QLatin1String("Fallback"));
        MH_ASSERT(g0.at(3).type == QLatin1String("LoadBalance"));
    }

    // 2. 2-space indent + flow-style proxy items and flow-style proxies: [HK-01, DIRECT]
    const QString flowYaml = QStringLiteral(R"(proxies:
  - {name: "HK-01", type: ss, server: hk.example.com, port: 443, cipher: aes-128-gcm, password: demo}
  - {name: "SG-01", type: vmess, server: sg.example.com, port: 443}
proxy-groups:
  - name: "PROXY"
    type: select
    proxies: [HK-01, SG-01, DIRECT]
)");

    MH_ASSERT(mh::countProxiesInYaml(flowYaml) == 2);
    const QList<mh::ProxyGroupInfo> gFlow = mh::parseProfileProxiesFromYaml(flowYaml);
    MH_ASSERT_MSG(gFlow.size() == 1, QString::number(gFlow.size()));
    if (!gFlow.isEmpty()) {
        MH_ASSERT(gFlow.at(0).name == QLatin1String("PROXY"));
        MH_ASSERT(gFlow.at(0).type == QLatin1String("Selector"));
        MH_ASSERT(gFlow.at(0).selectable);
        MH_ASSERT(gFlow.at(0).nodes.size() == 3);
        MH_ASSERT(gFlow.at(0).nodes.at(0).name == QLatin1String("HK-01"));
        MH_ASSERT(gFlow.at(0).nodes.at(0).type.compare(QStringLiteral("ss"), Qt::CaseInsensitive) == 0);
        MH_ASSERT(gFlow.at(0).nodes.at(0).selected);
        MH_ASSERT(gFlow.at(0).nodes.at(2).type == QLatin1String("Direct"));
    }

    // 3. Only proxies without proxy-groups -> synthesize "订阅全部节点" Selector group
    const QString noGroupsYaml = QStringLiteral(R"(proxies:
- name: "Node-A"
  type: trojan
  server: a.example.com
  port: 443
- name: "Node-B"
  type: ss
  server: b.example.com
  port: 443
)");

    MH_ASSERT(mh::countProxiesInYaml(noGroupsYaml) == 2);
    const QList<mh::ProxyGroupInfo> gSyn = mh::parseProfileProxiesFromYaml(noGroupsYaml);
    MH_ASSERT_MSG(gSyn.size() == 1, QString::number(gSyn.size()));
    if (!gSyn.isEmpty()) {
        MH_ASSERT(gSyn.at(0).name == QStringLiteral("订阅全部节点"));
        MH_ASSERT(gSyn.at(0).type == QLatin1String("Selector"));
        MH_ASSERT(gSyn.at(0).selectable);
        MH_ASSERT(gSyn.at(0).nodes.size() == 2);
        MH_ASSERT(gSyn.at(0).current == QLatin1String("Node-A"));
    }
}

} // namespace

int main(int argc, char* argv[])
{
    QCoreApplication app(argc, argv);

    testVirtualAdapterFiltering();
    testSubnetMatching();
    testAdaptiveDecisionMatrix();
    testYamlGenerationAndMerging();
    testModelsFormattingAndSerialization();
    testParseProfileProxiesFromYaml();

    if (g_failures > 0) {
        std::cerr << "CoreTests FAILED with " << g_failures << " failure(s).\n";
        return EXIT_FAILURE;
    }
    std::cout << "CoreTests PASSED (all test suites succeeded).\n";
    return EXIT_SUCCESS;
}
