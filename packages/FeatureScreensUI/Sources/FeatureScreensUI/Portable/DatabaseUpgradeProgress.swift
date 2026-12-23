struct DatabaseUpgradeProgress: Equatable {
    let fraction: Double
    let percent: Int
    let isAnimated: Bool

    init?(_ progress: Float, shown: Double?, percent shownPercent: Int?) {
        let value = min(1, max(0, progress))
        guard shown != Double(value) else { return nil }
        fraction = Double(value)
        percent = Int((value * 100).rounded())
        isAnimated = percent > 0 && (shownPercent ?? 0) > 0
    }
}
