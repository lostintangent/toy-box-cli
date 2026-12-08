import Foundation
import Toy

/// `toy [address]`, which opens the saved server or connects to another, and `--once`, which prints the channel
/// list once it's live and changes nothing.
@main
struct Main {
    static let usage = """
        toy: Toy Box channels in your terminal.

        Usage: toy [address] [--once] [--reduce-motion] [--no-color]

          address          A Toy Box server to connect to and save, such as my-mac.tail1234.ts.net or
                           http://localhost:3100. Without one, toy reopens the server it saved.
          --once           Print the channel list once it's live, saving nothing.
          --reduce-motion  Hold every motion still.
          --no-color       Draw without color, as NO_COLOR does.
          --version        Print toy's version.
          --help           Print this.
        """

    static func main() async {
        var address: String?
        var once = false, reduceMotion = false, noColor = false
        for argument in CommandLine.arguments.dropFirst() {
            switch argument {
            case "--version":
                return print("toy \(ToyApp.version)")
            case "--help", "-h":
                return print(usage)
            case "--once": once = true
            case "--reduce-motion": reduceMotion = true
            case "--no-color": noColor = true
            case _ where argument.hasPrefix("-") || address != nil:
                FileHandle.standardError.write(Data("toy doesn't take \(argument).\n\n\(usage)\n".utf8))
                exit(2)
            default:
                address = argument
            }
        }
        if once { exit(await ToyApp.once(address: address) ? 0 : 1) }
        exit(await ToyApp.run(address: address, reduceMotion: reduceMotion, noColor: noColor))
    }
}
