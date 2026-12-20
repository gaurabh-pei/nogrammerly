import Foundation
import Testing
@testable import Nogrammerly

/// #25: Slack's composer answers AXBoundsForRange with an empty rect, so ranges are mapped onto its paragraph children.
struct ChildTextBoundsTests {

  // MARK: Internal

  @Test
  func rangeInFirstParagraphKeepsItsOffset() {
    let result = SystemWritingAssistant.childRange(of: NSRange(location: 6, length: 8), in: value, childTexts: children)
    #expect(result?.index == 0)
    #expect(result?.range == NSRange(location: 6, length: 8))
  }

  @Test
  func rangeInLaterParagraphIsRelativeToThatChild() {
    let wrng = (value as NSString).range(of: "wrng")
    let result = SystemWritingAssistant.childRange(of: wrng, in: value, childTexts: children)
    #expect(result?.index == 1)
    #expect(result?.range == NSRange(location: 26, length: 4))
  }

  @Test
  func repeatedParagraphTextMapsToTheRightChild() {
    let text = "teh\nteh"
    let result = SystemWritingAssistant.childRange(of: NSRange(location: 4, length: 3), in: text, childTexts: ["teh", "teh"])
    #expect(result?.index == 1)
    #expect(result?.range == NSRange(location: 0, length: 3))
  }

  @Test
  func emptyChildrenAreSkipped() {
    let result = SystemWritingAssistant.childRange(
      of: NSRange(location: 5, length: 3),
      in: "one\n\ntwo",
      childTexts: ["one", "", "two"]
    )

    #expect(result?.index == 2)
    #expect(result?.range == NSRange(location: 0, length: 3))
  }

  @Test
  func rangeAcrossParagraphsOrUnknownTextGivesNil() {
    #expect(SystemWritingAssistant.childRange(of: NSRange(location: 15, length: 10), in: value, childTexts: children) == nil)

    #expect(SystemWritingAssistant
      .childRange(of: NSRange(location: 0, length: 3), in: value, childTexts: ["something else"]) == nil)
  }

  // MARK: Private

  // Shape probed from Slack 4.53: one AXStaticText per paragraph, joined by "\n" in the field's value.
  private let value = "First paragrap here.\nSecnd line has a typo, ok wrng."
  private let children = ["First paragrap here.", "Secnd line has a typo, ok wrng."]

}
