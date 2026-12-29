import ArgumentParser
import CoreAudio
import Foundation
import RouteCore

struct Devices: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: tr(
        ko: "출력 장치 목록을 보여줍니다.", en: "List output devices."))

    func run() throws {
        var table = Table(tr(ko: "기본", en: "Default"), tr(ko: "이름", en: "Name"), "UID",
                          tr(ko: "샘플레이트", en: "Sample rate"), tr(ko: "지연", en: "Latency"),
                          tr(ko: "연결", en: "Connection"))
        for device in try DeviceCatalog.outputDevices() {
            table.add(
                device.isDefault ? "*" : "",
                device.name,
                device.uid,
                formatRate(device.sampleRate),
                String(format: "%.1f ms", device.latencyMilliseconds),
                transportName(device.transportType))
        }
        print(table.render())
    }
}

func formatRate(_ rate: Double) -> String {
    rate.truncatingRemainder(dividingBy: 1000) == 0
        ? "\(Int(rate / 1000)) kHz"
        : String(format: "%.1f kHz", rate / 1000)
}

func transportName(_ type: UInt32) -> String {
    switch type {
    case kAudioDeviceTransportTypeBuiltIn: tr(ko: "내장", en: "Built-in")
    case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: "Bluetooth"
    case kAudioDeviceTransportTypeUSB: "USB"
    case kAudioDeviceTransportTypeHDMI: "HDMI"
    case kAudioDeviceTransportTypeDisplayPort: "DisplayPort"
    case kAudioDeviceTransportTypeAirPlay: "AirPlay"
    case kAudioDeviceTransportTypeThunderbolt: "Thunderbolt"
    case kAudioDeviceTransportTypeAggregate: "Aggregate"
    case kAudioDeviceTransportTypeVirtual: tr(ko: "가상", en: "Virtual")
    default: tr(ko: "기타", en: "Other")
    }
}
