import Testing
@testable import RouteCore

@Suite struct LocalizationTests {
    @Test func usesTheFirstSupportedPreferredLanguage() {
        #expect(AppLanguage.resolve(["ko-KR", "en-US"]) == .korean)
        #expect(AppLanguage.resolve(["en-US", "ko-KR"]) == .english)
        #expect(AppLanguage.resolve(["ja-JP", "ko-KR", "en-US"]) == .korean)
    }

    @Test func fallsBackToEnglish() {
        #expect(AppLanguage.resolve(["fr-FR"]) == .english)
        #expect(AppLanguage.resolve([]) == .english)
    }

    /// Konkani's code starts with "ko" too.
    @Test func comparesWholeLanguageCodes() {
        #expect(AppLanguage.resolve(["kok-IN"]) == .english)
    }

    @Test func returnsTheTextForTheLanguage() {
        #expect(tr(ko: "기본 출력", en: "Default Output", in: .korean) == "기본 출력")
        #expect(tr(ko: "기본 출력", en: "Default Output", in: .english) == "Default Output")
    }
}
