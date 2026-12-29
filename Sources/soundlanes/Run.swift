import ArgumentParser
import Foundation
import RouteCore

struct Run: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: tr(ko: "저장된 규칙을 포그라운드에서 적용합니다. Ctrl+C로 정리 후 종료합니다.",
                     en: "Apply the saved rules in the foreground. Press Ctrl+C to clean up and quit."))

    func run() async throws {
        let owner = "soundlanes run"
        let lock = try acquireRunLock(owner: owner)
        let store = ConfigStore()
        let loaded = try store.load()
        if loaded.isReadOnly { print("※ \(ConfigError.readOnly(version: loaded.config.version).description)") }

        let system = CoreAudioSystem()
        system.removeStaleRoutes()
        let engine = RouteEngine(system: system)
        let book = RuleBook(loaded.config.routes)

        let server = try ControlServer { request in
            switch request.command {
            case .status:
                return ControlResponse(ok: true, owner: owner, routes: await engine.status())
            case .reload:
                do {
                    let rules = try store.load().config.routes
                    await book.set(rules)
                    await engine.setRules(rules)
                    print(tr(ko: "설정을 다시 읽었습니다: 규칙 \(rules.count)개", en: "Settings reloaded. Rules: \(rules.count)"))
                    return ControlResponse(ok: true, owner: owner)
                } catch {
                    return ControlResponse(ok: false, owner: owner, error: String(describing: error))
                }
            }
        }
        let printer = Task {
            for await event in engine.events {
                let rule = await book.rule(event.ruleID)
                print(describe(event.kind, deviceName: rule?.device.displayName ?? "?", appLabel: rule?.app.bundleID))
            }
        }

        let stop = StopRequests()
        do {
            try await engine.start(rules: loaded.config.routes)
        } catch {
            await engine.stop()
            server.stop()
            throw error
        }
        print(loaded.config.routes.isEmpty
            ? tr(ko: "저장된 규칙이 없습니다. 다른 터미널에서 soundlanes add로 추가하면 바로 적용됩니다.",
                 en: "No saved rules. Add one with soundlanes add in another terminal and it applies right away.")
            : tr(ko: "규칙 \(loaded.config.routes.count)개를 적용합니다. 상태: soundlanes status, 종료: Ctrl+C",
                 en: "Applying saved rules: \(loaded.config.routes.count). Status: soundlanes status, quit: Ctrl+C"))

        let reason = await stop.wait()
        await engine.stop()
        server.stop()
        await printer.value
        withExtendedLifetime(lock) {}
        if case .signal(let number) = reason {
            print("\n" + tr(ko: "\(signalName(number)) 수신: 모든 라우트를 정리했습니다.",
                            en: "Received \(signalName(number)): all routes removed."))
        }
    }
}

/// Rule lookup for printing events; updated on reload.
actor RuleBook {
    private var rules: [UUID: RouteRule]

    init(_ rules: [RouteRule]) { self.rules = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) }) }

    func set(_ newRules: [RouteRule]) { rules = Dictionary(uniqueKeysWithValues: newRules.map { ($0.id, $0) }) }

    func rule(_ id: UUID) -> RouteRule? { rules[id] }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: tr(
        ko: "실행 중인 인스턴스의 라우트 상태를 보여줍니다.", en: "Show route status from the running instance."))

    func run() throws {
        let response: ControlResponse
        do {
            response = try ControlClient.send(ControlRequest(.status))
        } catch let error as ControlError {
            throw CLIError(message: error.description, code: ExitStatus.general)
        }
        guard response.ok, let routes = response.routes else {
            throw CLIError(message: response.error ?? tr(ko: "상태를 가져오지 못했습니다.", en: "Couldn't get the status."),
                           code: ExitStatus.general)
        }
        print(tr(ko: "실행 중", en: "Running") + ": \(response.owner ?? "SoundLanes")")
        guard !routes.isEmpty else {
            print(tr(ko: "규칙이 없습니다.", en: "No rules."))
            return
        }
        var table = Table(tr(ko: "앱", en: "App"), tr(ko: "장치", en: "Device"), tr(ko: "상태", en: "Status"),
                          tr(ko: "프로세스", en: "Processes"), tr(ko: "추가 지연", en: "Added latency"),
                          tr(ko: "입력 레벨", en: "Input level"), tr(ko: "IO 주기", en: "IO cycles"),
                          tr(ko: "메시지", en: "Message"))
        for route in routes {
            table.add(route.bundleID, route.device.displayName, route.phase.label, String(route.processCount),
                      route.extraLatencyMilliseconds.map { String(format: "%+.0f ms", $0) } ?? "",
                      route.inputPeak.map { $0 > 0 ? String(format: "%.1f dBFS", 20 * log10($0)) : tr(ko: "무음", en: "Silent") } ?? "",
                      route.ioCycles.map(String.init) ?? "",
                      route.message ?? "")
        }
        print(table.render())
        if routes.contains(where: { $0.phase == .noPermission }) {
            print("\n※ " + permissionMessage())
        }
    }
}
