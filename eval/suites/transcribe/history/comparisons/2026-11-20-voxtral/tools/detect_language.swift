import Foundation
import NaturalLanguage
for path in CommandLine.arguments.dropFirst() {
    let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    let words = text.split(separator: " ").prefix(60).joined(separator: " ")   // ~ first 20–30 s of speech
    let r = NLLanguageRecognizer(); r.processString(words)
    let top = r.languageHypotheses(withMaximum: 2).sorted { $0.value > $1.value }.map { "\($0.key.rawValue)=\(String(format: "%.3f", $0.value))" }
    print(URL(fileURLWithPath: path).lastPathComponent, top.joined(separator: " "))
}
