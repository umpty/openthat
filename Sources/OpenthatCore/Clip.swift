package import Foundation

/// One thing that was copied.
package struct Clip: Codable, Equatable, Identifiable, Sendable {
  package enum Kind: String, Codable, Sendable {
    case text, link, picture, files
  }

  package let id: UUID
  package let kind: Kind
  /// What can be searched: the start of the text, the address, or the names of the files.
  package let text: String
  package var date: Date
  /// The program that was in front.
  package let source: String?
  /// Tells whether two copies are the same.
  package let digest: String
  package let bytes: Int
  package let width: Int?
  package let height: Int?
  package let count: Int

  package var title: String {
    switch kind {
    case .text, .link:
      let line = Shown.line(String(text.prefix(1000)))
      return line.isEmpty ? "Empty text" : line
    case .picture: return "Picture, \(width ?? 0) x \(height ?? 0)"
    case .files:
      let first = Shown.line(text.split(separator: "\n").first.map(String.init) ?? "")
      return count > 1 ? "\(first) and \(count - 1) more" : first
    }
  }
}

/// What was on the clipboard, in every form that is kept.
package struct Copied: Sendable, Equatable {
  package static let mostBytes = 20_000_000
  static let mostText = 4000

  package enum Form: String, CaseIterable, Sendable {
    case text = "public.utf8-plain-text"
    case rich = "public.rtf"
    case page = "public.html"
    case picture = "public.png"
    /// The addresses of files, one on each line.
    case files = "public.file-url"
  }

  package var forms: [Form: Data]
  package var size: (width: Int, height: Int)?
  package var source: String?

  package init(forms: [Form: Data], size: (width: Int, height: Int)? = nil, source: String? = nil) {
    self.forms = forms
    self.size = size
    self.source = source
  }

  package static func == (first: Copied, second: Copied) -> Bool {
    first.forms == second.forms && first.source == second.source
  }

  package var bytes: Int { forms.values.reduce(0) { $0 + $1.count } }

  package var files: [URL] {
    (forms[.files].map { String(decoding: $0, as: UTF8.self) } ?? "").split(separator: "\n")
      .compactMap { URL(string: String($0)) }.filter(\.isFileURL)
  }

  package var text: String? { forms[.text].map { String(decoding: $0, as: UTF8.self) } }

  /// A web address and nothing else.
  package var link: URL? {
    guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), text.utf8.count < 4000,
      !text.contains(where: \.isWhitespace), let url = URL(string: text),
      ["http", "https"].contains(url.scheme?.lowercased()), url.host()?.isEmpty == false
    else { return nil }
    return url
  }

  /// How it stands in the history, or nothing when there is nothing to keep.
  func clip(at date: Date) -> Clip? {
    guard bytes > 0, bytes <= Self.mostBytes else { return nil }
    let kind: Clip.Kind
    let shown: String
    let main: Data?
    if !files.isEmpty {
      kind = .files
      shown = files.map(\.lastPathComponent).joined(separator: "\n")
      main = forms[.files]
    } else if let text, !text.allSatisfy(\.isWhitespace) {
      kind = link == nil ? .text : .link
      shown = text
      main = forms[.text]
    } else if forms[.picture] != nil {
      kind = .picture
      shown = ""
      main = forms[.picture]
    } else {
      return nil
    }
    return Clip(
      id: UUID(), kind: kind, text: String(shown.prefix(Self.mostText)), date: date, source: source,
      digest: Digest.of(main ?? Data()), bytes: bytes, width: size?.width, height: size?.height,
      count: files.count)
  }
}
