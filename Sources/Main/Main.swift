import Foundation
import Toy

/// `toy [address]`, which opens the saved server or connects to another, `--once`, which prints the channel list once
/// it's live and changes nothing, `toy update`, and `toy completions <shell>`.
@main
struct Main {
    static let usage = """
        toy: Toy Box channels in your terminal.

        Usage: toy [address] [--once] [--reduce-motion] [--no-color]
               toy update
               toy completions zsh|bash|fish

          address          A Toy Box server to connect to and save, such as my-mac.tail1234.ts.net or
                           http://localhost:3100. Without one, toy reopens the server it saved.
          --once           Print the channel list once it's live, saving nothing.
          --reduce-motion  Hold every motion still.
          --no-color       Draw without color, as NO_COLOR does.
          --version        Print toy's version.
          --help           Print this.
          update           Update toy to its newest release.
          completions      Print your shell's completions, which load with eval "$(toy completions zsh)",
                           or toy completions fish | source.
        """

    static func main() async {
        let arguments = Array(CommandLine.arguments.dropFirst())
        switch arguments.first {
        case "update":
            guard arguments.count == 1 else { fail("toy update takes nothing more.") }
            exit(await ToyApp.update())
        case "completions":
            guard arguments.count == 2, let script = Completions.script(for: arguments[1]) else {
                fail("toy completions takes one of \(Completions.shells.joined(separator: ", ")).")
            }
            return print(script, terminator: "")
        default: break
        }
        var address: String?
        var once = false, reduceMotion = false, noColor = false
        for argument in arguments {
            switch argument {
            case "--version":
                return print("toy \(ToyApp.version)")
            case "--help", "-h":
                return print(usage)
            case "--once": once = true
            case "--reduce-motion": reduceMotion = true
            case "--no-color": noColor = true
            case _ where argument.hasPrefix("-") || address != nil:
                fail("toy doesn't take \(argument).")
            default:
                address = argument
            }
        }
        if once { exit(await ToyApp.once(address: address) ? 0 : 1) }
        exit(await ToyApp.run(address: address, reduceMotion: reduceMotion, noColor: noColor))
    }

    /// Says what's wrong with the arguments, then how to use `toy`, and exits.
    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(message)\n\n\(usage)\n".utf8))
        exit(2)
    }
}
