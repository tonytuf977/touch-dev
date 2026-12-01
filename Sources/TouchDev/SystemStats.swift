import Foundation
import IOKit.ps

struct StatsSnapshot {
    var cpuPercent: Double = 0
    var ramUsedBytes: UInt64 = 0
    var ramTotalBytes: UInt64 = 0
    var batteryPercent: Int?
    var isCharging = false

    var ramFreeBytes: UInt64 { ramTotalBytes > ramUsedBytes ? ramTotalBytes - ramUsedBytes : 0 }
}

final class SystemStats {
    private var previousTicks: [UInt32] = []

    func sample() -> StatsSnapshot {
        var snap = StatsSnapshot()
        snap.cpuPercent = readCPU()
        (snap.ramUsedBytes, snap.ramTotalBytes) = readMemory()
        (snap.batteryPercent, snap.isCharging) = readBattery()
        return snap
    }

    private func readCPU() -> Double {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return 0 }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }

        let states = Int(CPU_STATE_MAX)
        var current: [UInt32] = []
        for i in 0..<Int(cpuCount) {
            for s in 0..<states { current.append(UInt32(bitPattern: info[i * states + s])) }
        }
        defer { previousTicks = current }
        guard previousTicks.count == current.count else { return 0 }

        var busy: UInt64 = 0, total: UInt64 = 0
        for i in 0..<Int(cpuCount) {
            let base = i * states
            func delta(_ state: Int32) -> UInt64 {
                UInt64(current[base + Int(state)] &- previousTicks[base + Int(state)])
            }
            let user = delta(CPU_STATE_USER), sys = delta(CPU_STATE_SYSTEM)
            let nice = delta(CPU_STATE_NICE), idle = delta(CPU_STATE_IDLE)
            busy += user + sys + nice
            total += user + sys + nice + idle
        }
        return total == 0 ? 0 : Double(busy) / Double(total) * 100
    }

    private func readMemory() -> (used: UInt64, total: UInt64) {
        let total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total) }
        let page = UInt64(vm_kernel_page_size)
        // Same breakdown Activity Monitor uses for "Memory Used".
        let used = (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        return (min(used, total), total)
    }

    private func readBattery() -> (Int?, Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return (nil, false) }
        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let onAC = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            return (current * 100 / max, charging || onAC)
        }
        return (nil, false)
    }
}
