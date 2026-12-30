import Foundation

/// Version of a Limbus Company IPA, read from inside the file. Nil for anything else.
func ipaGameVersion(_ file: URL) -> String? {
    let unzip = Process()
    let pipe = Pipe()
    unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    unzip.arguments = ["-p", file.path, "Payload/LimbusCompany.app/Info.plist"]
    unzip.standardOutput = pipe
    unzip.standardError = FileHandle.nullDevice
    guard (try? unzip.run()) != nil else { return nil }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    unzip.waitUntilExit()
    let info = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    guard info?["CFBundleIdentifier"] as? String == "com.ProjectMoon.LimbusCompany" else { return nil }
    return info?["CFBundleShortVersionString"] as? String
}

func isNewer(_ a: String, than b: String) -> Bool {
    a.compare(b, options: .numeric) == .orderedDescending
}
