import Testing
@testable import Toy

struct StatusBarTests {
    @Test func namesTheFirstOfTheLeastHealthyServers() {
        let live = StatusBar.Summary(servers: [("Studio", .connected), ("Mini", .connected)])
        #expect(live.words == "2 servers")
        let one = StatusBar.Summary(servers: [("Studio", .connected)])
        #expect(one.words == "Studio")
        let failing = StatusBar.Summary(servers: [("Studio", .connecting), ("Mini", .cannotConnect), ("Air", .cannotConnect)])
        #expect(failing.words == "Can't connect to Mini")
        let back = StatusBar.Summary(servers: [("Studio", .reconnecting), ("Mini", .connecting)])
        #expect(back.words == "Reconnecting to Studio…")
    }
}
