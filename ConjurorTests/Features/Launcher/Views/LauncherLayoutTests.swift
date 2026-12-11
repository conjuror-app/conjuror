import CoreGraphics
import Testing

@testable import Conjuror

@Suite("Launcher Layout")
struct LauncherLayoutTests {
  @Test("Split detail uses a dedicated height at the standard width")
  func testSplitDetailMetrics() {
    let splitHeight = LauncherLayout.expandedHeight(
      resultCount: 2,
      usesSplitDetail: true,
      hasCatalogError: false,
      hasHotKeyError: false,
      hasLaunchError: false,
      maximumVisibleResults: 7
    )
    let listHeight = height(resultCount: 2)
    #expect(splitHeight > listHeight)
  }

  @Test("Each result grows the panel until the visible limit")
  func testHeightCapsVisibleResults() {
    let heights = [1, 2, 3, 4, 100].map { height(resultCount: $0, maximum: 3) }

    #expect(LauncherLayout.collapsedHeight < heights[0])
    #expect(heights[0] < heights[1])
    #expect(heights[1] < heights[2])
    #expect(heights[2] == heights[3])
    #expect(heights[2] == heights[4])
  }

  @Test("Empty states and errors reserve space")
  func testEmptyAndErrorHeights() {
    let empty = height(resultCount: 0)
    let results = height(resultCount: 5)

    #expect(LauncherLayout.collapsedHeight < empty)
    #expect(empty < height(resultCount: 5, hasCatalogError: true))
    #expect(results < height(resultCount: 5, hasHotKeyError: true))
    #expect(results < height(resultCount: 5, hasLaunchError: true))
    #expect(
      height(resultCount: 5, hasHotKeyError: true)
        < height(resultCount: 5, hasHotKeyError: true, hasLaunchError: true)
    )
  }

  @Test("Emoji rows, recent header, and scrolling limit")
  func testEmojiHeights() {
    func emojiHeight(_ itemCount: Int, hasRecentHeader: Bool = false) -> CGFloat {
      LauncherLayout.emojiExpandedHeight(
        itemCount: itemCount,
        hasRecentHeader: hasRecentHeader,
        hasHotKeyError: false,
        maximumVisibleResults: 3
      )
    }

    #expect(emojiHeight(1) == emojiHeight(9))
    #expect(emojiHeight(9) < emojiHeight(10))
    #expect(emojiHeight(27) < emojiHeight(27, hasRecentHeader: true))
    #expect(emojiHeight(27) == emojiHeight(28))
    #expect(emojiHeight(27) == emojiHeight(100))
  }

  private func height(
    resultCount: Int,
    hasCatalogError: Bool = false,
    hasHotKeyError: Bool = false,
    hasLaunchError: Bool = false,
    maximum: Int = 7
  ) -> CGFloat {
    LauncherLayout.expandedHeight(
      resultCount: resultCount,
      hasCatalogError: hasCatalogError,
      hasHotKeyError: hasHotKeyError,
      hasLaunchError: hasLaunchError,
      maximumVisibleResults: maximum
    )
  }
}
