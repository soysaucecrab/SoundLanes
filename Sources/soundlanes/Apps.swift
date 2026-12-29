import ArgumentParser
import RouteCore

struct Apps: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: tr(
        ko: "오디오를 쓰는 프로세스 목록을 보여줍니다.", en: "List processes that use audio."))

    @Flag(name: .long, help: ArgumentHelp(tr(
        ko: "소리를 내고 있지 않은 프로세스도 보여줍니다.", en: "Include processes that aren't playing sound.")))
    var all = false

    func run() throws {
        let processes = try ProcessCatalog.processes()
            .filter { all || $0.isRunningOutput }
            .sorted { ($0.appName.lowercased(), $0.bundleID, $0.pid) < ($1.appName.lowercased(), $1.bundleID, $1.pid) }
        guard !processes.isEmpty else {
            print(all
                ? tr(ko: "오디오 프로세스가 없습니다.", en: "No audio processes.")
                : tr(ko: "지금 소리를 내는 앱이 없습니다. 전체 목록: soundlanes apps --all",
                     en: "No apps are playing sound right now. Full list: soundlanes apps --all"))
            return
        }
        var table = Table(tr(ko: "앱", en: "App"), tr(ko: "번들 ID", en: "Bundle ID"), "PID", tr(ko: "재생 중", en: "Playing"))
        for process in processes {
            table.add(
                process.appName,
                process.bundleID.isEmpty ? tr(ko: "(없음)", en: "(none)") : process.bundleID,
                String(process.pid),
                process.isRunningOutput ? tr(ko: "예", en: "Yes") : "")
        }
        print(table.render())
    }
}
