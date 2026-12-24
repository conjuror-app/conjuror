#if BLOOD_CALCULATOR || BLOOD_BENCHMARK
#if BLOOD_CALCULATOR
import CBloodCalculator
#endif
import Foundation

private struct JSONResult: Decodable {
  let expression: String
  let display: String
  let copyText: String
  let sourceDisplay: String?
  let targetBadge: String?
}

// One synchronous session on the registered thread. No borrowed bytes survive a call.
@MainActor
final class BloodCalculator {
  enum Failure: Error {
    case context
    case runtime(Int32)
    case response, invalidInput
  }
  private let handle: UInt64
  private var output = [UInt8](repeating: 0, count: 256)
  private let decoder = JSONDecoder()

  init(snapshot: Data) throws {
    let opened = snapshot.withUnsafeBytes {
      calc_open($0.bindMemory(to: UInt8.self).baseAddress, $0.count)
    }
    try Self.checkTrap()
    guard opened != 0 else { throw Failure.context }
    handle = opened
  }

  isolated deinit {
    calc_close(handle)
  }

  private static func checkTrap() throws {
    let code = blood_last_trap_code()
    if code != 0 { throw Failure.runtime(code) }
  }

  // Call on clock changes only. Replace the session if zone metadata or rates change.
  func updateClock(_ date: Date) throws {
    guard let seconds = Int64(exactly: date.timeIntervalSince1970.rounded(.down)) else {
      throw Failure.invalidInput
    }
    let status = calc_tick(handle, seconds)
    try Self.checkTrap()
    guard status == 1 else { throw Failure.invalidInput }
  }

  func evaluate(_ input: String, json: Bool = false) throws -> CalculatorResult? {
    var text = input
    let count = try text.withUTF8 { bytes in
      while true {
        let size = output.withUnsafeMutableBufferPointer {
          calc_eval(handle, json, bytes.baseAddress, bytes.count, $0.baseAddress, $0.count)
        }
        try Self.checkTrap()
        guard size >= 0 else { throw Failure.invalidInput }
        guard size <= 1_048_576 else { throw Failure.response }
        if size <= output.count { return Int(size) }
        output = [UInt8](repeating: 0, count: Int(size))
      }
    }
    guard count > 0 else { return nil }
    if json {
      let row = try decoder.decode(JSONResult.self, from: Data(output.prefix(count)))
      return CalculatorResult(
        expression: row.expression,
        display: row.display,
        copyText: row.copyText,
        sourceDisplay: row.sourceDisplay,
        targetBadge: row.targetBadge
      )
    }
    return try output.withUnsafeBytes { raw in
      var index = 0
      func field() throws -> String? {
        guard count - index >= 8 else { throw Failure.response }
        let tag = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: index, as: UInt64.self))
        index += 8
        if tag == 0 { return nil }
        guard tag - 1 <= UInt64(count - index) else { throw Failure.response }
        let end = index + Int(tag - 1)
        defer { index = end }
        guard let value = String(validating: raw[index..<end], as: UTF8.self) else {
          throw Failure.response
        }
        return value
      }
      guard let expression = try field(), let display = try field(), let copy = try field()
      else { throw Failure.response }
      let row = try CalculatorResult(
        expression: expression,
        display: display,
        copyText: copy,
        sourceDisplay: field(),
        targetBadge: field()
      )
      guard index == count else { throw Failure.response }
      return row
    }
  }
}

#endif
