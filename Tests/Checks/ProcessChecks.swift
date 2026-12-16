import Foundation
import RelayCore

func checkProcesses() async throws {
  let payload = String(repeating: "שלום 🌍", count: 8192)
  let echoed = try await HelperProcess.run(
    URL(fileURLWithPath: "/bin/cat"), arguments: [], input: payload, timeout: .seconds(5))
  precondition(echoed == payload)
  let shell = URL(fileURLWithPath: "/bin/sh")
  for (script, expected) in [
    ("exit 7", HelperError.failed(7)), ("exit 0", .invalidOutput),
    ("trap '' TERM; exec /bin/sleep 10", .timedOut),
  ] {
    do {
      _ = try await HelperProcess.run(
        shell, arguments: ["-c", script], input: "", timeout: .milliseconds(500))
      preconditionFailure("Expected helper error")
    } catch let error as HelperError { precondition(error == expected) }
  }
  let start = ContinuousClock.now
  let job = Task {
    try await HelperProcess.run(
      URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], input: nil, timeout: .seconds(15))
  }
  try await Task.sleep(for: .milliseconds(150))
  job.cancel()
  do {
    _ = try await job.value
    preconditionFailure("Expected cancellation")
  } catch is CancellationError {}
  precondition(start.duration(to: .now) < .seconds(5))
}
