import Foundation
import ReclaimCommand

// reclaim: scan and clean from Terminal. See `reclaim help`.
do {
    let command = try Command.parse(Array(CommandLine.arguments.dropFirst()))
    exit(await Runner().run(command))
} catch {
    FileHandle.standardError.write(Data("reclaim: \(error.localizedDescription)\n".utf8))
    exit(2)
}
