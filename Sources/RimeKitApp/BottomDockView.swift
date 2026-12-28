import RimeKitCore
import SwiftUI

enum DockTab: String, CaseIterable, Identifiable {
    case palette = "配色", typography = "排版与字体", presets = "方案与模型"
    var id: String { rawValue }
}

struct BottomDockView: View {
    @Bindable var viewModel: AppViewModel
    @Binding var selectedTab: DockTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var paletteScrollIndex = 0

    var body: some View {
        VStack(spacing: 12) {
            dockTopRow
            Group {
                switch selectedTab {
                case .palette: paletteRail
                case .typography: typographyPanel
                case .presets: presetsPanel
                }
            }
            .frame(height: 112)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: selectedTab)
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: DesignTokens.dockMaxWidth)
        .background(RoundedRectangle(cornerRadius: DesignTokens.dockRadius, style: .continuous).fill(DesignTokens.dock))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.dockRadius, style: .continuous).strokeBorder(DesignTokens.whisper, lineWidth: 1))
        .shadow(color: Color(hex: 0x1F2421, alpha: 0.07), radius: 15, x: 0, y: 10)
        .shadow(color: Color(hex: 0x1F2421, alpha: 0.03), radius: 3, x: 0, y: 2)
    }

    private var dockTopRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                HStack(spacing: 3) {
                    ForEach(DockTab.allCases) { tab in
                        let active = selectedTab == tab
                        Button {
                            if reduceMotion { selectedTab = tab } else { withAnimation(.easeOut(duration: 0.18)) { selectedTab = tab } }
                        } label: {
                            Text(tab.rawValue)
                                .font(active ? DesignTokens.tabActiveFont : DesignTokens.tabFont)
                                .foregroundStyle(active ? DesignTokens.dock : DesignTokens.muted)
                                .padding(.horizontal, 13).frame(height: 28)
                                .background(RoundedRectangle(cornerRadius: 7.5, style: .continuous).fill(active ? DesignTokens.sage : .clear).shadow(color: active ? Color(hex: 0x3D6B59, alpha: 0.25) : .clear, radius: 2, x: 0, y: 1))
                                .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DesignTokens.track))

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Button { viewModel.isHorizontal.toggle() } label: {
                        HStack(spacing: 4) {
                            Text("竖排").font(viewModel.isHorizontal ? DesignTokens.captionFont : DesignTokens.captionSemiboldFont).foregroundStyle(viewModel.isHorizontal ? DesignTokens.muted : DesignTokens.ink)
                            Text("/").foregroundStyle(DesignTokens.quiet.opacity(0.6))
                            Text("横排").font(viewModel.isHorizontal ? DesignTokens.captionSemiboldFont : DesignTokens.captionFont).foregroundStyle(viewModel.isHorizontal ? DesignTokens.ink : DesignTokens.muted)
                        }
                    }
                    .buttonStyle(DockQuickChipButtonStyle()).help("点击切换竖排 / 横排")

                    Button { selectedTab = .typography } label: {
                        HStack(spacing: 3) { Text("\(viewModel.pageSize)").font(DesignTokens.captionSemiboldFont).monospacedDigit().foregroundStyle(DesignTokens.ink); Text("候选") }
                    }.buttonStyle(DockQuickChipButtonStyle())

                    Button { selectedTab = .typography } label: {
                        Text("\(viewModel.fontPoint)pt").font(DesignTokens.captionSemiboldFont).monospacedDigit().foregroundStyle(DesignTokens.ink)
                    }.buttonStyle(DockQuickChipButtonStyle())

                    Button { selectedTab = .typography } label: {
                        Text(viewModel.currentFontShortName).font(DesignTokens.captionSemiboldFont).foregroundStyle(DesignTokens.ink).lineLimit(1).truncationMode(.tail)
                    }.buttonStyle(DockQuickChipButtonStyle())
                }
            }
            Rectangle().fill(DesignTokens.hair).frame(height: 1)
        }
    }

    private var displayedSchemes: [ColorSchemeDefinition] {
        let wantDark = viewModel.activeAppearanceSlot == .dark
        var list = SchemeCatalog.all.filter { $0.isDark == wantDark }
        if !list.contains(where: { $0.id == viewModel.activeSchemeId }),
           let current = SchemeCatalog.scheme(id: viewModel.activeSchemeId) {
            list.insert(current, at: 0)
        }
        return list
    }

    private var paletteRail: some View {
        let schemes = displayedSchemes
        return ScrollViewReader { proxy in
            HStack(spacing: 6) {
                stepBtn("chevron.left", "上一组配色") {
                    guard !schemes.isEmpty else { return }
                    paletteScrollIndex = max(0, paletteScrollIndex - 5)
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(schemes[paletteScrollIndex].id, anchor: .leading) }
                }
                ZStack(alignment: .trailing) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(schemes) { s in
                                SchemeTileView(scheme: s, isSelected: viewModel.activeSchemeId == s.id) { viewModel.selectScheme(s.id) }.id(s.id)
                            }
                        }
                        .padding(.vertical, 12).padding(.leading, 2).padding(.trailing, 28)
                        .background(HorizontalWheelScrollBridge())
                    }
                    LinearGradient(colors: [DesignTokens.dock.opacity(0), DesignTokens.dock], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 18).allowsHitTesting(false)
                }
                stepBtn("chevron.right", "下一组配色") {
                    guard !schemes.isEmpty else { return }
                    paletteScrollIndex = min(schemes.count - 1, paletteScrollIndex + 5)
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(schemes[paletteScrollIndex].id, anchor: .trailing) }
                }
            }
            .onAppear {
                paletteScrollIndex = schemes.firstIndex(where: { $0.id == viewModel.activeSchemeId }) ?? 0
                proxy.scrollTo(viewModel.activeSchemeId, anchor: .center)
            }
            .onChange(of: viewModel.activeAppearanceSlot) { _, _ in
                let nextSchemes = displayedSchemes
                paletteScrollIndex = nextSchemes.firstIndex(where: { $0.id == viewModel.activeSchemeId }) ?? 0
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(viewModel.activeSchemeId, anchor: .center) }
            }
        }
    }

    private func stepBtn(_ icon: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(DesignTokens.muted)
                .frame(width: 22, height: 64)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DesignTokens.tile))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DesignTokens.hair, lineWidth: 1))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(help)
    }

    private var typographyPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("排列").font(DesignTokens.captionMediumFont).foregroundStyle(DesignTokens.quiet)
                    HStack(spacing: 2) {
                        segOption("横排", viewModel.isHorizontal) { viewModel.isHorizontal = true }
                        segOption("竖排", !viewModel.isHorizontal) { viewModel.isHorizontal = false }
                    }
                    .padding(2)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DesignTokens.tile))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DesignTokens.hair, lineWidth: 1))
                }
                DockStepperControl(label: "候选数", value: $viewModel.pageSize, range: 1...9, unit: "")
                DockStepperControl(label: "字号", value: $viewModel.fontPoint, range: 10...28, unit: "pt")
                DockStepperControl(label: "序号字号", value: $viewModel.labelFontPoint, range: 8...24, unit: "pt")

                VStack(alignment: .leading, spacing: 4) {
                    Text("字体").font(DesignTokens.captionMediumFont).foregroundStyle(DesignTokens.quiet)
                    Picker("字体", selection: $viewModel.selectedFont) {
                        ForEach(viewModel.fontOptions.filter(\.isCurated)) { Text($0.displayName).tag($0.familyName) }
                        let det = viewModel.fontOptions.filter { !$0.isCurated }
                        if !det.isEmpty { Divider(); ForEach(det) { Text($0.displayName).tag($0.familyName) } }
                    }
                    .labelsHidden().pickerStyle(.menu)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).padding(.horizontal, 8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DesignTokens.tile))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DesignTokens.hair, lineWidth: 1))
                    .tint(DesignTokens.ink)
                }.frame(minWidth: 170, maxWidth: .infinity)
            }
            HStack(spacing: 16) {
                Toggle(isOn: $viewModel.inlinePreedit) { Text("拼音留在光标那一行").font(DesignTokens.labelMediumFont).foregroundStyle(DesignTokens.ink) }
                    .toggleStyle(SageCheckboxStyle())
                Text("不勾选时，拼音显示在候选窗顶上。").font(DesignTokens.captionFont).foregroundStyle(DesignTokens.quiet)
                Spacer()
            }
        }.padding(.vertical, 6)
    }

    private func segOption(_ title: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(on ? DesignTokens.labelSemiboldFont : DesignTokens.labelFont)
                .foregroundStyle(on ? DesignTokens.dock : DesignTokens.muted)
                .padding(.horizontal, 12).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(on ? DesignTokens.sage : .clear))
        }.buttonStyle(.plain)
    }

    private var presetsPanel: some View {
        HStack(spacing: 12) {
            PresetCardView(title: "雾凇拼音", subtitle: "iDvel/rime-ice 词库与方案，停用不删文件", stateText: viewModel.iceStateText, isEnabledState: viewModel.iceEnabled && viewModel.iceInstalled, isInstalling: viewModel.activeOperation == .installingIce, progressFraction: viewModel.installProgressFraction, progressPercent: viewModel.installProgressPercent, buttonTitle: viewModel.iceButtonTitle, canClick: viewModel.canClickIceButton) { Task { await viewModel.handleIceAction() } }
            PresetCardView(title: "万象语法模型", subtitle: "约 399MB（可选，没有也能正常打字）", stateText: viewModel.modelStateText, isEnabledState: viewModel.wanxiangEnabled && viewModel.modelInstalled, isInstalling: viewModel.activeOperation == .installingModel, progressFraction: viewModel.installProgressFraction, progressPercent: viewModel.installProgressPercent, buttonTitle: viewModel.modelButtonTitle, canClick: viewModel.canClickModelButton) { Task { await viewModel.handleModelAction() } }
        }.padding(.vertical, 4)
    }
}

private struct SchemeTileView: View {
    let scheme: ColorSchemeDefinition
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var backRGBA: RGBAColor { scheme.backColor.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 1, g: 1, b: 1) }
    private var textRGBA: RGBAColor { scheme.candidateTextColor.flatMap(RGBAColor.parseRimeHex) ?? RGBAColor(r: 31/255, g: 36/255, b: 33/255) }
    private var hiBg: Color { (scheme.hilitedCandidateBackColor ?? scheme.hilitedBackColor).flatMap(RGBAColor.parseRimeHex)?.swiftUIColor ?? .clear }
    private var hiText: Color { scheme.hilitedCandidateTextColor.flatMap(RGBAColor.parseRimeHex)?.swiftUIColor ?? textRGBA.swiftUIColor }
    private var shortName: String {
        if let i = scheme.name.firstIndex(of: "／") { return String(scheme.name[..<i]).trimmingCharacters(in: .whitespaces) }
        if let r = scheme.name.range(of: " / ") { return String(scheme.name[..<r.lowerBound]).trimmingCharacters(in: .whitespaces) }
        return scheme.name
    }

    private var isDarkTile: Bool { scheme.isDark }
    private var tileBorder: Color {
        scheme.borderColor.flatMap(RGBAColor.parseRimeHex)?.swiftUIColor ?? Color(hex: 0x1F2421, alpha: 0.08)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    (isDarkTile ? Color(hex: 0x232528) : Color(hex: 0xECEAE4))
                    backRGBA.swiftUIColor
                    HStack(spacing: 4) {
                        Text("1 中").font(.custom("PingFang SC", size: 11).weight(.semibold)).monospacedDigit().foregroundStyle(hiText)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(hiBg))
                        Text("2 国").font(.custom("PingFang SC", size: 11)).monospacedDigit().foregroundStyle(textRGBA.swiftUIColor)
                    }.lineLimit(1)
                }
                .frame(maxWidth: .infinity).frame(height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(tileBorder, lineWidth: 1))

                Text(shortName).font(isSelected ? DesignTokens.captionSemiboldFont : DesignTokens.captionMediumFont)
                    .foregroundStyle(isSelected ? DesignTokens.sage : DesignTokens.muted).lineLimit(1).truncationMode(.tail)
            }
            .padding(.horizontal, 6).padding(.top, 7).padding(.bottom, 6).frame(width: 96, height: 80)
            .background(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous).fill(isSelected ? DesignTokens.white : DesignTokens.tile))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous).strokeBorder(isSelected ? DesignTokens.sage : Color(hex: 0x1F2421, alpha: 0.08), lineWidth: isSelected ? 1.5 : 1))
            .shadow(color: isSelected ? Color(hex: 0x3D6B59, alpha: 0.14) : .clear, radius: 4, x: 0, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous))
        }
        .buttonStyle(ScalePressStyle(reduceMotion: reduceMotion)).help(scheme.name)
    }
}

private struct ScalePressStyle: ButtonStyle {
    let reduceMotion: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(!reduceMotion && configuration.isPressed ? 0.97 : 1).animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

private struct DockStepperControl: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(DesignTokens.captionMediumFont).foregroundStyle(DesignTokens.quiet)
            HStack(spacing: 6) {
                step("minus", enabled: value > range.lowerBound) { value -= 1 }
                Text("\(value)\(unit)").font(DesignTokens.labelSemiboldFont).monospacedDigit().foregroundStyle(DesignTokens.ink).frame(minWidth: unit.isEmpty ? 20 : 34)
                step("plus", enabled: value < range.upperBound) { value += 1 }
            }
            .padding(.horizontal, 6).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DesignTokens.tile))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DesignTokens.hair, lineWidth: 1))
        }
    }

    private func step(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                .foregroundStyle(enabled ? DesignTokens.ink : DesignTokens.quiet).frame(width: 22, height: 22).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!enabled)
    }
}

private struct PresetCardView: View {
    let title, subtitle, stateText: String
    let isEnabledState, isInstalling: Bool
    let progressFraction: Double
    let progressPercent: Int?
    let buttonTitle: String
    let canClick: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title).font(DesignTokens.bodySemiboldFont).foregroundStyle(DesignTokens.ink)
                        HStack(spacing: 4) {
                            Circle().fill(isEnabledState ? DesignTokens.sage : DesignTokens.quiet.opacity(0.6)).frame(width: 6, height: 6)
                            Text(stateText).font(DesignTokens.captionMediumFont).foregroundStyle(isEnabledState ? DesignTokens.sage : DesignTokens.muted).lineLimit(1)
                        }
                    }
                    Text(subtitle).font(DesignTokens.captionFont).foregroundStyle(DesignTokens.quiet).lineLimit(1)
                }
                Spacer(minLength: 8)
                if isInstalling { Button(buttonTitle, action: action).buttonStyle(WarmQuietButtonStyle(height: 30)).disabled(!canClick) }
                else { Button(buttonTitle, action: action).buttonStyle(SagePrimaryButtonStyle(height: 30)).disabled(!canClick) }
            }
            if isInstalling {
                HStack(spacing: 8) {
                    ProgressView(value: progressPercent != nil ? progressFraction : nil).progressViewStyle(.linear).tint(DesignTokens.sage)
                    if let pct = progressPercent { Text("\(pct)%").font(DesignTokens.captionMediumFont).monospacedDigit().foregroundStyle(DesignTokens.sage).frame(width: 34, alignment: .trailing) }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous).fill(DesignTokens.tile))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.tileRadius, style: .continuous).strokeBorder(DesignTokens.hair, lineWidth: 1))
    }
}

private struct SageCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(configuration.isOn ? DesignTokens.sage : DesignTokens.tile).frame(width: 17, height: 17)
                    RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(configuration.isOn ? DesignTokens.sageDark : DesignTokens.whisper, lineWidth: 1).frame(width: 17, height: 17)
                    if configuration.isOn { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(DesignTokens.dock) }
                }
                configuration.label
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
