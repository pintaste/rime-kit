import SwiftUI

struct OnboardingBannerView: View {
    let isSquirrelInstalled, isExampleMode: Bool
    let missingConfigFiles: [String]
    let onRecheck: () -> Void

    var body: some View {
        if !isSquirrelInstalled || isExampleMode || !missingConfigFiles.isEmpty {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    if !isSquirrelInstalled {
                        Text("还没有检测到鼠须管输入法（Squirrel）").font(DesignTokens.labelSemiboldFont).foregroundStyle(DesignTokens.err)
                        HStack(spacing: 12) {
                            Text("先安装鼠须管，再回来改外观和装方案。").font(DesignTokens.captionFont).foregroundStyle(DesignTokens.muted)
                            if let u = URL(string: "https://rime.im/") { Link("Rime 官网下载", destination: u).font(DesignTokens.captionMediumFont).foregroundStyle(DesignTokens.sage) }
                            if let u = URL(string: "https://github.com/rime/squirrel/releases") { Link("GitHub Releases", destination: u).font(DesignTokens.captionMediumFont).foregroundStyle(DesignTokens.sage) }
                        }
                    }
                    if isExampleMode || !missingConfigFiles.isEmpty {
                        Text(isExampleMode ? "还没有找到 ~/Library/Rime（当前为示例预览）" : "还没有外观或方案列表文件").font(DesignTokens.labelSemiboldFont).foregroundStyle(DesignTokens.ink)
                        Text("先在系统输入法里切换到鼠须管并点击一次「重新部署」，生成用户目录后再点重新检测。").font(DesignTokens.captionFont).foregroundStyle(DesignTokens.muted).fixedSize(horizontal: false, vertical: true)
                        if !isExampleMode && !missingConfigFiles.isEmpty {
                            Text("缺少：\(missingConfigFiles.joined(separator: "、"))").font(DesignTokens.captionFont).foregroundStyle(DesignTokens.quiet)
                        }
                    }
                }
                Spacer(minLength: 8)
                Button("重新检测", action: onRecheck).buttonStyle(WarmQuietButtonStyle(height: 28)).fixedSize()
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: 680, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous).fill(DesignTokens.dock))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous).strokeBorder(DesignTokens.whisper, lineWidth: 1))
            .shadow(color: Color(hex: 0x1F2421, alpha: 0.04), radius: 8, x: 0, y: 3)
        }
    }
}
