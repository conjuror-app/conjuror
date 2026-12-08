import CoreGraphics
import Testing

@testable import Conjuror

@Suite("Launcher Layout")
struct LauncherLayoutTests {
  @Test("Minimal appearance is more compact than standard")
  func testMinimalIsCompact() {
    let standard = LauncherLayout(appearance: .standard)
    let minimal = LauncherLayout(appearance: .minimal)

    #expect(minimal.collapsedHeight < standard.collapsedHeight)
    #expect(height(minimal, resultCount: 5) < height(standard, resultCount: 5))
  }

  @Test("Command Bar appearance uses wider canvas and split detail height")
  func testCommandBarLayoutMetrics() {
    let standard = LauncherLayout(appearance: .standard)
    let commandBar = LauncherLayout(appearance: .commandBar)

    #expect(commandBar.width > standard.width)
    #expect(commandBar.cornerRadius < standard.cornerRadius)
    #expect(
      commandBar.windowSize(contentHeight: 180).width
        > standard.windowSize(contentHeight: 180).width
    )

    let splitHeight = commandBar.expandedHeight(
      resultCount: 2,
      usesSplitDetail: true,
      hasCatalogError: false,
      hasHotKeyError: false,
      hasLaunchError: false,
      maximumVisibleResults: 7
    )
    let listHeight = commandBar.expandedHeight(
      resultCount: 2,
      hasCatalogError: false,
      hasHotKeyError: false,
      hasLaunchError: false,
      maximumVisibleResults: 7
    )
    #expect(splitHeight > listHeight)
  }

  @Test(
    "Each result grows the panel until the visible limit",
    arguments: LauncherAppearance.allCases
  )
  func testHeightCapsVisibleResults(appearance: LauncherAppearance) {
    let layout = LauncherLayout(appearance: appearance)
    let heights = [1, 2, 3, 4, 100].map { height(layout, resultCount: $0, maximum: 3) }

    #expect(layout.collapsedHeight < heights[0])
    #expect(heights[0] < heights[1])
    #expect(heights[1] < heights[2])
    #expect(heights[2] == heights[3])
    #expect(heights[2] == heights[4])
  }

  @Test(
    "Empty states and errors reserve space",
    arguments: LauncherAppearance.allCases
  )
  func testEmptyAndErrorHeights(appearance: LauncherAppearance) {
    let layout = LauncherLayout(appearance: appearance)
    let empty = height(layout, resultCount: 0)
    let results = height(layout, resultCount: 5)

    #expect(layout.collapsedHeight < empty)
    #expect(empty < height(layout, resultCount: 5, hasCatalogError: true))
    #expect(results < height(layout, resultCount: 5, hasHotKeyError: true))
    #expect(results < height(layout, resultCount: 5, hasLaunchError: true))
    #expect(
      height(layout, resultCount: 5, hasHotKeyError: true)
        < height(layout, resultCount: 5, hasHotKeyError: true, hasLaunchError: true)
    )
  }

  @Test(
    "Emoji rows, recent header, and scrolling limit",
    arguments: LauncherAppearance.allCases
  )
  func testEmojiHeights(appearance: LauncherAppearance) {
    let layout = LauncherLayout(appearance: appearance)

    func emojiHeight(_ itemCount: Int, hasRecentHeader: Bool = false) -> CGFloat {
      layout.emojiExpandedHeight(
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
    _ layout: LauncherLayout,
    resultCount: Int,
    hasCatalogError: Bool = false,
    hasHotKeyError: Bool = false,
    hasLaunchError: Bool = false,
    maximum: Int = 7
  ) -> CGFloat {
    layout.expandedHeight(
      resultCount: resultCount,
      hasCatalogError: hasCatalogError,
      hasHotKeyError: hasHotKeyError,
      hasLaunchError: hasLaunchError,
      maximumVisibleResults: maximum
    )
  }
}
