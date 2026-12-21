import Foundation

public enum Trackers {
    public static let identifier = "xixo-trackers-1"

    public static let domains = [
        "2mdn.net", "adform.net", "adnxs.com", "adroll.com", "adsafeprotected.com", "adsrvr.org", "advertising.com",
        "amazon-adsystem.com", "amplitude.com", "appsflyer.com", "bluekai.com", "branch.io", "casalemedia.com",
        "chartbeat.com", "clarity.ms", "crazyegg.com", "criteo.com", "criteo.net", "demdex.net", "doubleclick.net",
        "doubleverify.com", "everesttech.net", "fullstory.com", "google-analytics.com", "googleadservices.com",
        "googlesyndication.com", "googletagmanager.com", "googletagservices.com", "heapanalytics.com", "hotjar.com",
        "imrworldwide.com", "krxd.net", "liadm.com", "mathtag.com", "mixpanel.com", "moatads.com", "mouseflow.com",
        "newrelic.com", "nr-data.net", "omtrdc.net", "openx.net", "optimizely.com", "outbrain.com", "pubmatic.com",
        "quantserve.com", "rlcdn.com", "rubiconproject.com", "scorecardresearch.com", "segment.com", "segment.io",
        "sharethrough.com", "smartadserver.com", "taboola.com", "teads.tv", "tiqcdn.com", "tapad.com",
        "yieldmo.com", "zemanta.com", "3lift.com", "bidswitch.net", "connect.facebook.net", "analytics.tiktok.com",
        "ads-twitter.com", "ads.linkedin.com", "px.ads.linkedin.com", "bat.bing.com", "analytics.yahoo.com",
        "stats.wp.com", "pixel.wp.com",
    ]

    public static var rules: String {
        let held = domains.map { domain -> [String: Any] in
            let name = NSRegularExpression.escapedPattern(for: domain)
            return [
                "trigger": ["url-filter": "^https?://([^/:]+\\.)?\(name)[/:]", "load-type": ["third-party"]],
                "action": ["type": "block"],
            ]
        }
        let data = (try? JSONSerialization.data(withJSONObject: held)) ?? Data("[]".utf8)

        return String(decoding: data, as: UTF8.self)
    }

    public static func blocks(_ host: String) -> Bool {
        let name = host.lowercased()

        return domains.contains { name == $0 || name.hasSuffix("." + $0) }
    }

    public static func counted(_ hosts: [String], on page: String?) -> [String] {
        let own = page?.lowercased() ?? ""
        var seen: Set<String> = []

        return hosts.map { $0.lowercased() }
            .filter { blocks($0) && $0 != own && !own.hasSuffix("." + $0) && seen.insert($0).inserted }
            .sorted()
    }

    public static let finder = """
    (function () {
      function report() {
        var hosts = {};
        var held = document.querySelectorAll('script[src], iframe[src], img[src], link[href]');
        for (var i = 0; i < held.length; i++) {
          try { hosts[new URL(held[i].src || held[i].href, location.href).hostname] = true; } catch (e) {}
        }
        window.webkit.messageHandlers.blocked.postMessage(Object.keys(hosts));
      }
      report();
      setTimeout(report, 2500);
    })();
    """
}
