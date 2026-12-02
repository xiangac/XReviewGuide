//
//  XReviewGuide.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】双层评分引导门面：挂起/响应满意度、读写 Store、调 StoreKit 桥；业务 code 门槛由宿主决定
//

import Foundation
import Observation

/// 双层评分引导门面。
///
/// ## 产品路径
/// 1. 宿主 `tryPrompt(code:)` → 决策通过则挂起第一层（`pendingSatisfaction`）
/// 2. 用户「非常棒」→ 年配额内原生 `requestReview`，满则打开写评价 URL
/// 3. 用户「意见反馈」→ `onFeedback` 回调宿主；「关闭」只写冷却
///
/// ## 线程
/// `@MainActor`：与 UI / StoreKit 同隔离域。宿主用 `@Observable` 订阅 `pendingSatisfaction`。
@MainActor
@Observable
public final class XReviewGuide {
    /// 文案、冷却天数、年配额、App Store ID、存储前缀。
    public let config: XReviewGuideConfig

    /// 非 `nil` 时表示应展示第一层满意度；宿主 overlay 或使用 `XReviewSatisfactionView`。
    ///
    /// 响应正向 / 反馈 / 关闭后应变回 `nil`。已有 pending 时再次 `tryPrompt` 直接失败。
    public private(set) var pendingSatisfaction: XReviewSatisfactionRequest?

    /// 设备 / 账号持久化；默认 UserDefaults，单测可注入假实现。
    private let store: XReviewGuideStore

    /// 点「意见反馈」时回调（宿主打开反馈页）；包内不依赖具体 UI。
    private let onFeedback: () -> Void

    /// 当前账号桶 id（如 `user_1` / `guest_xxx`）。
    private var accountId: String

    /// 当前 App 短版本号，用于版本维度标记。
    private var appVersion: String

    /// 创建引导器。
    ///
    /// - Parameters:
    ///   - config: 文案与节流参数。
    ///   - store: 持久化；`nil` 时用 `XReviewGuideUserDefaultsStore(prefix: config.storagePrefix)`。
    ///   - accountId: 当前账号桶；未登录可用 `guest_*`。
    ///   - appVersion: 短版本号。
    ///   - onFeedback: 点「意见反馈」时由宿主打开反馈页。
    public init(
        config: XReviewGuideConfig,
        store: XReviewGuideStore? = nil,
        accountId: String = "guest",
        appVersion: String = "1.0",
        onFeedback: @escaping () -> Void
    ) {
        self.config = config
        self.store = store ?? XReviewGuideUserDefaultsStore(prefix: config.storagePrefix)
        self.accountId = accountId
        self.appVersion = appVersion
        self.onFeedback = onFeedback
    }

    /// 登录 / 登出 / 版本变化时更新上下文。
    ///
    /// 若从 `guest_*` 切到 `user_*`，会先把游客账号态合并进正式账号再切换指针。
    ///
    /// - Parameters:
    ///   - accountId: 新账号桶 id。
    ///   - appVersion: 新短版本号。
    public func updateContext(accountId: String, appVersion: String) {
        if accountId != self.accountId {
            mergeAccountBucketsIfNeeded(from: self.accountId, to: accountId)
        }
        self.accountId = accountId
        self.appVersion = appVersion
    }

    /// 设备级好评分流是否已达 365 天上限。
    ///
    /// 供宿主改文案或隐藏「系统评分」类入口；与「是否允许自动 tryPrompt」不是同一条件
    ///（自动还要求本版已打开过商店才会彻底停问）。
    public var isNativeReviewQuotaExhausted: Bool {
        XReviewGuideDecision.isNativeQuotaExhausted(
            device: store.loadDevice(),
            config: config
        )
    }

    /// 自动里程碑入口：决策通过则挂起第一层，并立刻落盘「已询问」软冷却。
    ///
    /// - Parameter code: 宿主定义的业务触发 code。
    /// - Returns: 是否已成功挂起 `pendingSatisfaction`。
    @discardableResult
    public func tryPrompt(code: String) -> Bool {
        guard pendingSatisfaction == nil else { return false }
        let device = store.loadDevice()
        let account = store.loadAccount(id: accountId)
        guard XReviewGuideDecision.shouldShowSatisfaction(
            code: code,
            device: device,
            account: account,
            version: appVersion,
            config: config
        ) else { return false }
        presentSatisfaction(code: code, account: account)
        return true
    }

    /// 用户主动「给个好评」类入口（跳过冷却）。
    ///
    /// - 该 code 已 `completedPositive`：不再走双层、也不再占年配额；
    ///   配额满则打开商店（并记本版标记），否则直接 `requestReview`。
    /// - 否则：展示第一层（仍会写软冷却）。
    ///
    /// 注意：宿主若「纯打开商店、零决策」，应直接调 `XReviewStoreKitBridge`，不必走本方法。
    ///
    /// - Parameter code: 默认 `"user_action"`；可与业务手动 code 对齐。
    public func promptFromUserAction(code: String = "user_action") {
        guard pendingSatisfaction == nil else { return }
        let account = store.loadAccount(id: accountId)
        if account.codes[code]?.completedPositive == true {
            if isNativeReviewQuotaExhausted {
                _ = openAppStoreWriteReview()
            } else {
                XReviewStoreKitBridge.requestNativeReview()
            }
            return
        }
        presentSatisfaction(code: code, account: account)
    }

    /// 用户点「非常棒」。
    ///
    /// - 原生渠道：先清 pending、落盘完成态与配额，再 `requestReview`
    ///   （系统可能不弹框，本地仍计一次正向）
    /// - 商店渠道：**仅 URL 打开成功** 才清 pending 并落盘；失败则保留弹窗，不烧 code / 配额
    public func respondPositive() {
        guard let pending = pendingSatisfaction else { return }
        let device = store.loadDevice()
        let account = store.loadAccount(id: accountId)
        let channel = XReviewGuideDecision.positiveChannel(device: device, config: config)
        switch channel {
        case .nativeReview:
            pendingSatisfaction = nil
            let applied = XReviewGuideDecision.applyingPositive(
                code: pending.code,
                channel: .nativeReview,
                device: device,
                account: account,
                version: appVersion
            )
            store.saveDevice(applied.device)
            store.saveAccount(id: accountId, applied.account)
            XReviewStoreKitBridge.requestNativeReview()
        case .appStore:
            guard XReviewStoreKitBridge.openAppStoreWriteReview(appStoreID: config.appStoreID) else {
                // 打开失败：保留弹窗，不烧 code / 不占配额 / 不标本版已去商店
                return
            }
            pendingSatisfaction = nil
            let applied = XReviewGuideDecision.applyingPositive(
                code: pending.code,
                channel: .appStore,
                device: device,
                account: account,
                version: appVersion
            )
            store.saveDevice(applied.device)
            store.saveAccount(id: accountId, applied.account)
        }
    }

    /// 用户点「意见反馈」：清 pending、该 code 进入较长冷却、回调 `onFeedback`。
    ///
    /// 不占用设备年配额。
    public func respondFeedback() {
        guard let pending = pendingSatisfaction else { return }
        pendingSatisfaction = nil
        let account = store.loadAccount(id: accountId)
        let next = XReviewGuideDecision.applyingFeedback(
            code: pending.code,
            account: account,
            config: config
        )
        store.saveAccount(id: accountId, next)
        onFeedback()
    }

    /// 用户关闭 / 点遮罩：清 pending、该 code 进入 dismiss 冷却。
    ///
    /// 不占用设备年配额，不回调反馈。
    public func respondDismiss() {
        guard let pending = pendingSatisfaction else { return }
        pendingSatisfaction = nil
        let account = store.loadAccount(id: accountId)
        let next = XReviewGuideDecision.applyingDismiss(
            code: pending.code,
            account: account,
            config: config
        )
        store.saveAccount(id: accountId, next)
    }

    /// 强制打开 App Store 写评价页（设置页「去评分」等仍走包内状态时使用）。
    ///
    /// 仅打开成功才把本版 `openedAppStoreWriteReview` 置 true；不修改 code 完成态、不占年配额日期列表。
    ///
    /// - Returns: 是否成功打开 URL。
    @discardableResult
    public func openAppStoreWriteReview() -> Bool {
        guard XReviewStoreKitBridge.openAppStoreWriteReview(appStoreID: config.appStoreID) else {
            return false
        }
        var account = store.loadAccount(id: accountId)
        var versionState = account.versions[appVersion] ?? XReviewVersionState()
        versionState.openedAppStoreWriteReview = true
        account.versions[appVersion] = versionState
        store.saveAccount(id: accountId, account)
        return true
    }

    /// 落盘「已展示」软冷却，并设置 `pendingSatisfaction` 供 UI 订阅。
    ///
    /// - Parameters:
    ///   - code: 业务 code。
    ///   - account: 调用方已加载的账号态（避免重复读盘）。
    private func presentSatisfaction(code: String, account: XReviewAccountState) {
        let next = XReviewGuideDecision.applyingPromptShown(
            code: code,
            account: account,
            config: config
        )
        store.saveAccount(id: accountId, next)
        pendingSatisfaction = XReviewSatisfactionRequest(
            code: code,
            title: config.title,
            question: config.question,
            positiveTitle: config.positiveTitle,
            negativeTitle: config.negativeTitle
        )
    }

    /// 仅在 `guest_*` → `user_*` 时合并账号桶；其它切换不搬迁。
    ///
    /// - Parameters:
    ///   - oldId: 切换前账号 id。
    ///   - newId: 切换后账号 id。
    private func mergeAccountBucketsIfNeeded(from oldId: String, to newId: String) {
        guard XReviewGuideDecision.isGuestAccountId(oldId),
              XReviewGuideDecision.isUserAccountId(newId) else { return }
        let guest = store.loadAccount(id: oldId)
        let user = store.loadAccount(id: newId)
        let merged = XReviewGuideDecision.mergedAccount(guest: guest, user: user)
        store.saveAccount(id: newId, merged)
    }
}
