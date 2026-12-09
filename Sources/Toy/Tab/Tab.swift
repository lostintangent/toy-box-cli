import Starling
import ToyBoxClient
import ToyBoxKit

/// What `toy` shows outside its own cells, through the terminal: the tab's title, as `? 2 · Launch site`; its progress
/// indicator, while agents work in the open channel; and the notifications, which Starling posts only while the
/// terminal isn't focused. A reader or a form leaves the title as it is.
struct Tab: View {
    let app: ToyApp

    var body: some View {
        ZStack {
            ForEach(app.notifications.update(app.servers)) { notification in
                EmptyView().terminalNotification(id: notification.id, title: notification.title, body: notification.body)
            }
        }
        .terminalTitle(Self.title(app))
        .terminalProgress(Self.isWorking(app))
    }

    /// The channels waiting on you, counted as the top bar counts them, then the open channel's name, or `toy` with
    /// none open.
    static func title(_ app: ToyApp) -> String {
        let waiting = TopBar.Totals(app.servers, open: app.openChannel).waiting
        let name = app.openChannel.flatMap { app.servers.catalogs.listed($0) }?.name
        let title = name.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } ?? "toy"
        return waiting > 0 ? "? \(waiting) · \(title)" : title
    }

    /// Whether agents work in the open channel, as its presence row says.
    static func isWorking(_ app: ToyApp) -> Bool {
        guard let store = app.transcript?.store, !store.phase.isUnavailable else { return false }
        return !TranscriptWorkingNowAgents(roster: store.roster, presence: store.presence).working.isEmpty
    }
}
