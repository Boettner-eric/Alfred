// Built-in display brightness via the private DisplayServices framework, plus a display list for alfred.sh.
// External displays have no DisplayServices brightness; alfred.sh and set.sh drive those with m1ddc.
//
//   display list                 JSON array of online displays: id, name, builtin, brightness (built-in only)
//   display set <id> <value>     set a built-in display to 0-100, or step it with +N / -N; prints the new value
import AppKit
import CoreGraphics

typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

let framework = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

func symbol<T>(_ name: String, as type: T.Type) -> T? {
    guard let framework, let pointer = dlsym(framework, name) else { return nil }
    return unsafeBitCast(pointer, to: type)
}

let getBrightness = symbol("DisplayServicesGetBrightness", as: GetBrightness.self)
let setBrightness = symbol("DisplayServicesSetBrightness", as: SetBrightness.self)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

func brightness(_ id: CGDirectDisplayID) -> Int? {
    var value: Float = 0
    guard let getBrightness, getBrightness(id, &value) == 0 else { return nil }
    return Int((value * 100).rounded())
}

func onlineDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetOnlineDisplayList(0, nil, &count)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetOnlineDisplayList(count, &ids, &count)
    // a mirrored display shows up twice: keep the one that is drawn to
    return ids.prefix(Int(count)).filter { CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
}

func names() -> [CGDirectDisplayID: String] {
    var names: [CGDirectDisplayID: String] = [:]
    for screen in NSScreen.screens {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            names[number.uint32Value] = screen.localizedName
        }
    }
    return names
}

let args = CommandLine.arguments

switch args.count > 1 ? args[1] : "" {
case "list":
    let names = names()
    let displays: [[String: Any]] = onlineDisplays().map { id in
        let builtin = CGDisplayIsBuiltin(id) != 0
        var display: [String: Any] = [
            "id": Int(id),
            "name": names[id] ?? (builtin ? "Built-in Display" : "Display \(id)"),
            "builtin": builtin,
        ]
        if builtin, let value = brightness(id) { display["brightness"] = value }
        return display
    }
    let json = try! JSONSerialization.data(withJSONObject: displays, options: [.sortedKeys])
    print(String(data: json, encoding: .utf8)!)

case "set":
    guard args.count == 4, let id = CGDirectDisplayID(args[2]) else { fail("usage: display set <id> <value|+N|-N>") }
    guard CGDisplayIsBuiltin(id) != 0 else { fail("display \(id) is not built-in: use m1ddc") }
    guard let setBrightness, let current = brightness(id) else { fail("DisplayServices is unavailable") }
    let value = args[3]
    guard let number = Int(value) else { fail("not a number: \(value)") }
    let relative = value.hasPrefix("+") || value.hasPrefix("-")
    let target = min(100, max(0, relative ? current + number : number))
    guard setBrightness(id, Float(target) / 100) == 0 else { fail("could not set brightness") }
    print(target)

default:
    fail("usage: display list | display set <id> <value|+N|-N>")
}
