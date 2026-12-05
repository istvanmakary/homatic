import SwiftUI

/// Markdown the way HA's markdown card shows it: paragraphs (a single newline is a line break), headings, lists,
/// quotes, rules, pipe tables and the common inline HTML (`<small>`, `<b>`, `<i>`, `<br>`). Inline formatting
/// (bold, italic, code, links) goes through `AttributedString`.
struct MarkdownText: View {
    let source: String
    var font: Font = Typo.header

    var body: some View {
        let blocks = MarkdownBlock.parse(source)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in block(b) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func block(_ b: MarkdownBlock) -> some View {
        switch b {
        case .paragraph(let lines):
            Text(MarkdownBlock.inline(lines)).font(font).lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .heading(let level, let text):
            Text(MarkdownBlock.inline([text]))
                .font(.system(level <= 1 ? .title3 : level == 2 ? .headline : .subheadline, design: .rounded, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
        case .quote(let lines):
            Text(MarkdownBlock.inline(lines)).font(font).foregroundStyle(.secondary)
                .padding(.leading, 10)
                .overlay(alignment: .leading) { Capsule().fill(.secondary.opacity(0.4)).frame(width: 3) }
                .frame(maxWidth: .infinity, alignment: .leading)
        case .rule:
            Divider()
        case .table(let header, let align, let rows):
            let grid = MarkdownTable(header: header, align: align, rows: rows)
            ViewThatFits(in: .horizontal) {
                grid
                ScrollView(.horizontal, showsIndicators: false) { grid }
            }
        }
    }
}

private struct MarkdownTable: View {
    let header: [String]
    let align: [HorizontalAlignment]
    let rows: [[String]]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
            GridRow {
                ForEach(header.indices, id: \.self) { i in
                    Text(MarkdownBlock.inline([header[i]])).fontWeight(.semibold).foregroundStyle(.secondary)
                        .gridColumnAlignment(align[i])
                }
            }
            Divider()
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(header.indices, id: \.self) { i in
                        Text(MarkdownBlock.inline([i < rows[r].count ? rows[r][i] : ""]))
                    }
                }
            }
        }
        .font(.system(.subheadline, design: .rounded).monospacedDigit())
        .fixedSize(horizontal: true, vertical: false)
    }
}

enum MarkdownBlock {
    case paragraph([String])
    case heading(Int, String)
    case quote([String])
    case rule
    case table(header: [String], align: [HorizontalAlignment], rows: [[String]])

    static func parse(_ source: String) -> [MarkdownBlock] {
        let normalized = source
            .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "&nbsp;", with: " ")
        let lines = normalized.components(separatedBy: "\n")
        var out: [MarkdownBlock] = [], para: [String] = [], quote: [String] = []
        func flush() {
            if !para.isEmpty { out.append(.paragraph(para)); para = [] }
            if !quote.isEmpty { out.append(.quote(quote)); quote = [] }
        }
        var i = 0
        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty {
                flush()
            } else if t.hasPrefix("|"), i + 1 < lines.count, let align = separator(lines[i + 1]) {
                flush()
                let header = cells(t)
                var rows: [[String]] = []
                i += 2
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(lines[i])); i += 1
                }
                let n = header.count
                out.append(.table(header: header, align: (0..<n).map { $0 < align.count ? align[$0] : .leading }, rows: rows))
                continue
            } else if let m = t.firstMatch(of: /^(#{1,6})\s+(.*)$/) {
                flush()
                out.append(.heading(m.1.count, String(m.2)))
            } else if t.wholeMatch(of: /(-{3,}|\*{3,}|_{3,})/) != nil {
                flush()
                out.append(.rule)
            } else if t.hasPrefix(">") {
                if !para.isEmpty { out.append(.paragraph(para)); para = [] }
                quote.append(String(t.dropFirst()).trimmingCharacters(in: .whitespaces))
            } else if let m = t.firstMatch(of: /^[-*+]\s+(.*)$/) {
                if !quote.isEmpty { out.append(.quote(quote)); quote = [] }
                let indent = line.prefix { $0 == " " }.count >= 2 ? "    " : ""
                para.append(indent + "•  " + m.1)
            } else {
                if !quote.isEmpty { out.append(.quote(quote)); quote = [] }
                para.append(t)
            }
            i += 1
        }
        flush()
        return out
    }

    /// "|:--|--:|:-:|" → column alignments; nil if the line isn't a table separator.
    private static func separator(_ line: String) -> [HorizontalAlignment]? {
        let parts = cells(line)
        guard !parts.isEmpty, parts.allSatisfy({ $0.wholeMatch(of: /:?-+:?/) != nil }) else { return nil }
        return parts.map { p in
            switch (p.hasPrefix(":"), p.hasSuffix(":")) {
            case (true, true): .center
            case (false, true): .trailing
            default: .leading
            }
        }
    }

    private static func cells(_ line: String) -> [String] {
        var t = line.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|") { t.removeLast() }
        return t.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Lines → one attributed text: inline Markdown per line, `<small>…</small>` (may span lines) smaller and dimmer.
    static func inline(_ lines: [String]) -> AttributedString {
        var out = AttributedString()
        var small = false
        for (n, raw) in lines.enumerated() {
            if n > 0 { out.append(AttributedString("\n")) }
            let line = raw
                .replacingOccurrences(of: #"</?(b|strong)>"#, with: "**", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"</?(i|em)>"#, with: "*", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"</?(span|div|font|center|p|u|sup|sub|ha-icon|ha-alert)\b[^>]*>"#, with: "",
                                      options: [.regularExpression, .caseInsensitive])
            var rest = Substring(line)
            while !rest.isEmpty {
                let tag = small ? "</small>" : "<small>"
                let r = rest.range(of: tag, options: .caseInsensitive)
                let piece = r.map { rest[..<$0.lowerBound] } ?? rest
                if !piece.isEmpty {
                    var a = (try? AttributedString(markdown: String(piece),
                                                   options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                        ?? AttributedString(piece)
                    if small {
                        a.swiftUI.font = .system(.footnote, design: .rounded)
                        a.swiftUI.foregroundColor = .secondary
                    }
                    out.append(a)
                }
                guard let r else { break }
                small.toggle()
                rest = rest[r.upperBound...]
            }
        }
        return out
    }
}
