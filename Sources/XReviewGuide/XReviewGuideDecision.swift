//
//  XReviewGuideDecision.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】纯函数决策与状态变换：是否展示、正向渠道、冷却/完成/合并；不碰 UIKit，便于单测
//

import Foundation

/// 评分引导纯决策命名空间（无实例）。
///
/// 所有方法只吃入参、返回新状态或 Bool，由 `XReviewGuide` 负责读写 Store。
public enum XReviewGuideDecision {

    // MARK: - Gate

    /// 自动里程碑是否应弹出第一层满意度。
    ///
    /// ## 判定顺序
    /// 1. 该 code 已 `completedPositive` → 否
    /// 2. 该 code 仍在 `cooldownUntil` 内 → 否
    /// 3. 设备 365 天正向次数 ≥ 上限 **且** 本短版本已打开过写评价页 → 否（自动不再追）
    /// 4. 否则 → 是
    ///
    /// 不含跨 code 全局间隔，避免关掉 A 拖死 B。
    ///
    /// - Parameters:
    ///   - code: 业务触发 code。
    ///   - device: 当前设备态。
    ///   - account: 当前账号态。
    ///   - version: 当前短版本号。
    ///   - config: 配置（配额上限等）。
    ///   - now: 当前时间（单测可注入）。
    /// - Returns: 是否允许挂起满意度。
    public static func shouldShowSatisfaction(
        code: String,
        device: XReviewDeviceState,
        account: XReviewAccountState,
        version: String,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> Bool {
        let codeState = account.codes[code] ?? XReviewCodeState()
        if codeState.completedPositive { return false }
        if let until = codeState.cooldownUntil, until > now { return false }
        // 配额用尽且本版已去过商店 → 自动场景不再追问
        let positiveCount = positiveRouteCount(device: device, config: config, now: now)
        let versionState = account.versions[version] ?? XReviewVersionState()
        if positiveCount >= config.maxPositiveRoutesPer365Days,
           versionState.openedAppStoreWriteReview {
            return false
        }
        return true
    }

    /// 当前设备在 365 天滚动窗口内的好评分流次数。
    ///
    /// - Parameters:
    ///   - device: 设备态。
    ///   - config: 配置（本方法主要用窗口语义，上限由调用方比较）。
    ///   - now: 当前时间。
    /// - Returns: 剪枝后的日期条数。
    public static func positiveRouteCount(
        device: XReviewDeviceState,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> Int {
        // `config` 预留与 `isNativeQuotaExhausted` 签名对齐；窗口目前固定 365 天。
        prunedPositiveDates(device.positiveRouteDates, now: now).count
    }

    /// 设备级原生好评分流是否已达年上限。
    ///
    /// 为 `true` 时「非常棒」应改走 App Store 写评价，而非再调 `requestReview`。
    ///
    /// - Parameters:
    ///   - device: 设备态。
    ///   - config: 含 `maxPositiveRoutesPer365Days`。
    ///   - now: 当前时间。
    /// - Returns: 是否已用尽年配额。
    public static func isNativeQuotaExhausted(
        device: XReviewDeviceState,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> Bool {
        positiveRouteCount(device: device, config: config, now: now) >= config.maxPositiveRoutesPer365Days
    }

    /// 点「非常棒」后应走的渠道。
    ///
    /// - Parameters:
    ///   - device: 设备态。
    ///   - config: 配置。
    ///   - now: 当前时间。
    /// - Returns: `.nativeReview` 或 `.appStore`。
    public static func positiveChannel(
        device: XReviewDeviceState,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> PositiveChannel {
        isNativeQuotaExhausted(device: device, config: config, now: now) ? .appStore : .nativeReview
    }

    /// 「非常棒」后的分发渠道。
    public enum PositiveChannel: Sendable {
        /// 调用 `AppStore.requestReview`（系统可能不弹框，本地仍可记一次正向）。
        case nativeReview
        /// 打开 App Store 写评价 URL（须打开成功才允许记完成态）。
        case appStore
    }

    /// 去掉早于「现在 − 365 天」的好评分流日期。
    ///
    /// - Parameters:
    ///   - dates: 原始日期列表。
    ///   - now: 当前时间。
    /// - Returns: 仍落在窗口内的日期。
    public static func prunedPositiveDates(_ dates: [Date], now: Date = Date()) -> [Date] {
        let cutoff = now.addingTimeInterval(-365 * 24 * 60 * 60)
        return dates.filter { $0 >= cutoff }
    }

    // MARK: - Apply mutations

    /// 第一层**即将展示**时立刻落盘：写入软冷却与 `lastSatisfactionPromptAt`。
    ///
    /// 杀进程后同 code 不会马上再弹（满 `minIntervalDays`×24h）。
    /// 若已有更长 `cooldownUntil` 则保留更长者。
    ///
    /// - Parameters:
    ///   - code: 业务 code。
    ///   - account: 当前账号态。
    ///   - config: 含 `minIntervalDays`。
    ///   - now: 当前时间。
    /// - Returns: 更新后的账号态（调用方负责 save）。
    public static func applyingPromptShown(
        code: String,
        account: XReviewAccountState,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> XReviewAccountState {
        var next = account
        next.lastSatisfactionPromptAt = now
        var codeState = next.codes[code] ?? XReviewCodeState()
        let softUntil = now.addingTimeInterval(TimeInterval(config.minIntervalDays) * 24 * 60 * 60)
        if let existing = codeState.cooldownUntil, existing > softUntil {
            // 已有更长冷却则保留
        } else {
            codeState.cooldownUntil = softUntil
        }
        next.codes[code] = codeState
        return next
    }

    /// 用户关闭 / 点遮罩后的状态：该 code 进入 dismiss 冷却，并记 `lastOutcome = .dismissed`。
    ///
    /// - Parameters:
    ///   - code: 业务 code。
    ///   - account: 当前账号态。
    ///   - config: 含 `dismissCooldownDays`。
    ///   - now: 当前时间。
    /// - Returns: 更新后的账号态。
    public static func applyingDismiss(
        code: String,
        account: XReviewAccountState,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> XReviewAccountState {
        mutatingCode(code, in: account, now: now) { state in
            state.cooldownUntil = now.addingTimeInterval(
                TimeInterval(config.dismissCooldownDays) * 24 * 60 * 60
            )
            state.lastOutcome = .dismissed
        }
    }

    /// 用户点「意见反馈」后的状态：较长冷却，并记 `lastOutcome = .feedback`。
    ///
    /// 不修改设备年配额。
    ///
    /// - Parameters:
    ///   - code: 业务 code。
    ///   - account: 当前账号态。
    ///   - config: 含 `feedbackCooldownDays`。
    ///   - now: 当前时间。
    /// - Returns: 更新后的账号态。
    public static func applyingFeedback(
        code: String,
        account: XReviewAccountState,
        config: XReviewGuideConfig,
        now: Date = Date()
    ) -> XReviewAccountState {
        mutatingCode(code, in: account, now: now) { state in
            state.cooldownUntil = now.addingTimeInterval(
                TimeInterval(config.feedbackCooldownDays) * 24 * 60 * 60
            )
            state.lastOutcome = .feedback
        }
    }

    /// 用户点「非常棒」且渠道已成功执行后的状态。
    ///
    /// - 设备：剪枝后追加本次正向时间
    /// - 账号 code：`completedPositive = true`，清冷却
    /// - 账号版本：按渠道置 `positiveNativeRequested` 或 `openedAppStoreWriteReview`
    ///
    /// - Parameters:
    ///   - code: 业务 code。
    ///   - channel: 实际走的渠道。
    ///   - device: 当前设备态。
    ///   - account: 当前账号态。
    ///   - version: 当前短版本。
    ///   - now: 当前时间。
    /// - Returns: 需一并落盘的设备态与账号态。
    public static func applyingPositive(
        code: String,
        channel: PositiveChannel,
        device: XReviewDeviceState,
        account: XReviewAccountState,
        version: String,
        now: Date = Date()
    ) -> (device: XReviewDeviceState, account: XReviewAccountState) {
        var nextDevice = device
        nextDevice.positiveRouteDates = prunedPositiveDates(nextDevice.positiveRouteDates, now: now)
        nextDevice.positiveRouteDates.append(now)

        var nextAccount = mutatingCode(code, in: account, now: now) { state in
            state.completedPositive = true
            state.cooldownUntil = nil
            state.completedAt = now
            state.lastOutcome = channel == .nativeReview ? .positiveNative : .positiveStore
        }
        var versionState = nextAccount.versions[version] ?? XReviewVersionState()
        switch channel {
        case .nativeReview:
            versionState.positiveNativeRequested = true
        case .appStore:
            versionState.openedAppStoreWriteReview = true
        }
        nextAccount.versions[version] = versionState
        return (nextDevice, nextAccount)
    }

    // MARK: - Account merge

    /// 游客登录后并入正式账号：完成态 / 更长冷却 / 版本标记取并集。
    ///
    /// - 某 code 游客已正向完成 → 用户侧也标完成并清冷却
    /// - 否则冷却取两边较晚者；`lastOutcome` 用户空则用游客
    /// - 版本标记按布尔或合并
    /// - `lastSatisfactionPromptAt` 取较晚者
    ///
    /// - Parameters:
    ///   - guest: `guest_*` 桶状态。
    ///   - user: `user_*` 桶状态（作为基底）。
    /// - Returns: 合并后应写入 `user_*` 的状态。
    public static func mergedAccount(
        guest: XReviewAccountState,
        user: XReviewAccountState
    ) -> XReviewAccountState {
        var result = user
        switch (guest.lastSatisfactionPromptAt, user.lastSatisfactionPromptAt) {
        case let (g?, u?):
            result.lastSatisfactionPromptAt = max(g, u)
        case let (g?, nil):
            result.lastSatisfactionPromptAt = g
        default:
            break
        }
        for (code, gState) in guest.codes {
            var uState = result.codes[code] ?? XReviewCodeState()
            if gState.completedPositive {
                uState.completedPositive = true
                uState.cooldownUntil = nil
                uState.completedAt = uState.completedAt ?? gState.completedAt
                uState.lastOutcome = uState.lastOutcome ?? gState.lastOutcome
            } else if !uState.completedPositive {
                switch (gState.cooldownUntil, uState.cooldownUntil) {
                case let (g?, u?):
                    uState.cooldownUntil = max(g, u)
                case let (g?, nil):
                    uState.cooldownUntil = g
                default:
                    break
                }
                if uState.lastOutcome == nil {
                    uState.lastOutcome = gState.lastOutcome
                }
            }
            result.codes[code] = uState
        }
        for (ver, gVer) in guest.versions {
            var uVer = result.versions[ver] ?? XReviewVersionState()
            uVer.openedAppStoreWriteReview = uVer.openedAppStoreWriteReview || gVer.openedAppStoreWriteReview
            uVer.positiveNativeRequested = uVer.positiveNativeRequested || gVer.positiveNativeRequested
            result.versions[ver] = uVer
        }
        return result
    }

    /// 是否为游客账号桶 id（前缀 `guest_`）。
    public static func isGuestAccountId(_ id: String) -> Bool {
        id.hasPrefix("guest_")
    }

    /// 是否为正式用户账号桶 id（前缀 `user_`）。
    public static func isUserAccountId(_ id: String) -> Bool {
        id.hasPrefix("user_")
    }

    // MARK: - Private

    /// 更新单个 code 状态，并刷新 `lastSatisfactionPromptAt`。
    ///
    /// - Parameters:
    ///   - code: 业务 code。
    ///   - account: 原账号态。
    ///   - now: 写入 `lastSatisfactionPromptAt` 的时间。
    ///   - body: 就地修改该 code 状态。
    /// - Returns: 新账号态。
    private static func mutatingCode(
        _ code: String,
        in account: XReviewAccountState,
        now: Date,
        body: (inout XReviewCodeState) -> Void
    ) -> XReviewAccountState {
        var next = account
        next.lastSatisfactionPromptAt = now
        var codeState = next.codes[code] ?? XReviewCodeState()
        body(&codeState)
        next.codes[code] = codeState
        return next
    }
}
