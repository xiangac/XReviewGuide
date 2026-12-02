import Foundation
import Testing
@testable import XReviewGuide

@Suite("XReviewGuideDecision")
struct XReviewGuideDecisionTests {
    let config = XReviewGuideConfig(appStoreID: "123")

    @Test func completedPositiveBlocksPrompt() {
        var account = XReviewAccountState()
        account.codes["streak_7"] = XReviewCodeState(completedPositive: true)
        let ok = XReviewGuideDecision.shouldShowSatisfaction(
            code: "streak_7",
            device: XReviewDeviceState(),
            account: account,
            version: "1.0",
            config: config
        )
        #expect(!ok)
    }

    @Test func cooldownBlocksPrompt() {
        let now = Date()
        var account = XReviewAccountState()
        account.codes["streak_7"] = XReviewCodeState(
            cooldownUntil: now.addingTimeInterval(10 * 24 * 60 * 60)
        )
        let ok = XReviewGuideDecision.shouldShowSatisfaction(
            code: "streak_7",
            device: XReviewDeviceState(),
            account: account,
            version: "1.0",
            config: config,
            now: now
        )
        #expect(!ok)
    }

    @Test func otherCodeNotBlockedBySiblingCooldown() {
        let now = Date()
        var account = XReviewAccountState()
        account.lastSatisfactionPromptAt = now
        account.codes["streak_7"] = XReviewCodeState(
            cooldownUntil: now.addingTimeInterval(30 * 24 * 60 * 60)
        )
        let ok = XReviewGuideDecision.shouldShowSatisfaction(
            code: "bookkeeping_10",
            device: XReviewDeviceState(),
            account: account,
            version: "1.0",
            config: config,
            now: now
        )
        #expect(ok)
    }

    @Test func promptShownUsesFullHoursNotCalendarDay() {
        let now = Date()
        // 29.5 个日历日差若按 calendar day 可能已 ≥30；按满 24h×30 仍应冷却
        let shown = now.addingTimeInterval(-29.5 * 24 * 60 * 60)
        var account = XReviewAccountState()
        account = XReviewGuideDecision.applyingPromptShown(
            code: "streak_7",
            account: account,
            config: config,
            now: shown
        )
        let ok = XReviewGuideDecision.shouldShowSatisfaction(
            code: "streak_7",
            device: XReviewDeviceState(),
            account: account,
            version: "1.0",
            config: config,
            now: now
        )
        #expect(!ok)
        #expect(account.codes["streak_7"]?.cooldownUntil != nil)
    }

    @Test func positiveMarksCompletedAndCountsDevice() {
        let now = Date()
        let applied = XReviewGuideDecision.applyingPositive(
            code: "streak_7",
            channel: .nativeReview,
            device: XReviewDeviceState(),
            account: XReviewAccountState(),
            version: "1.0.0",
            now: now
        )
        #expect(applied.account.codes["streak_7"]?.completedPositive == true)
        #expect(applied.device.positiveRouteDates.count == 1)
        #expect(applied.account.versions["1.0.0"]?.positiveNativeRequested == true)
    }

    @Test func feedbackDoesNotConsumeQuota() {
        let now = Date()
        let next = XReviewGuideDecision.applyingFeedback(
            code: "streak_7",
            account: XReviewAccountState(),
            config: config,
            now: now
        )
        #expect(next.codes["streak_7"]?.completedPositive != true)
        #expect(next.codes["streak_7"]?.lastOutcome == .feedback)
        #expect(next.codes["streak_7"]?.cooldownUntil != nil)
    }

    @Test func exhaustedQuotaPrefersAppStore() {
        let now = Date()
        let dates = (0..<3).map {
            now.addingTimeInterval(TimeInterval(-$0 * 10) * 24 * 60 * 60)
        }
        let device = XReviewDeviceState(positiveRouteDates: dates)
        let channel = XReviewGuideDecision.positiveChannel(device: device, config: config, now: now)
        #expect(channel == .appStore)
    }

    @Test func exhaustedAndOpenedStoreBlocksAutoPrompt() {
        let now = Date()
        let dates = (0..<3).map {
            now.addingTimeInterval(TimeInterval(-$0 * 10) * 24 * 60 * 60)
        }
        var account = XReviewAccountState()
        account.versions["2.0"] = XReviewVersionState(openedAppStoreWriteReview: true)
        let ok = XReviewGuideDecision.shouldShowSatisfaction(
            code: "streak_7",
            device: XReviewDeviceState(positiveRouteDates: dates),
            account: account,
            version: "2.0",
            config: config,
            now: now
        )
        #expect(!ok)
    }

    @Test func mergeGuestIntoUserKeepsCompleted() {
        var guest = XReviewAccountState()
        guest.codes["streak_7"] = XReviewCodeState(
            completedPositive: true,
            lastOutcome: .positiveNative,
            completedAt: Date()
        )
        guest.versions["1.0"] = XReviewVersionState(positiveNativeRequested: true)
        let merged = XReviewGuideDecision.mergedAccount(
            guest: guest,
            user: XReviewAccountState()
        )
        #expect(merged.codes["streak_7"]?.completedPositive == true)
        #expect(merged.versions["1.0"]?.positiveNativeRequested == true)
    }
}
