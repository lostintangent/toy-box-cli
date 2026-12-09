import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

/// The reader: an artifact in the transcript's place. Its header has `▤`, the title, its kind, who shared it and when,
/// and `⎋ back`. Markdown reads in `toy` at 80 columns at most, centered, and draws as the transcript's does. A
/// picture draws as pictures do in messages. Anything else is a link that opens it, in the browser for SVG and HTML
/// and in its own app otherwise, which Mutation opens in a tab beside `toy`, and `o` opens it too.
struct Reader: View {
    let app: ToyApp
    let store: ChannelStore
    /// The transcript's width, which the reader takes.
    let columns: Int

    @Environment(\.theme) private var theme
    @Environment(\.size) private var size

    var body: some View {
        let model = app.reader
        let session = model.session
        let margin = columns < 70 ? 1 : 2
        if let artifact = session.artifact {
            VStack(alignment: .leading, spacing: 0) {
                header(artifact).padding(.horizontal, margin)
                Divider().foregroundStyle(theme.rule)
                page(artifact, session: session, width: min(80, max(1, columns - 2 * margin)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(.top, 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .focused(app.focus, equals: .reader)
            // A page is the screen less the bars and the reader's header.
            .onKeyPress { key in model.press(key, page: max(1, size.rows - 5), app: app) }
        }
    }

    private func header(_ artifact: ChannelArtifact) -> some View {
        let detail = Overview.ArtifactRow.detail(artifact, share: store.artifactShares[artifact.file.id],
                                                 agents: store.roster, now: app.now(),
                                                 locale: app.calendar.locale ?? .current)
        return HStack(spacing: 0) {
            Text("\(Text("▤").foregroundStyle(theme.link)) \(Text(verbatim: artifact.title).bold())").lineLimit(1)
                .truncationMode(.tail).layoutPriority(1)
            Text(verbatim: "  " + detail).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 2)
            Text("\(Text("⎋").bold()) \(Text("back").foregroundStyle(theme.secondary))").lineLimit(1).layoutPriority(2)
        }
    }

    @ViewBuilder
    private func page(_ artifact: ChannelArtifact, session: ChannelArtifactSession, width: Int) -> some View {
        let kind = ArtifactContentKind(artifact)
        let content = session.content.flatMap { $0.artifact.id == artifact.id ? $0 : nil }
        if session.isUnavailable {
            notice("Artifact Unavailable", "This artifact is no longer available.")
        } else if ![.markdown, .image].contains(kind) {
            browserLink(artifact, kind: kind)
        } else if let error = session.loadError {
            notice("Couldn't Load Artifact", error, retry: true)
        } else if case .markdown(let text)? = content?.payload {
            List {
                MessageText.markdown(text, agents: store.roster, theme: theme)
                    .frame(width: width)
                    .padding(.vertical, 1)
                    .frame(maxWidth: .infinity)
            }
            .scrollPosition(app.reader.scroll)
        } else if case .image(let decoded)? = content?.payload {
            ReaderPicture(model: app.reader, image: decoded, box: Size(columns: width, rows: max(1, size.rows - 6)))
                .padding(.top, 1)
                .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 0) {
                ProgressView().foregroundStyle(theme.secondary)
                Text(" Loading artifact…").foregroundStyle(theme.secondary)
            }
            .padding(.top, 1)
            .frame(maxWidth: .infinity)
        }
    }

    /// An artifact `toy` doesn't draw, in the Mac's words, as a link that opens it, with its address under it.
    private func browserLink(_ artifact: ChannelArtifact, kind: ArtifactContentKind) -> some View {
        let address = artifact.url.flatMap(store.api.resourceURL)?.absoluteString
        let words = [.svg, .html].contains(kind) ? "Open in Browser" : "Open in Default Application"
        return VStack(spacing: 0) {
            if let address {
                Text(words).underline().foregroundStyle(theme.link).link(address)
                Text(verbatim: address).foregroundStyle(theme.secondary).lineLimit(1).truncationMode(.middle)
            }
        }
        .padding(.top, 1)
        .frame(maxWidth: .infinity)
    }

    /// Why there's nothing to read, in the Mac's words, with `r retry` when trying again might help.
    private func notice(_ title: String, _ message: String, retry: Bool = false) -> some View {
        VStack(spacing: 0) {
            Text(title).bold()
            Text(verbatim: message).foregroundStyle(theme.secondary)
            if retry { Text("\(Text("r").bold()) \(Text("retry").foregroundStyle(theme.secondary))") }
        }
        .padding(.top, 1)
        .frame(maxWidth: .infinity)
    }
}

/// An image artifact fitted to the reader, made for the terminal's cells once its size is known.
private struct ReaderPicture: View {
    let model: Reader.Model
    let image: ArtifactDecodedImage
    let box: Size

    @Environment(\.cellPixels) private var cellPixels

    var body: some View {
        if let picture = model.picture(image, box: box, cell: cellPixels ?? Size(columns: 8, rows: 16)) {
            Image(picture)
        }
    }
}
