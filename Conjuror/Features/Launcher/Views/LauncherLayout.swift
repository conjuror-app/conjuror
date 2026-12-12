import CoreGraphics

enum LauncherLayout {
  static let width: CGFloat = 540
  static let windowMargin: CGFloat = 8
  static let contentHorizontalPadding: CGFloat = 18
  static let searchFieldHeight: CGFloat = 38
  static let searchTopPadding: CGFloat = 4
  static let searchBottomPadding: CGFloat = 4
  static let searchHeight: CGFloat = searchFieldHeight + searchTopPadding + searchBottomPadding
  static let collapsedHeight: CGFloat = searchHeight
  static let cornerRadius: CGFloat = collapsedHeight / 2
  static let resultRowHeight: CGFloat = 36
  static let resultSpacing: CGFloat = 2
  static let resultsPadding: CGFloat = 6
  static let resultCornerRadius = cornerRadius - resultsPadding
  static let resultHorizontalPadding = contentHorizontalPadding - resultsPadding
  static let resultIconSize: CGFloat = 22
  static let resultFontSize: CGFloat = 13.5
  static let calculatorCardHeight: CGFloat = 62
  static let splitDetailHeight: CGFloat = 256
  static let splitListWidth: CGFloat = 230
  static let emojiColumnCount = 9
  static let emojiRowHeight: CGFloat = 40
  static let emojiFontSize: CGFloat = 24
  static let emojiRowSpacing: CGFloat = 3
  static let emojiRecentHeaderHeight: CGFloat = 16
  static let emojiInlineBarHeight: CGFloat = 34
  static let statusHeight: CGFloat = 26

  private static let dividerHeight: CGFloat = 1

  static func windowSize(contentHeight: CGFloat) -> CGSize {
    CGSize(
      width: width + windowMargin * 2,
      height: contentHeight + windowMargin * 2
    )
  }

  static func emojiExpandedHeight(
    itemCount: Int,
    hasRecentHeader: Bool,
    hasHotKeyError: Bool,
    maximumVisibleResults: Int
  ) -> CGFloat {
    let rowCount = (itemCount + emojiColumnCount - 1) / emojiColumnCount
    let headerHeight =
      hasRecentHeader ? emojiRecentHeaderHeight + resultSpacing : 0
    let inlineBarHeight = itemCount > 0 ? emojiInlineBarHeight + resultSpacing : 0
    return expandedHeight(
      resultCount: rowCount,
      resultRowHeight: emojiRowHeight,
      resultSpacing: emojiRowSpacing,
      resultsHeaderHeight: headerHeight + inlineBarHeight,
      hasCatalogError: false,
      hasHotKeyError: hasHotKeyError,
      hasLaunchError: false,
      maximumVisibleResults: maximumVisibleResults
    )
  }

  static func expandedHeight(
    resultCount: Int,
    resultRowHeight: CGFloat = resultRowHeight,
    resultSpacing: CGFloat = resultSpacing,
    resultsHeaderHeight: CGFloat = 0,
    extraResultsHeight: CGFloat = 0,
    usesSplitDetail: Bool = false,
    hasCatalogError: Bool,
    hasHotKeyError: Bool,
    hasLaunchError: Bool,
    maximumVisibleResults: Int
  ) -> CGFloat {
    let resultsHeight: CGFloat
    if hasCatalogError {
      resultsHeight = 104
    } else if resultCount == 0 {
      resultsHeight = 72
    } else if usesSplitDetail {
      resultsHeight = splitDetailHeight
    } else {
      let visibleResultCount = min(resultCount, maximumVisibleResults)
      resultsHeight =
        resultsPadding * 2
        + resultsHeaderHeight
        + extraResultsHeight
        + CGFloat(visibleResultCount) * resultRowHeight
        + CGFloat(max(visibleResultCount - 1, 0)) * resultSpacing
    }

    let statusHeight: CGFloat = hasHotKeyError ? Self.statusHeight : 0
    let launchErrorHeight: CGFloat = hasLaunchError ? Self.statusHeight : 0
    return searchHeight
      + dividerHeight
      + statusHeight
      + resultsHeight
      + launchErrorHeight
  }
}
