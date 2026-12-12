// Keyboard backlight via the private CoreBrightness KeyboardBrightnessClient (the class the brightness keys drive).
//
//   keyboard get                      JSON: brightness (0-100) and auto (ambient light auto-brightness)
//   keyboard set <value|+N|-N> [--hud]  set the backlight to 0-100, or step it; prints the new value.
//                                      --hud shows macOS's own keyboard brightness HUD (needs Accessibility)
//   keyboard key <up|down> [--hud]    one step, exactly like the brightness keys; prints the new value.
//                                      --hud presses the real key, for its HUD (needs Accessibility)
//   keyboard auto <on|off|toggle>     ambient light auto-brightness; prints on or off
import AppKit

typealias GetFloat = @convention(c) (AnyObject, Selector, UInt64) -> Float
typealias GetBool = @convention(c) (AnyObject, Selector, UInt64) -> Bool
typealias SetFloat = @convention(c) (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool
typealias SetBool = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
      let clientClass = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type
else { fail("CoreBrightness is unavailable") }

let client = clientClass.init()

func method<T>(_ name: String, as type: T.Type) -> (Selector, T) {
    let selector = NSSelectorFromString(name)
    guard client.responds(to: selector) else { fail("KeyboardBrightnessClient has no \(name)") }
    return (selector, unsafeBitCast(client.method(for: selector), to: type))
}

// the built-in keyboard; an external Apple keyboard with a backlight would show up here too
let keyboards = client.perform(NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber] ?? []
let (builtInSelector, isBuiltIn) = method("isKeyboardBuiltIn:", as: GetBool.self)
guard let keyboard = (keyboards.first { isBuiltIn(client, builtInSelector, $0.uint64Value) } ?? keyboards.first)?.uint64Value
else { fail("no backlit keyboard found") }

func brightness() -> Int {
    let (selector, get) = method("brightnessForKeyboard:", as: GetFloat.self)
    return Int((get(client, selector, keyboard) * 100).rounded())
}

// setBrightness:forKeyboard: fades over 350ms (500ms to off); its fadeSpeed variant takes the fade in ms: 0 is instant
func setBrightness(_ level: Float) -> Bool {
    let (selector, set) = method("setBrightness:fadeSpeed:commit:forKeyboard:", as: SetFloat.self)
    return set(client, selector, min(1, max(0, level)), 0, true, keyboard)
}

func autoBrightness() -> Bool {
    let (selector, get) = method("isAutoBrightnessEnabledForKeyboard:", as: GetBool.self)
    return get(client, selector, keyboard)
}

// The brightness keys move the backlight between 16 steps (6.25% each), snapping to them from in between.
let keyStep: Float = 1.0 / 16

func pressKey(up: Bool) {
    let key: UInt32 = up ? 21 : 22  // NX_KEYTYPE_ILLUMINATION_UP / _DOWN
    for state: UInt32 in [0xa, 0xb] {  // key down, key up
        NSEvent.otherEvent(
            with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state) << 8),
            timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: Int(key << 16 | state << 8), data2: -1
        )?.cgEvent?.post(tap: .cghidEventTap)
    }
}

// The key press is handled asynchronously: wait (at most 0.6s) for its effect before reading or setting again
func wait(until done: () -> Bool) {
    for _ in 0..<40 where !done() { usleep(15_000) }
}

// macOS only draws its keyboard brightness HUD for the key itself, so for an exact level send one real key
// press: start one step short of the step nearest the target and press towards it. The HUD shows that step;
// the caller then sets the exact level, after the key's step has landed so the late press can't move it off.
func showHUD(towards target: Int, from current: Int, read: () -> Float) {
    let nearest = (Float(target) / 100 / keyStep).rounded() * keyStep
    let up = target > current || target == 100 || (target == current && target != 0)
    let start = min(1, max(0, up ? nearest - keyStep : nearest + keyStep))
    _ = setBrightness(start)
    wait { abs(read() - start) < 0.01 }
    pressKey(up: up)
    wait { abs(read() - start) > 0.01 }
}

let args = CommandLine.arguments

switch args.count > 1 ? args[1] : "" {
case "get":
    let json = try! JSONSerialization.data(withJSONObject: ["brightness": brightness(), "auto": autoBrightness()], options: [.sortedKeys])
    print(String(data: json, encoding: .utf8)!)

case "set":
    let hud = args.contains("--hud")
    let values = args.dropFirst(2).filter { $0 != "--hud" }
    guard values.count == 1, let value = values.first, let number = Int(value) else { fail("usage: keyboard set <value|+N|-N> [--hud]") }
    let current = brightness()
    let relative = value.hasPrefix("+") || value.hasPrefix("-")
    let target = min(100, max(0, relative ? current + number : number))
    if hud, AXIsProcessTrusted() {
        let (getSelector, get) = method("brightnessForKeyboard:", as: GetFloat.self)
        showHUD(towards: target, from: current, read: { get(client, getSelector, keyboard) })
    }
    guard setBrightness(Float(target) / 100) else { fail("could not set keyboard brightness") }
    print(target)

case "key":
    let hud = args.contains("--hud")
    let keys = args.dropFirst(2).filter { $0 != "--hud" }
    guard keys.count == 1, let direction = keys.first, ["up", "down"].contains(direction) else { fail("usage: keyboard key <up|down> [--hud]") }
    let up = direction == "up"
    let (getSelector, get) = method("brightnessForKeyboard:", as: GetFloat.self)
    let before = get(client, getSelector, keyboard)
    if hud, AXIsProcessTrusted() {
        pressKey(up: up)
        wait { abs(get(client, getSelector, keyboard) - before) > 0.001 }
        // the key fades to its step: set the step again, without the fade
        _ = setBrightness(get(client, getSelector, keyboard))
    } else {
        // no HUD wanted, or no Accessibility to press the key: take the same step the key would, silently
        let index = up ? (before / keyStep + 0.01).rounded(.down) + 1 : (before / keyStep - 0.01).rounded(.up) - 1
        guard setBrightness(index * keyStep) else { fail("could not set keyboard brightness") }
    }
    print(brightness())

case "auto":
    let mode = args.count > 2 ? args[2] : "toggle"
    let enable: Bool
    switch mode {
    case "on": enable = true
    case "off": enable = false
    case "toggle": enable = !autoBrightness()
    default: fail("usage: keyboard auto <on|off|toggle>")
    }
    let (selector, set) = method("enableAutoBrightness:forKeyboard:", as: SetBool.self)
    guard set(client, selector, enable, keyboard) else { fail("could not change auto-brightness") }
    print(enable ? "on" : "off")

default:
    fail("usage: keyboard get | keyboard set <value|+N|-N> | keyboard auto <on|off|toggle>")
}
