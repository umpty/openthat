import Darwin
import Foundation

struct Usage {
  let wakes: UInt64
  let seconds: Double
  let bytes: UInt64

  init?(_ process: pid_t) {
    var info = rusage_info_current()
    let status = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
        proc_pid_rusage(process, RUSAGE_INFO_CURRENT, $0)
      }
    }
    guard status == 0 else { return nil }
    var base = mach_timebase_info()
    mach_timebase_info(&base)
    let ticks = Double(info.ri_user_time + info.ri_system_time)
    wakes = info.ri_interrupt_wkups + info.ri_pkg_idle_wkups
    seconds = ticks * Double(base.numer) / Double(base.denom) / 1e9
    bytes = info.ri_phys_footprint
  }
}

/// What a process uses while nobody touches it.
func measure(_ process: pid_t, for seconds: Double) -> (
  wakes: UInt64, seconds: Double, megabytes: Double
)? {
  guard let before = Usage(process) else { return nil }
  Thread.sleep(forTimeInterval: seconds)
  guard let after = Usage(process) else { return nil }
  return (after.wakes - before.wakes, after.seconds - before.seconds, Double(after.bytes) / 1e6)
}
