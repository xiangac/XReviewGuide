//
//  XReviewStoreKitBridge.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】与系统评分 / App Store 写评价页的唯一桥接；无业务状态
//

import Foundation

#if canImport(UIKit)
import StoreKit
import UIKit
#endif

/// StoreKit / App Store URL 桥接（`@MainActor`，须在主线程调用）。
///
/// 不读写评分引导持久化；是否记完成态 / 配额由 `XReviewGuide` 根据返回值决定。
@MainActor
public enum XReviewStoreKitBridge {
    /// 请求系统原生评分框（`AppStore.requestReview`）。
    ///
    /// 系统可能因配额或场景不展示任何 UI；调用方若已按「正向」记账，需接受「可能看不见弹窗」。
    /// 无可用 `UIWindowScene` 时静默返回。
    public static func requestNativeReview() {
        #if canImport(UIKit)
        guard let scene = keyWindowScene() else { return }
        AppStore.requestReview(in: scene)
        #endif
    }

    /// 打开 App Store 写评价页。
    ///
    /// URL 形如：`https://apps.apple.com/app/id{id}?action=write-review`。
    ///
    /// - Parameter appStoreID: 数字 ID；去空白后为空或无法构成 URL 时返回 `false`。
    /// - Returns: 是否已调用 `UIApplication.open`（调用方仅在 `true` 时记完成态 / 版本标记）。
    @discardableResult
    public static func openAppStoreWriteReview(appStoreID: String) -> Bool {
        let trimmed = appStoreID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let urlString = "https://apps.apple.com/app/id\(trimmed)?action=write-review"
        guard let url = URL(string: urlString) else { return false }
        #if canImport(UIKit)
        UIApplication.shared.open(url)
        return true
        #else
        return false
        #endif
    }

    #if canImport(UIKit)
    /// 取前台活跃的 `UIWindowScene`；没有则退回任意已连接 scene。
    ///
    /// - Returns: 用于 `requestReview(in:)` 的 scene；全无则 `nil`。
    private static func keyWindowScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
    }
    #endif
}
