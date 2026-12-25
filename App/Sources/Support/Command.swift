import Foundation

/// Runs helper tools and games, with their output appended to the game's log.
enum Command {
    struct Result: Sendable { let status: Int32; var timedOut = false }

    /// Runs a tool to completion. A tool still running after `timeout` is stopped, then killed.
    @discardableResult
    static func run(_ executable: URL, _ arguments: [String], environment: [String: String]? = nil,
                    log: URL? = nil, timeout: TimeInterval = 180) async throws -> Result {
        let process = try make(executable, arguments, environment: environment, log: log)
        let stopped = Flag()
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { finished in
                continuation.resume(returning: Result(status: finished.terminationStatus, timedOut: stopped.isSet))
            }
            do { try process.run() } catch { continuation.resume(throwing: error); return }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                guard process.isRunning else { return }
                stopped.set()
                process.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
            }
        }
    }

    /// Runs a tool, throwing `failure` on a non-zero exit.
    @discardableResult
    static func check(_ executable: URL, _ arguments: [String], environment: [String: String]? = nil,
                      log: URL? = nil, timeout: TimeInterval = 180, failure: String) async throws -> Result {
        let result = try await run(executable, arguments, environment: environment, log: log, timeout: timeout)
        if result.timedOut { throw LauncherError("That took too long and was stopped. Try again. If it happens again, click Show Log for details.") }
        guard result.status == 0 else { throw LauncherError(failure) }
        return result
    }

    /// Starts a long-running program, such as a game, without waiting for it.
    static func launch(_ executable: URL, _ arguments: [String], environment: [String: String]? = nil,
                       directory: URL? = nil, log: URL) throws -> Process {
        let process = try make(executable, arguments, environment: environment, log: log)
        process.currentDirectoryURL = directory
        try process.run()
        return process
    }

    /// Output goes straight to the log file. Wineserver would hold a pipe open long after its tool has quit.
    private static func make(_ executable: URL, _ arguments: [String], environment: [String: String]?, log: URL?) throws -> Process {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        var output = FileHandle.nullDevice
        if let log {
            Log.append("", to: log, command: ([executable.lastPathComponent] + arguments).joined(separator: " "))
            output = try FileHandle(forWritingTo: log)
            _ = try output.seekToEnd()
        }
        process.standardOutput = output
        process.standardError = output
        return process
    }
}

final class Flag: @unchecked Sendable {
    private var value = false
    private let lock = NSLock()
    func set() { lock.withLock { value = true } }
    var isSet: Bool { lock.withLock { value } }
}

enum Log {
    static func append(_ text: String, to url: URL, command: String? = nil) {
        try? Files.makeDirectory(url.deletingLastPathComponent())
        if !Files.exists(url) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        var entry = "[\(Date().formatted(.iso8601))]"
        if let command { entry += " $ \(command)" }
        entry += "\n" + text + (text.hasSuffix("\n") || text.isEmpty ? "" : "\n")
        try? handle.write(contentsOf: Data(entry.utf8))
    }
}
