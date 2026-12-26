import Foundation

/// Turns cumulative counters into the `v2ray_box/stats` payload.
struct SpeedMeter {
    private var previous: TunnelTraffic?

    /// Nil for the first sample, for a sample that was already seen and after a
    /// counter reset: none of them has a meaningful speed.
    mutating func payload(for sample: TunnelTraffic) -> [String: Int64]? {
        defer { previous = sample }
        guard
            let previous,
            sample.time > previous.time,
            sample.uplink >= previous.uplink,
            sample.downlink >= previous.downlink
        else { return nil }
        let elapsed = sample.time - previous.time
        var payload: [String: Int64] = [
            "uplink": Int64(Double(sample.uplink - previous.uplink) / elapsed),
            "downlink": Int64(Double(sample.downlink - previous.downlink) / elapsed),
            "uplink-total": sample.uplink,
            "downlink-total": sample.downlink,
        ]
        payload["connections-in"] = sample.connectionsIn.map(Int64.init)
        payload["connections-out"] = sample.connectionsOut.map(Int64.init)
        return payload
    }
}
