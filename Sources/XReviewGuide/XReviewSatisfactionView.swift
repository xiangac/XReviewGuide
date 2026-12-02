//
//  XReviewSatisfactionView.swift
//  XReviewGuide
//
//  【模块】XReviewGuide
//  【职责】包内默认第一层满意度对话框；宿主也可用自有 UI 只订 `pendingSatisfaction`
//

import SwiftUI

/// 包内默认满意度对话框（遮罩 + 卡片 + 正/负按钮）。
///
/// 宿主典型接法：`pendingSatisfaction` 非空时 overlay 本视图，
/// `onPositive` / `onNegative` / `onDismiss` 分别接到
/// `respondPositive` / `respondFeedback` / `respondDismiss`。
public struct XReviewSatisfactionView: View {
    /// 本次询问的文案与业务 code（来自 `XReviewGuide.pendingSatisfaction`）。
    public let request: XReviewSatisfactionRequest

    /// 正向按钮填充色；默认系统 `accentColor`，宿主可传入品牌主色。
    public var tint: Color = .accentColor

    /// 点正向按钮（「非常棒」）时回调。
    public var onPositive: () -> Void

    /// 点负向按钮（意见反馈）时回调。
    public var onNegative: () -> Void

    /// 点遮罩关闭时回调（视为 dismiss，不是反馈）。
    public var onDismiss: () -> Void

    #if DEBUG
    /// DEBUG：可读里程碑说明；nil 时仅展示 `request.code`。
    public var debugMilestoneCaption: String?
    #endif

    /// - Parameters:
    ///   - request: 满意度请求模型。
    ///   - tint: 正向按钮色。
    ///   - onPositive: 正向回调。
    ///   - onNegative: 负向回调。
    ///   - onDismiss: 遮罩关闭回调。
    public init(
        request: XReviewSatisfactionRequest,
        tint: Color = .accentColor,
        onPositive: @escaping () -> Void,
        onNegative: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.request = request
        self.tint = tint
        self.onPositive = onPositive
        self.onNegative = onNegative
        self.onDismiss = onDismiss
        #if DEBUG
        self.debugMilestoneCaption = nil
        #endif
    }

    #if DEBUG
    /// DEBUG 专用：附带里程碑标识文案。
    public init(
        request: XReviewSatisfactionRequest,
        tint: Color = .accentColor,
        debugMilestoneCaption: String?,
        onPositive: @escaping () -> Void,
        onNegative: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.request = request
        self.tint = tint
        self.debugMilestoneCaption = debugMilestoneCaption
        self.onPositive = onPositive
        self.onNegative = onNegative
        self.onDismiss = onDismiss
    }
    #endif

    /// 半透明遮罩 + 居中卡片；点遮罩触发 `onDismiss`。
    public var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: 20) {
                #if DEBUG
                debugMilestoneBadge
                #endif

                Text(request.title)
                    .font(.system(size: 18, weight: .bold))
                    .multilineTextAlignment(.center)

                Text(request.question)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    Button(action: onPositive) {
                        Text(request.positiveTitle)
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(.white)
                            .background(Capsule().fill(tint))
                    }
                    Button(action: onNegative) {
                        Text(request.negativeTitle)
                            .font(.system(size: 16, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(.primary)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                            )
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(cardBackground)
            )
            .padding(.horizontal, 32)
        }
    }

    /// 卡片底色：跟随系统窗口背景，避免写死浅色。
    private var cardBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemBackground)
        #elseif canImport(AppKit)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color.white
        #endif
    }

    #if DEBUG
    /// DEBUG：卡片顶部里程碑标识（raw code + 宿主可读说明）。
    private var debugMilestoneBadge: some View {
        VStack(spacing: 4) {
            Text("DEBUG · 评分里程碑")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.orange)
            Text(request.code)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
            if let debugMilestoneCaption, !debugMilestoneCaption.isEmpty {
                Text(debugMilestoneCaption)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }
    #endif
}
