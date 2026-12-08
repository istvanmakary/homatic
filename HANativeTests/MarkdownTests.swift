import Foundation
import SwiftUI
import Testing
@testable import HANative

@Suite struct MarkdownParseTests {
    /// A compact, comparable form of the blocks.
    func shape(_ blocks: [MarkdownBlock]) -> [String] {
        blocks.map {
            switch $0 {
            case .paragraph(let l): return "p:" + l.joined(separator: "|")
            case .heading(let n, let t): return "h\(n):\(t)"
            case .quote(let l): return "q:" + l.joined(separator: "|")
            case .rule: return "hr"
            case .table(let h, _, let rows): return "t:" + h.joined(separator: ",") + "/" + rows.map { $0.joined(separator: ",") }.joined(separator: ";")
            }
        }
    }

    @Test func paragraphsHeadingsRules() {
        let md = "# Cím\nelső sor\nmásodik sor\n\n### Alcím\n---\nvége"
        #expect(shape(MarkdownBlock.parse(md)) == ["h1:Cím", "p:első sor|második sor", "h3:Alcím", "hr", "p:vége"])
    }

    @Test func listsAreBulletedAndIndented() {
        let md = "- egy\n* kettő\n  + belső"
        #expect(shape(MarkdownBlock.parse(md)) == ["p:•  egy|•  kettő|    •  belső"])
    }

    @Test func quotesEndAtOtherContent() {
        let md = "> idézet\n>második\nutána"
        #expect(shape(MarkdownBlock.parse(md)) == ["q:idézet|második", "p:utána"])
    }

    @Test func brAndNbsp() {
        #expect(shape(MarkdownBlock.parse("a<br>b<BR/>c&nbsp;d")) == ["p:a|b|c d"])
    }

    @Test func tables() {
        let md = "| Név | Érték | Közép |\n|:--|--:|:-:|\n| a | 1 | x |\n| b | 2 |\nutána"
        let blocks = MarkdownBlock.parse(md)
        #expect(shape(blocks) == ["t:Név,Érték,Közép/a,1,x;b,2", "p:utána"])
        guard case .table(_, let align, _) = blocks.first else { Issue.record("no table"); return }
        #expect(align == [.leading, .trailing, .center])
    }

    @Test func pipeLineWithoutSeparatorIsText() {
        #expect(shape(MarkdownBlock.parse("| nem tábla |\nsima")) == ["p:| nem tábla ||sima"])
    }

    @Test func inlineMarkupAndSmall() {
        let s = MarkdownBlock.inline(["<b>Fontos</b> szöveg <small>apró</small>", "<span style=x>második</span>"])
        #expect(String(s.characters) == "Fontos szöveg apró\nmásodik")
        let bold = s.runs.first { String(s[$0.range].characters) == "Fontos" }
        #expect(bold?.inlinePresentationIntent?.contains(.stronglyEmphasized) == true)
        let small = s.runs.first { String(s[$0.range].characters) == "apró" }
        #expect(small?.swiftUI.foregroundColor == .secondary)
    }

    @Test func smallSpansLines() {
        let s = MarkdownBlock.inline(["<small>egy", "kettő</small> három"])
        let three = s.runs.first { String(s[$0.range].characters).contains("három") }
        let two = s.runs.first { String(s[$0.range].characters) == "kettő" }
        #expect(two?.swiftUI.foregroundColor == .secondary)
        #expect(three?.swiftUI.foregroundColor == nil)
    }
}
