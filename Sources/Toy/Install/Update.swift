import Foundation
import MachO

extension ToyApp {
    /// `toy update`, which runs the install script that the build puts in this binary as an update of the binary: it
    /// puts the newest release in this binary's place when that's newer, or the tag `TOY_VERSION` names, and says
    /// what it did. It returns the script's exit status.
    public static func update() async -> Int32 {
        var size: UInt = 0
        guard let section = getsectiondata(#dsohandle.assumingMemoryBound(to: mach_header_64.self), "__TEXT",
                                           "__install_sh", &size) else {
            printError("This toy was built without its install script, so it can't update itself.")
            return 1
        }
        let binary = (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0])).resolvingSymlinksInPath()
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", String(decoding: UnsafeBufferPointer(start: section, count: Int(size)), as: UTF8.self)]
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["TOY_CURRENT": version, "TOY_INSTALL_DIR": binary.deletingLastPathComponent().path]) { $1 }
        return await withCheckedContinuation { exited in
            process.terminationHandler = { exited.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { exited.resume(returning: 127) }
        }
    }
}
