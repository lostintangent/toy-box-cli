import Testing
@testable import Toy

struct StatusBarTests {
    @Test func namesTheFirstOfTheLeastHealthyServers() {
        let live = StatusBar(servers: [("Studio", .live), ("Mini", .live)])
        #expect(live.words == "2 servers")
        let one = StatusBar(servers: [("Studio", .live)])
        #expect(one.words == "Studio")
        let failing = StatusBar(servers: [("Studio", .connecting), ("Mini", .failed("Refused")), ("Air", .failed("Gone"))])
        #expect(failing.words == "Can't connect to Mini")
        let back = StatusBar(servers: [("Studio", .reconnecting("Lost")), ("Mini", .connecting)])
        #expect(back.words == "Reconnecting to Studio…")
    }
}
