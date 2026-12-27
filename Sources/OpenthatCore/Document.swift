package import Foundation

/// One value in a file that only its user can read.
package struct Document<Value: Codable & Sendable>: Sendable {
  package static var usualBytes: Int { 5_000_000 }

  package let file: URL
  private let mostBytes: Int

  package init(_ name: String, in folder: URL, mostBytes: Int = usualBytes) {
    file = folder.appending(path: name)
    self.mostBytes = mostBytes
  }

  /// The value, or nothing when there is none or it cannot be read. What cannot be read is kept apart.
  package func read() -> Value? {
    guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
    if size <= mostBytes, let data = try? Data(contentsOf: file),
      let value = try? JSONDecoder().decode(Value.self, from: data)
    {
      return value
    }
    let aside = file.appendingPathExtension("unreadable")
    try? FileManager.default.removeItem(at: aside)
    try? FileManager.default.moveItem(at: file, to: aside)
    return nil
  }

  /// Replaces the file in one step, so that it is never half there.
  package func write(_ value: Value) throws {
    let folder = file.deletingLastPathComponent()
    try Folder.make(folder)
    let data = try JSONEncoder().encode(value)
    // What would not be read again is an error now, and not at the next start.
    guard data.count <= mostBytes else {
      throw CocoaError(.fileWriteOutOfSpace, userInfo: [NSFilePathErrorKey: file.path])
    }
    let new = folder.appending(path: ".\(file.lastPathComponent).\(UUID().uuidString)")
    do {
      try Folder.create(new, with: data)
      _ = try FileManager.default.replaceItemAt(file, withItemAt: new)
    } catch {
      try? FileManager.default.removeItem(at: new)
      throw error
    }
  }

  package func remove() throws {
    guard FileManager.default.fileExists(atPath: file.path) else { return }
    try FileManager.default.removeItem(at: file)
  }
}

package enum Folder {
  /// Makes a folder for one user, and closes one that others can look into.
  package static func make(_ folder: URL) throws {
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700], ofItemAtPath: folder.path)
  }

  package static func create(_ file: URL, with data: Data) throws {
    guard
      FileManager.default.createFile(
        atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600])
    else { throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path]) }
  }
}
