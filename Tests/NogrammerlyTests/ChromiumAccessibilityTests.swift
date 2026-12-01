import Testing
@testable import Nogrammerly

@MainActor
@Suite struct ChromiumAccessibilityTests {
    @Test(arguments: ["com.google.Chrome", "com.google.Chrome.canary", "com.brave.Browser", "com.brave.Browser.beta",
                      "com.microsoft.edgemac", "com.microsoft.edgemac.Dev", "company.thebrowser.Browser",
                      "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.operasoftware.OperaGX", "org.chromium.Chromium"])
    func chromiumBrowsersGetEnhancedUserInterface(bundleID: String) {
        #expect(SystemWritingAssistant.needsEnhancedUserInterface(bundleID: bundleID))
    }

    @Test(arguments: ["com.apple.Safari", "com.tinyspeck.slackmacgap", "com.microsoft.Outlook", "com.apple.TextEdit",
                      "com.google.ChromeRemoteDesktop.Host", "com.brave.BrowserHelper"])
    func otherAppsAreLeftAlone(bundleID: String) {
        #expect(!SystemWritingAssistant.needsEnhancedUserInterface(bundleID: bundleID))
    }

    @Test func missingBundleIDIsLeftAlone() {
        #expect(!SystemWritingAssistant.needsEnhancedUserInterface(bundleID: nil))
    }
}
