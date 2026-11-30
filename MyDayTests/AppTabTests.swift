import Testing
@testable import MyDay

struct AppTabTests {
    @Test func fourMainTabs() {
        #expect(AppTab.allCases.count == 4)
        #expect(AppTab.today.title == "Aujourd'hui")
    }
}
