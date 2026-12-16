import Foundation

public enum HelperError: Error, Equatable {
  case launch, io, timedOut, failed(Int32), invalidOutput
}

public enum HelperProcess {
  // The translator consumes all of stdin before emitting a single UTF-8 response.
  public static func run(
    _ executable: URL, arguments: [String], input: String?, timeout: Duration
  ) async throws -> String {
    try Task.checkCancellation()
    let child = Process()
    let stdin = Pipe()
    let stdout = Pipe()
    child.executableURL = executable
    child.arguments = arguments
    child.standardInput = stdin
    child.standardOutput = stdout
    child.standardError = FileHandle.nullDevice
    let writer = stdin.fileHandleForWriting
    guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else { throw HelperError.io }
    do { try child.run() } catch { throw HelperError.launch }

    return try await withThrowingTaskGroup(of: String.self) { group in
      group.addTask {
        try await Task.sleep(for: timeout)
        throw HelperError.timedOut
      }
      group.addTask {
        try await withTaskCancellationHandler {
          // Keep blocking pipe reads and process reaping off Swift's cooperative pool.
          try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
              let result = Result<String, Error> {
                let data: Data
                do {
                  if let input { try writer.write(contentsOf: Data(input.utf8)) }
                  try writer.close()
                  data = try stdout.fileHandleForReading.readToEnd() ?? Data()
                } catch {
                  stop(child)
                  child.waitUntilExit()
                  throw HelperError.io
                }
                child.waitUntilExit()
                guard child.terminationStatus == 0 else {
                  throw HelperError.failed(child.terminationStatus)
                }
                guard let value = String(data: data, encoding: .utf8),
                  input == nil || !value.isEmpty
                else { throw HelperError.invalidOutput }
                return value
              }
              continuation.resume(with: result)
            }
          }
        } onCancel: { stop(child) }
      }
      defer { group.cancelAll() }
      do {
        guard let response = try await group.next() else { throw CancellationError() }
        try Task.checkCancellation()
        return response
      } catch {
        try Task.checkCancellation()
        throw error
      }
    }
  }

  private static func stop(_ child: Process) {
    guard child.isRunning else { return }
    child.terminate()
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
      if child.isRunning { kill(child.processIdentifier, SIGKILL) }
    }
  }
}
