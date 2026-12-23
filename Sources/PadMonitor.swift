import GameController

final class PadMonitor {
    private let onInput: (PadInput) -> Void
    private let onStatus: (String?, Int?) -> Void
    private var timers: [ObjectIdentifier: Timer] = [:]

    init(onInput: @escaping (PadInput) -> Void, onStatus: @escaping (String?, Int?) -> Void) {
        self.onInput = onInput
        self.onStatus = onStatus
        let nc = NotificationCenter.default
        nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            if let c = note.object as? GCController { self?.attach(c) }
            self?.report()
        }
        nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.report()
        }
        GCController.controllers().forEach { attach($0) }
        report()
    }

    private func report() {
        let c = GCController.controllers().first
        let name = c.map { pad -> String in
            if let vendor = pad.vendorName, !vendor.isEmpty { return vendor }
            return pad.productCategory.isEmpty ? "Controller" : pad.productCategory
        }
        let battery = c?.battery.map { Int($0.batteryLevel * 100) }
        onStatus(name, battery)
    }

    /// Directions repeat while held, so long lists and the keyboard are quick to cross.
    private func bind(_ button: GCControllerButtonInput, _ input: PadInput, repeating: Bool = false) {
        let id = ObjectIdentifier(button)
        button.pressedChangedHandler = { [weak self] _, _, pressed in
            guard let self else { return }
            self.timers[id]?.invalidate()
            self.timers[id] = nil
            guard pressed else { return }
            self.onInput(input)
            guard repeating else { return }
            self.timers[id] = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self, weak button] _ in
                guard let self, button?.isPressed == true else { return }
                self.timers[id] = Timer.scheduledTimer(withTimeInterval: 0.11, repeats: true) { [weak self, weak button] timer in
                    guard button?.isPressed == true else { timer.invalidate(); return }
                    self?.onInput(input)
                }
            }
        }
    }

    private func attach(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        bind(pad.dpad.up, .up, repeating: true); bind(pad.dpad.down, .down, repeating: true)
        bind(pad.dpad.left, .left, repeating: true); bind(pad.dpad.right, .right, repeating: true)
        bind(pad.leftThumbstick.up, .up, repeating: true); bind(pad.leftThumbstick.down, .down, repeating: true)
        bind(pad.leftThumbstick.left, .left, repeating: true); bind(pad.leftThumbstick.right, .right, repeating: true)
        bind(pad.buttonA, .a); bind(pad.buttonB, .b)
        bind(pad.buttonX, .x); bind(pad.buttonY, .y)
        bind(pad.leftShoulder, .lb); bind(pad.rightShoulder, .rb)
        bind(pad.leftTrigger, .lt); bind(pad.rightTrigger, .rt)
        bind(pad.buttonMenu, .start)
    }
}
