import Foundation
import RelayCore

func securityAnalyzerTests() {
    t.run("flagsUserinfoTrick") {
        let url = URL(string: "https://apple.com@evil.ru/login")!
        let warnings = SecurityAnalyzer.analyze(url)
        t.expect(warnings.count == 1, "got \(warnings)")
        t.expect(warnings.first?.message.contains("evil.ru") == true)
    }

    t.run("flagsPunycodeHost") {
        let url = URL(string: "https://xn--pple-43d.com/")!
        t.expect(!SecurityAnalyzer.analyze(url).isEmpty)
    }

    t.run("flagsRawIPv4AndIPv6") {
        t.expect(!SecurityAnalyzer.analyze(URL(string: "http://192.168.4.7/x")!).isEmpty)
        t.expect(!SecurityAnalyzer.analyze(URL(string: "http://[2001:db8::1]/x")!).isEmpty)
    }

    t.run("flagsAlternateNumericHostsAndTrailingRootDots") {
        for host in ["192.0.2.1.", "192.513", "3221225985", "0xc0000201", "0300.0.2.1", "BIT.LY."] {
            t.expect(!SecurityAnalyzer.analyze(URL(string: "https://\(host)/")!).isEmpty, host)
        }
        for host in ["192.0.2.1.example", "bit.ly.example", "example.org.", "dead.beef"] {
            t.expect(SecurityAnalyzer.analyze(URL(string: "https://\(host)/")!).isEmpty, host)
        }
    }

    t.run("flagsKnownShorteners") {
        t.expect(!SecurityAnalyzer.analyze(URL(string: "https://bit.ly/abc")!).isEmpty)
    }

    t.run("benignURLsProduceNoWarnings") {
        t.expect(SecurityAnalyzer.analyze(URL(string: "https://apple.com/mac")!).isEmpty)
        t.expect(SecurityAnalyzer.analyze(URL(string: "https://news.ycombinator.com/item?id=1")!).isEmpty)
        t.expect(SecurityAnalyzer.analyze(URL(string: "https://sub.domain.example.co.in/path")!).isEmpty)
    }

    t.run("hostlessURLProducesNoWarnings") {
        t.expect(SecurityAnalyzer.analyze(URL(string: "file:///tmp/x.html")!).isEmpty)
    }
}
