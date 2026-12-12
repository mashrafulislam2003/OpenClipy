import Foundation

enum CodeLanguage: String, CaseIterable {
    case swift
    case javascript
    case typescript
    case python
    case json
    case shell
    case sql
    case html
    case css
    case ruby
    case go
    case java
    case c
    case cpp
    case unknown

    var displayName: String {
        switch self {
        case .swift:
            return "Swift"
        case .javascript:
            return "JavaScript"
        case .typescript:
            return "TypeScript"
        case .python:
            return "Python"
        case .json:
            return "JSON"
        case .shell:
            return "Shell"
        case .sql:
            return "SQL"
        case .html:
            return "HTML"
        case .css:
            return "CSS"
        case .ruby:
            return "Ruby"
        case .go:
            return "Go"
        case .java:
            return "Java"
        case .c:
            return "C"
        case .cpp:
            return "C++"
        case .unknown:
            return "Code"
        }
    }
}

enum CodeLanguageDetector {
    static func detect(in text: String) -> CodeLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .unknown
        }

        if looksLikeJSON(trimmed) {
            return .json
        }

        let scores: [CodeLanguage: Int] = [
            .swift: markers(
                in: trimmed,
                ["func ", "import Swift", "guard let", "if let", "struct ", "enum ", "@objc", "print(", "->"]
            ),
            .javascript: markers(
                in: trimmed,
                ["const ", "function ", "=>", "console.log", "document.", "require(", "let ", "==="]
            ),
            .typescript: markers(
                in: trimmed,
                ["interface ", ": string", ": number", "type ", "export ", "import {", "readonly "]
            ),
            .python: markers(
                in: trimmed,
                ["def ", "print(", "elif ", "self.", "None", "True", "False", "import "]
            ),
            .shell: markers(
                in: trimmed,
                ["#!/bin/", "echo ", "sudo ", "mkdir ", "grep ", " | ", "export "]
            ),
            .sql: markers(
                in: trimmed.uppercased(),
                ["SELECT ", "FROM ", "WHERE ", "INSERT INTO", "UPDATE ", "JOIN ", "CREATE TABLE"]
            ),
            .html: markers(in: trimmed, ["<!DOCTYPE", "<html", "<div", "</", "class=\""]),
            .css: markers(in: trimmed, ["color:", "margin:", "padding:", "display:", "font-size:", "background:"]),
            .ruby: markers(in: trimmed, ["def ", "end", "puts ", "require ", "do |"]),
            .go: markers(in: trimmed, ["package ", "func ", "fmt.", ":=", "go func"]),
            .java: markers(in: trimmed, ["public class", "System.out", "void ", "import java", "private "]),
            .c: markers(in: trimmed, ["#include", "printf(", "int main", "malloc(", "NULL"]),
            .cpp: markers(in: trimmed, ["#include", "std::", "cout <<", "template<", "nullptr"])
        ]

        guard let best = scores.max(by: { $0.value < $1.value }), best.value >= 2 else {
            return .unknown
        }

        let tied = scores.filter { $0.value == best.value }
        if tied.count > 1, best.key != .cpp {
            return .unknown
        }

        return best.key
    }

    private static func markers(in text: String, _ markers: [String]) -> Int {
        markers.reduce(into: 0) { count, marker in
            if text.contains(marker) {
                count += 1
            }
        }
    }

    private static func looksLikeJSON(_ text: String) -> Bool {
        guard text.hasPrefix("{") || text.hasPrefix("[") else {
            return false
        }
        guard let data = text.data(using: .utf8) else {
            return false
        }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }
}
